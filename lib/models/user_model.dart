import 'dart:convert';

enum UserRole {
  admin,
  member;

  static UserRole fromString(String value) {
    return switch (value.toLowerCase().trim()) {
      'admin' => UserRole.admin,
      _ => UserRole.member,
    };
  }

  String get label => switch (this) {
        UserRole.admin => 'Admin',
        UserRole.member => 'Member',
      };

  bool get isAdmin => this == UserRole.admin;
}

class UserModel {
  const UserModel({
    required this.id,
    required this.username,
    required this.fullName,
    required this.role,
    required this.isActive,
    this.createdAt,
  });

  final int id;
  final String username;
  final String fullName;
  final UserRole role;
  final bool isActive;
  final String? createdAt;

  factory UserModel.fromMap(Map<String, dynamic> map) {
    final rawActive = map['is_active'];
    final active = rawActive == true || rawActive == 1 || rawActive == '1';

    return UserModel(
      id: (map['id'] as num).toInt(),
      username: map['username'] as String,
      fullName: (map['full_name'] as String?) ?? (map['username'] as String),
      role: UserRole.fromString((map['role'] as String?) ?? 'member'),
      isActive: active,
      createdAt: map['created_at'] as String?,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'username': username,
      'full_name': fullName,
      'role': role.name,
      'is_active': isActive ? 1 : 0,
      'created_at': createdAt,
    };
  }

  String toJson() => jsonEncode(toMap());

  factory UserModel.fromJson(String source) =>
      UserModel.fromMap(jsonDecode(source) as Map<String, dynamic>);
}
