import 'dart:convert';

enum UserRole {
  admin,
  member,
  referral;

  static UserRole fromString(String value) {
    return switch (value.toLowerCase().trim()) {
      'admin' => UserRole.admin,
      'referral' => UserRole.referral,
      _ => UserRole.member,
    };
  }

  String get label => switch (this) {
        UserRole.admin => 'Admin',
        UserRole.member => 'Member',
        UserRole.referral => 'Referral',
      };

  bool get isAdmin => this == UserRole.admin;
  bool get isMember => this == UserRole.member;
  bool get isReferral => this == UserRole.referral;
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
      id: _parseInt(map['id']),
      username: (map['username'] ?? '').toString(),
      fullName: (map['full_name'] ?? map['username'] ?? '').toString(),
      role: UserRole.fromString((map['role'] ?? 'member').toString()),
      isActive: active,
      createdAt: map['created_at']?.toString(),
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

  static int _parseInt(Object? value) {
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }
}
