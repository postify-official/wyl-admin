import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/admin_user.dart';
import '../models/audit_entry.dart';

/// Builds the audit line that every admin write adds to its own batch, so an
/// action and its log entry succeed or fail together.
abstract final class Audit {
  static const collection = 'admin_audit';

  static Map<String, dynamic> entry(
    AdminUser admin, {
    required String action,
    required String targetType,
    required String targetId,
    required String summary,
  }) => {
    'adminUid': admin.uid,
    'adminName': admin.displayName,
    'adminEmail': admin.email,
    'action': action,
    'targetType': targetType,
    'targetId': targetId,
    'summary': summary,
    'createdAt': FieldValue.serverTimestamp(),
  };
}

class AuditRepository {
  AuditRepository(this._db);
  final FirebaseFirestore _db;

  Stream<List<AuditEntry>> watchRecent({int limit = 300}) => _db
      .collection(Audit.collection)
      .orderBy('createdAt', descending: true)
      .limit(limit)
      .snapshots()
      .map((s) => s.docs.map(AuditEntry.fromDoc).toList());
}
