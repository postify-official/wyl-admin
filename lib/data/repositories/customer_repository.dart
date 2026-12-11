import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/admin_user.dart';
import '../models/customer.dart';
import 'audit_repository.dart';

class CustomerRepository {
  CustomerRepository(this._db, this._admin);

  final FirebaseFirestore _db;
  final AdminUser Function() _admin;

  CollectionReference<Map<String, dynamic>> get _col =>
      _db.collection('passengers');

  /// Firestore cannot search inside text, so the list loads up to 2000
  /// customers and the screen filters them locally. For a bigger customer
  /// base, add a search service (Algolia / Typesense) behind this method.
  Stream<List<Customer>> watchCustomers({int limit = 2000}) => _col
      .limit(limit)
      .snapshots()
      .map((s) => s.docs.map(Customer.fromDoc).toList());

  Stream<Customer?> watchCustomer(String id) => _col
      .doc(id)
      .snapshots()
      .map((s) => s.exists ? Customer.fromDoc(s) : null);

  Future<void> block(Customer c, String reason) async {
    final admin = _admin();
    final batch = _db.batch();
    batch.update(_col.doc(c.id), {
      'blocked': true,
      'blockedReason': reason,
      'blockedAt': FieldValue.serverTimestamp(),
      'blockedBy': admin.uid,
    });
    batch.set(
      _db.collection(Audit.collection).doc(),
      Audit.entry(
        admin,
        action: 'customer.block',
        targetType: 'customer',
        targetId: c.id,
        summary: 'Blocked customer ${c.name}: $reason',
      ),
    );
    await batch.commit();
  }

  Future<void> unblock(Customer c) async {
    final admin = _admin();
    final batch = _db.batch();
    batch.update(_col.doc(c.id), {
      'blocked': false,
      'blockedReason': FieldValue.delete(),
      'blockedAt': FieldValue.delete(),
      'blockedBy': FieldValue.delete(),
      'unblockedAt': FieldValue.serverTimestamp(),
    });
    batch.set(
      _db.collection(Audit.collection).doc(),
      Audit.entry(
        admin,
        action: 'customer.unblock',
        targetType: 'customer',
        targetId: c.id,
        summary: 'Unblocked customer ${c.name}',
      ),
    );
    await batch.commit();
  }
}
