import 'package:cloud_firestore/cloud_firestore.dart';

/// Admin read model of `passengers/{uid}`.
///
/// `blocked` is added by the admin panel. The passenger app must honour it
/// (see passenger_app_patch.md).
class Customer {
  const Customer({
    required this.id,
    required this.name,
    this.email = '',
    this.phone = '',
    this.language = 'en',
    this.createdAt,
    this.blocked = false,
    this.blockedReason = '',
    this.blockedAt,
  });

  final String id;
  final String name;
  final String email;
  final String phone;
  final String language;
  final DateTime? createdAt;
  final bool blocked;
  final String blockedReason;
  final DateTime? blockedAt;

  String get searchText => [id, name, email, phone].join(' ').toLowerCase();

  static DateTime? _dt(dynamic v) => v is Timestamp ? v.toDate() : null;

  factory Customer.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final m = doc.data() ?? const <String, dynamic>{};
    Map<String, dynamic> sub(String k) => m[k] is Map
        ? Map<String, dynamic>.from(m[k] as Map)
        : <String, dynamic>{};
    final personal = sub('personal');
    final first = personal['firstName'] as String? ?? '';
    final last = personal['lastName'] as String? ?? '';
    final full = '$first $last'.trim();
    return Customer(
      id: doc.id,
      name: full.isEmpty ? 'Unnamed customer' : full,
      email: personal['email'] as String? ?? '',
      phone: personal['phone'] as String? ?? '',
      language: sub('preferences')['language'] as String? ?? 'en',
      createdAt: _dt(m['createdAt']),
      blocked: m['blocked'] == true,
      blockedReason: m['blockedReason'] as String? ?? '',
      blockedAt: _dt(m['blockedAt']),
    );
  }
}
