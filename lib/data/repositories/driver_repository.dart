import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/admin_user.dart';
import '../models/applicant.dart';
import 'audit_repository.dart';

/// A driver listed under a fleet (`fleets/{id}/members/{uid}`).
class FleetMemberRow {
  const FleetMemberRow({
    required this.id,
    required this.name,
    required this.phone,
    required this.email,
    required this.driverStatus,
    required this.isOwner,
  });

  final String id;
  final String name;
  final String phone;
  final String email;
  final String driverStatus;
  final bool isOwner;

  factory FleetMemberRow.fromDoc(
    QueryDocumentSnapshot<Map<String, dynamic>> d,
  ) {
    final m = d.data();
    return FleetMemberRow(
      id: d.id,
      name: m['name'] as String? ?? '',
      phone: m['phone'] as String? ?? '',
      email: m['email'] as String? ?? '',
      driverStatus: m['driverStatus'] as String? ?? AppStatus.onboarding,
      isOwner: m['isOwner'] == true,
    );
  }
}

/// Reviews and account control for drivers (`driver_applications`) and fleet
/// owners (`fleets`). Every action is one atomic batch together with its audit
/// entry, and touches only these fields: status, the reason field,
/// documentReviews, approvedCategories, reviewedAt/By, approvedAt.
class DriverRepository {
  DriverRepository(this._db, this._admin);

  final FirebaseFirestore _db;
  final AdminUser Function() _admin;

  DocumentReference<Map<String, dynamic>> _ref(ApplicantKind kind, String id) =>
      _db.collection(kind.collection).doc(id);

  Applicant _parse(
    ApplicantKind kind,
    DocumentSnapshot<Map<String, dynamic>> d,
  ) => kind == ApplicantKind.driver
      ? Applicant.fromDriverDoc(d)
      : Applicant.fromFleetDoc(d);

  Stream<List<Applicant>> watchApplicants(ApplicantKind kind) => _db
      .collection(kind.collection)
      .limit(1500)
      .snapshots()
      .map((s) => s.docs.map((d) => _parse(kind, d)).toList());

  /// Number of accounts waiting for a decision (sidebar badge).
  Stream<int> watchPendingCount(ApplicantKind kind) => _db
      .collection(kind.collection)
      .where(
        'status',
        whereIn: const [AppStatus.pendingReview, AppStatus.activationReview],
      )
      .snapshots()
      .map((s) => s.size);

  Stream<Applicant?> watchApplicant(ApplicantKind kind, String id) =>
      _ref(kind, id).snapshots().map((s) => s.exists ? _parse(kind, s) : null);

  Stream<List<FleetMemberRow>> watchFleetMembers(String fleetId) => _db
      .collection('fleets')
      .doc(fleetId)
      .collection('members')
      .snapshots()
      .map((s) => s.docs.map(FleetMemberRow.fromDoc).toList());

  // ----- document review

  Future<void> reviewDocument(
    Applicant a,
    String key, {
    required bool approve,
    String reason = '',
    DateTime? expiresAt,
  }) async {
    final admin = _admin();
    final batch = _db.batch();
    batch.update(_ref(a.kind, a.id), {
      'documentReviews.$key': {
        'status': approve ? 'approved' : 'rejected',
        'reason': approve ? '' : reason,
        'reviewedAt': FieldValue.serverTimestamp(),
        'reviewedBy': admin.uid,
        'reviewedByName': admin.displayName,
        if (approve && expiresAt != null)
          'expiresAt': Timestamp.fromDate(expiresAt),
      },
    });
    batch.set(
      _db.collection(Audit.collection).doc(),
      Audit.entry(
        admin,
        action: approve ? 'document.approve' : 'document.reject',
        targetType: a.kind.name,
        targetId: a.id,
        summary:
            '${approve ? 'Approved' : 'Rejected'} ${DocCatalog.title(key)} of ${a.name}'
            '${approve || reason.isEmpty ? '' : ': $reason'}',
      ),
    );
    await batch.commit();
  }

  /// Marks every uploaded document that is still pending as approved.
  Future<void> approveAllDocuments(Applicant a) async {
    final pending = a.documents.where(
      (d) => d.hasFile && d.state != DocState.approved,
    );
    if (pending.isEmpty) return;
    final admin = _admin();
    final updates = <String, dynamic>{};
    for (final d in pending) {
      updates['documentReviews.${d.key}'] = {
        'status': 'approved',
        'reason': '',
        'reviewedAt': FieldValue.serverTimestamp(),
        'reviewedBy': admin.uid,
        'reviewedByName': admin.displayName,
      };
    }
    final batch = _db.batch();
    batch.update(_ref(a.kind, a.id), updates);
    batch.set(
      _db.collection(Audit.collection).doc(),
      Audit.entry(
        admin,
        action: 'document.approve_all',
        targetType: a.kind.name,
        targetId: a.id,
        summary: 'Approved ${pending.length} document(s) of ${a.name}',
      ),
    );
    await batch.commit();
  }

  // ----- account decisions

