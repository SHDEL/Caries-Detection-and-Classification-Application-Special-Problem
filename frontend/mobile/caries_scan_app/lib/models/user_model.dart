/// [UserModel] ข้อมูลผู้ใช้งานระบบ
class UserModel {
  final int id;
  final String uid;
  final String email;
  final String username;
  final DateTime? createdAt;

  UserModel({
    required this.id,
    required this.uid,
    required this.email,
    required this.username,
    this.createdAt,
  });

  factory UserModel.fromJson(Map<String, dynamic> json) {
    return UserModel(
      id: json['id'] is int
          ? json['id'] as int
          : int.tryParse(json['id']?.toString() ?? '') ?? 0,
      uid: json['uid'] as String? ?? '',
      email: json['email'] as String? ?? '',
      username: json['username'] as String? ?? '',
      createdAt: json['createdAt'] != null
          ? DateTime.tryParse(json['createdAt'].toString())
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'uid': uid,
      'email': email,
      'username': username,
      'createdAt': createdAt?.toIso8601String(),
    };
  }
}
