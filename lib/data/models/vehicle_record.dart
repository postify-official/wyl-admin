import 'package:cloud_firestore/cloud_firestore.dart';

import 'applicant.dart';

/// Status values of `fleets/{fleetId}/vehicles/{id}.status` (same strings the
/// fleet app writes and reads).
abstract final class VehicleStatus {
  static const pending = 'pending';
  static const approved = 'approved';
  static const rejected = 'rejected';
  static const suspended = 'suspended';

  static String label(String s) => switch (s) {
    approved => 'Approved',
    rejected => 'Rejected',
    suspended => 'Blocked',
    _ => 'Under review',
  };
}

/// Admin read model of one fleet vehicle.
class VehicleRecord {
  const VehicleRecord({
    required this.id,
    required this.fleetId,
    required this.status,
    required this.info,
    required this.documents,
    required this.missing,
    this.reason = '',
    this.assignedTo,
    this.createdAt,
  });

  final String id;
  final String fleetId;
  final String status;
  final String reason;
  final VehicleInfo info;
  final String? assignedTo;
  final DateTime? createdAt;
  final List<ApplicantDocument> documents;

  /// Required papers that were not uploaded.
  final List<String> missing;

  bool get approved => status == VehicleStatus.approved;
  bool get pending => status == VehicleStatus.pending;
  bool get blocked => status == VehicleStatus.suspended;
  bool get hasDriver => assignedTo != null && assignedTo!.isNotEmpty;

  String get title => info.title.isEmpty ? 'Unnamed vehicle' : info.title;

  int get approvedCount {
    final now = DateTime.now();
    return documents.where((d) => d.isValid(now)).length;
  }

  int get rejectedCount =>
      documents.where((d) => d.state == DocState.rejected).length;
  int get pendingCount =>
      documents.where((d) => d.state == DocState.pending).length;
  int get requiredCount => documents.length + missing.length;

  int get expiredCount {
    final now = DateTime.now();
    return documents.where((d) => d.isExpired(now)).length;
  }

  int get expiringSoonCount {
    final now = DateTime.now();
    return documents.where((d) => d.expiresSoon(now)).length;
  }

  bool get hasExpiryIssue => expiredCount > 0 || expiringSoonCount > 0;

  /// No rejected or expired paper. Missing papers only warn (the admin can
  /// still approve).
  bool get canApprove => rejectedCount == 0 && expiredCount == 0;

  String searchText(String fleetName) => [
    id,
    info.make,
    info.model,
    info.plate,
    info.color,
    fleetName,
  ].join(' ').toLowerCase();

  factory VehicleRecord.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final m = doc.data() ?? const <String, dynamic>{};
    final docs = parseDocuments(m);
    final have = docs.where((d) => d.hasFile).map((d) => d.key).toSet();
    final created = m['createdAt'];
    return VehicleRecord(
      id: doc.id,
      // fleets/{fleetId}/vehicles/{id}
      fleetId: doc.reference.parent.parent?.id ?? '',
      status: m['status'] as String? ?? VehicleStatus.pending,
      reason: m['statusReason'] as String? ?? '',
      info: VehicleInfo.fromMap(m),
      assignedTo: m['assignedTo'] as String?,
      createdAt: created is Timestamp ? created.toDate() : null,
      documents: docs,
      missing: DocCatalog.vehicleKeys.where((k) => !have.contains(k)).toList(),
    );
  }
}
