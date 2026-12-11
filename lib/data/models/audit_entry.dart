import 'package:cloud_firestore/cloud_firestore.dart';

/// One line of the admin activity log (`admin_audit/{id}`).
class AuditEntry {
  const AuditEntry({
    required this.id,
    required this.adminName,
    required this.adminEmail,
    required this.action,
    required this.targetType,
    required this.targetId,
    required this.summary,
    this.createdAt,
  });

  final String id;
  final String adminName;
  final String adminEmail;

  /// Machine name, e.g. `driver.approve`, `ride.cancel`, `fare.update`.
  final String action;
  final String targetType;
  final String targetId;
  final String summary;
  final DateTime? createdAt;

  factory AuditEntry.fromDoc(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final m = doc.data();
    final ts = m['createdAt'];
    return AuditEntry(
      id: doc.id,
      adminName: m['adminName'] as String? ?? '',
      adminEmail: m['adminEmail'] as String? ?? '',
      action: m['action'] as String? ?? '',
      targetType: m['targetType'] as String? ?? '',
      targetId: m['targetId'] as String? ?? '',
      summary: m['summary'] as String? ?? '',
      createdAt: ts is Timestamp ? ts.toDate() : null,
    );
  }
}
