import 'package:cloud_firestore/cloud_firestore.dart';

import '../../core/utils/format.dart';
import '../models/admin_user.dart';
import '../models/applicant.dart';
import '../models/vehicle_record.dart';
import 'audit_repository.dart';

/// Review of fleet vehicles (`fleets/{fleetId}/vehicles/{id}`).
class VehicleRepository {
  VehicleRepository(this._db, this._admin);

  final FirebaseFirestore _db;
  final AdminUser Function() _admin;

  DocumentReference<Map<String, dynamic>> _ref(String fleetId, String id) =>
      _db.collection('fleets').doc(fleetId).collection('vehicles').doc(id);

  /// Every fleet vehicle. A collection-group query WITHOUT filters needs no
  /// index; the screen filters locally.
  Stream<List<VehicleRecord>> watchAll() => _db
      .collectionGroup('vehicles')
      .limit(1000)
      .snapshots()
      .map(
        (s) => s.docs
            .where((d) => d.reference.parent.parent?.parent.id == 'fleets')
            .map(VehicleRecord.fromDoc)
            .toList(),
      );

  Stream<int> watchPendingCount() =>
      watchAll().map((list) => list.where((v) => v.pending).length);

  Stream<List<VehicleRecord>> watchForFleet(String fleetId) => _db
      .collection('fleets')
      .doc(fleetId)
      .collection('vehicles')
      .snapshots()
      .map((s) => s.docs.map(VehicleRecord.fromDoc).toList());

  Stream<VehicleRecord?> watch(String fleetId, String id) => _ref(
    fleetId,
    id,
  ).snapshots().map((s) => s.exists ? VehicleRecord.fromDoc(s) : null);

  static String _label(VehicleRecord v) =>
      '${v.title}${v.info.plate.isEmpty ? '' : ' (${v.info.plate})'}';

  Map<String, dynamic> _review(
    AdminUser admin, {
    required bool approve,
    String reason = '',
    DateTime? expiresAt,
  }) => {
    'status': approve ? 'approved' : 'rejected',
    'reason': approve ? '' : reason,
    'reviewedAt': FieldValue.serverTimestamp(),
    'reviewedBy': admin.uid,
    'reviewedByName': admin.displayName,
    if (approve && expiresAt != null)
      'expiresAt': Timestamp.fromDate(expiresAt),
  };

  Future<void> reviewDocument(
    VehicleRecord v,
    String key, {
    required bool approve,
    String reason = '',
    DateTime? expiresAt,
  }) async {
    final admin = _admin();
    final batch = _db.batch();
    batch.update(_ref(v.fleetId, v.id), {
      'documentReviews.$key': _review(
        admin,
        approve: approve,
        reason: reason,
        expiresAt: expiresAt,
      ),
    });
    batch.set(
      _db.collection(Audit.collection).doc(),
      Audit.entry(
        admin,
        action: approve
            ? 'vehicle.document_approve'
            : 'vehicle.document_reject',
        targetType: 'vehicle',
        targetId: '${v.fleetId}:${v.id}',
        summary:
            '${approve ? 'Approved' : 'Rejected'} ${DocCatalog.title(key)} of ${_label(v)}'
            '${approve || reason.isEmpty ? '' : ': $reason'}',
      ),
    );
    await batch.commit();
  }

  Future<void> approveAllDocuments(VehicleRecord v) async {
    final pending = v.documents.where(
      (d) => d.hasFile && d.state != DocState.approved,
    );
    if (pending.isEmpty) return;
    final admin = _admin();
    final updates = {
      for (final d in pending)
        'documentReviews.${d.key}': _review(admin, approve: true),
    };
    final batch = _db.batch();
    batch.update(_ref(v.fleetId, v.id), updates);
    batch.set(
      _db.collection(Audit.collection).doc(),
      Audit.entry(
        admin,
        action: 'vehicle.document_approve',
        targetType: 'vehicle',
        targetId: '${v.fleetId}:${v.id}',
        summary: 'Approved ${pending.length} document(s) of ${_label(v)}',
      ),
    );
    await batch.commit();
  }

  Future<void> _setStatus(
    VehicleRecord v,
    String status, {
    required String action,
    required String summary,
    String reason = '',
    bool approvedStamp = false,
  }) async {
    final admin = _admin();
    final batch = _db.batch();
    batch.update(_ref(v.fleetId, v.id), {
      'status': status,
      'statusReason': reason.isEmpty ? FieldValue.delete() : reason,
      'reviewedAt': FieldValue.serverTimestamp(),
      'reviewedBy': admin.uid,
      if (approvedStamp) 'approvedAt': FieldValue.serverTimestamp(),
    });
    batch.set(
      _db.collection(Audit.collection).doc(),
      Audit.entry(
        admin,
        action: action,
        targetType: 'vehicle',
        targetId: '${v.fleetId}:${v.id}',
        summary: summary,
      ),
    );
    await batch.commit();
  }

  Future<void> approve(VehicleRecord v) => _setStatus(
    v,
    VehicleStatus.approved,
    action: 'vehicle.approve',
    summary: 'Approved vehicle ${_label(v)}',
    approvedStamp: true,
  );

  Future<void> reject(VehicleRecord v, String reason) => _setStatus(
    v,
    VehicleStatus.rejected,
    action: 'vehicle.reject',
    summary: 'Rejected vehicle ${_label(v)}: $reason',
    reason: reason,
  );

  Future<void> block(VehicleRecord v, String reason) => _setStatus(
    v,
    VehicleStatus.suspended,
    action: 'vehicle.block',
    summary: 'Blocked vehicle ${_label(v)}: $reason',
    reason: reason,
  );

  Future<void> unblock(VehicleRecord v) => _setStatus(
    v,
    VehicleStatus.approved,
    action: 'vehicle.unblock',
    summary: 'Unblocked vehicle ${_label(v)}',
  );

  /// Puts the vehicle back in the review queue (for example when a paper
  /// expired or a complaint came in).
  Future<void> reopen(VehicleRecord v, String reason) => _setStatus(
    v,
    VehicleStatus.pending,
    action: 'vehicle.reopen',
    summary:
        'Re-opened review of vehicle ${_label(v)}'
        '${reason.isEmpty ? '' : ': $reason'}',
    reason: reason,
  );
}

/// Used by screens that show a vehicle's age of review.
String vehicleSubtitle(VehicleRecord v) => [
  if (v.info.year != 0) '${v.info.year}',
  if (v.info.color.isNotEmpty) v.info.color,
  if (v.info.fuelType.isNotEmpty) Fmt.humanize(v.info.fuelType),
].join(' · ');
