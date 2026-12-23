class UserProfile {
  const UserProfile({
    required this.id,
    required this.fullName,
    required this.email,
    required this.phone,
    required this.createdAt,
  });

  final String id;
  final String fullName;
  final String email;
  final String phone;
  final DateTime createdAt;

  factory UserProfile.fromJson(Map<String, dynamic> j) => UserProfile(
        id: j['id'] as String,
        fullName: j['full_name'] as String,
        email: j['email'] as String,
        phone: j['phone'] as String,
        createdAt: DateTime.parse(j['created_at'] as String).toLocal(),
      );
}
