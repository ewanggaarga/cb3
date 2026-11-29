import '../models/user_model.dart';
import 'auth_service.dart';
import 'd1_service.dart';

class UserManagementException implements Exception {
  UserManagementException(this.message);

  final String message;

  @override
  String toString() => message;
}

class UserService {
  UserService({D1Service? d1Service}) : _d1Service = d1Service ?? D1Service();

  final D1Service _d1Service;

  Future<List<UserModel>> getUsers() async {
    try {
      final rows = await _d1Service.query(
        'SELECT id, username, full_name, role, is_active, created_at '
        'FROM users '
        'ORDER BY CASE WHEN role = \'admin\' THEN 0 ELSE 1 END, id ASC;',
      );
      return rows.map(UserModel.fromMap).toList(growable: false);
    } on D1Exception catch (e) {
      throw UserManagementException(e.message);
    }
  }

  Future<void> createUser({
    required String username,
    required String fullName,
    required String password,
    required UserRole role,
    bool isActive = true,
  }) async {
    final cleanUsername = username.trim().toLowerCase();
    final cleanFullName = fullName.trim();

    if (cleanUsername.isEmpty) {
      throw UserManagementException('Username wajib diisi.');
    }
    if (cleanUsername.contains(' ')) {
      throw UserManagementException('Username tidak boleh mengandung spasi.');
    }
    if (cleanFullName.isEmpty) {
      throw UserManagementException('Nama lengkap wajib diisi.');
    }
    if (password.length < 6) {
      throw UserManagementException('Password minimal 6 karakter.');
    }

    final hash = AuthService.hashPassword(password);

    try {
      await _d1Service.query(
        'INSERT INTO users (username, full_name, password_hash, role, is_active) '
        'VALUES (?, ?, ?, ?, ?);',
        params: [
          cleanUsername,
          cleanFullName,
          hash,
          role.name,
          isActive ? 1 : 0,
        ],
      );
    } on D1Exception catch (e) {
      if (e.message.toLowerCase().contains('unique')) {
        throw UserManagementException(
          'Username "$cleanUsername" sudah digunakan.',
        );
      }
      throw UserManagementException(e.message);
    }
  }

  Future<void> updateUser({
    required int id,
    required String username,
    required String fullName,
    String? newPassword,
    required UserRole role,
    required bool isActive,
  }) async {
    final cleanUsername = username.trim().toLowerCase();
    final cleanFullName = fullName.trim();

    if (cleanUsername.isEmpty) {
      throw UserManagementException('Username wajib diisi.');
    }
    if (cleanUsername.contains(' ')) {
      throw UserManagementException('Username tidak boleh mengandung spasi.');
    }
    if (cleanFullName.isEmpty) {
      throw UserManagementException('Nama lengkap wajib diisi.');
    }

    final hasNewPassword = newPassword != null && newPassword.isNotEmpty;
    if (hasNewPassword && newPassword.length < 6) {
      throw UserManagementException('Password baru minimal 6 karakter.');
    }

    try {
      if (hasNewPassword) {
        final hash = AuthService.hashPassword(newPassword);
        await _d1Service.query(
          'UPDATE users SET username = ?, full_name = ?, password_hash = ?, '
          'role = ?, is_active = ?, updated_at = datetime(\'now\') '
          'WHERE id = ?;',
          params: [
            cleanUsername,
            cleanFullName,
            hash,
            role.name,
            isActive ? 1 : 0,
            id,
          ],
        );
      } else {
        await _d1Service.query(
          'UPDATE users SET username = ?, full_name = ?, role = ?, '
          'is_active = ?, updated_at = datetime(\'now\') '
          'WHERE id = ?;',
          params: [
            cleanUsername,
            cleanFullName,
            role.name,
            isActive ? 1 : 0,
            id,
          ],
        );
      }
    } on D1Exception catch (e) {
      if (e.message.toLowerCase().contains('unique')) {
        throw UserManagementException(
          'Username "$cleanUsername" sudah digunakan.',
        );
      }
      throw UserManagementException(e.message);
    }
  }

  Future<void> toggleActive(int id, bool isActive) async {
    try {
      await _d1Service.query(
        'UPDATE users SET is_active = ?, updated_at = datetime(\'now\') '
        'WHERE id = ?;',
        params: [isActive ? 1 : 0, id],
      );
    } on D1Exception catch (e) {
      throw UserManagementException(e.message);
    }
  }

  Future<void> deleteUser(int id) async {
    try {
      await _d1Service.query(
        'DELETE FROM users WHERE id = ?;',
        params: [id],
      );
    } on D1Exception catch (e) {
      throw UserManagementException(e.message);
    }
  }
}