  Future<void> _setStatus(
    Applicant a,
    String status, {
    required String action,
    required String summary,
    String reason = '',
    Map<String, dynamic> extra = const {},
    bool forceOffline = false,
  }) async {
    final admin = _admin();
    final batch = _db.batch();
    batch.update(_ref(a.kind, a.id), {
      'status': status,
      a.kind.reasonField: reason.isEmpty ? FieldValue.delete() : reason,
      'reviewedAt': FieldValue.serverTimestamp(),
      'reviewedBy': admin.uid,
      ...extra,
    });
    if (forceOffline && a.isDriver) {
      // Same shape the driver app writes when going offline.
      batch.set(_db.collection('driver_locations').doc(a.id), {
        'uid': a.id,
        'online': false,
        'busy': false,
        'location': FieldValue.delete(),
        'geohash': FieldValue.delete(),
        'heading': FieldValue.delete(),
        'speed': FieldValue.delete(),
        'accuracy': FieldValue.delete(),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    }
    batch.set(
      _db.collection(Audit.collection).doc(),
      Audit.entry(
        admin,
        action: action,
        targetType: a.kind.name,
        targetId: a.id,
        summary: summary,
      ),
    );
    await batch.commit();
  }

  /// Approves the account. [categories] (drivers only) overrides the ride
  /// categories worked out from the vehicle; pass null to keep automatic.
  Future<void> approve(Applicant a, {List<String>? categories}) => _setStatus(
    a,
    AppStatus.active,
    action: '${a.kind.name}.approve',
    summary: 'Approved ${a.kind.label.toLowerCase()} ${a.name}',
    extra: {
      'approvedAt': FieldValue.serverTimestamp(),
      if (categories != null) 'approvedCategories': categories,
    },
  );

  Future<void> reject(Applicant a, String reason) => _setStatus(
    a,
    AppStatus.rejected,
    action: '${a.kind.name}.reject',
    summary: 'Rejected ${a.kind.label.toLowerCase()} ${a.name}: $reason',
    reason: reason,
  );

  /// Sends the driver back to the setup flow so they can fix and re-upload
  /// documents, then submit for review again.
  Future<void> requestChanges(Applicant a, String reason) => _setStatus(
    a,
    AppStatus.onboarding,
    action: '${a.kind.name}.request_changes',
    summary: 'Asked ${a.name} to fix documents: $reason',
    reason: reason,
  );

  Future<void> block(Applicant a, String reason) => _setStatus(
    a,
    AppStatus.suspended,
    action: '${a.kind.name}.block',
    summary: 'Blocked ${a.kind.label.toLowerCase()} ${a.name}: $reason',
    reason: reason,
    forceOffline: true,
  );

  Future<void> unblock(Applicant a) => _setStatus(
    a,
    AppStatus.active,
    action: '${a.kind.name}.unblock',
    summary: 'Unblocked ${a.kind.label.toLowerCase()} ${a.name}',
  );

  /// Decision on an independent driver's own car:
  /// [ReviewInfo.approved], [ReviewInfo.rejected] or
  /// [ReviewInfo.changesRequested]. "Changes requested" also sends the driver
  /// back to the setup flow with the message, so they can fix the car.
  Future<void> reviewVehicle(
    Applicant a, {
    required String status,
    String reason = '',
  }) async {
    final admin = _admin();
    final batch = _db.batch();
    final label = a.vehicle.plate.isEmpty
        ? a.vehicle.title
        : '${a.vehicle.title} (${a.vehicle.plate})';
    batch.update(_ref(a.kind, a.id), {
      'vehicleReview': {
        'status': status,
        'reason': status == ReviewInfo.approved ? '' : reason,
        'reviewedAt': FieldValue.serverTimestamp(),
        'reviewedBy': admin.uid,
        'reviewedByName': admin.displayName,
      },
      if (status == ReviewInfo.changesRequested) ...{
        'status': AppStatus.onboarding,
        'statusReason': 'Vehicle: $reason',
      },
    });
    batch.set(
      _db.collection(Audit.collection).doc(),
      Audit.entry(
        admin,
        action: 'driver.vehicle_$status',
        targetType: 'driver',
        targetId: a.id,
        summary: switch (status) {
          ReviewInfo.approved => 'Approved the vehicle $label of ${a.name}',
          ReviewInfo.rejected =>
            'Rejected the vehicle $label of ${a.name}: $reason',
          _ => 'Asked ${a.name} to fix the vehicle $label: $reason',
        },
      ),
    );
    await batch.commit();
  }

  /// Puts an account back in the review queue (expired papers, a complaint,
  /// a new check). Works for drivers and fleet owners.
  Future<void> reopenReview(Applicant a, {String reason = ''}) => _setStatus(
    a,
    AppStatus.pendingReview,
    action: '${a.kind.name}.reopen',
    summary:
        'Re-opened review of ${a.kind.label.toLowerCase()} ${a.name}'
        '${reason.isEmpty ? '' : ': $reason'}',
    reason: reason,
  );
}
