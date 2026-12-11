/// The signed-in administrator (`admins/{uid}`).
class AdminUser {
  const AdminUser({
    required this.uid,
    required this.email,
    required this.name,
    this.role = 'admin',
  });

  final String uid;
  final String email;
  final String name;
  final String role;

  String get displayName => name.isNotEmpty ? name : email;

  factory AdminUser.fromMap(
    String uid,
    String authEmail,
    Map<String, dynamic>? m,
  ) {
    final data = m ?? const <String, dynamic>{};
    return AdminUser(
      uid: uid,
      email: (data['email'] as String?)?.trim().isNotEmpty == true
          ? (data['email'] as String).trim()
          : authEmail,
      name: (data['name'] as String?)?.trim() ?? '',
      role: (data['role'] as String?)?.trim().isNotEmpty == true
          ? (data['role'] as String).trim()
          : 'admin',
    );
  }
}
