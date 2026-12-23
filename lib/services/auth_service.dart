import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/user_model.dart';
import 'api_service.dart';

class AuthException implements Exception {
  AuthException(this.message);

  final String message;

  @override
  String toString() => message;
}

class AuthService {
  AuthService({ApiService? apiService})
      : _apiService = apiService ?? ApiService();

  static const _saltPrefix = 'cb3_salt:';
  static const _sessionKey = 'cb3_current_user';

  final ApiService _apiService;

  static String hashPassword(String password) {
    final bytes = utf8.encode('$_saltPrefix$password');
    return sha256.convert(bytes).toString();
  }

  Future<UserModel> login({
    required String username,
    required String password,
  }) async {
    final cleanUsername = username.trim();
    if (cleanUsername.isEmpty || password.isEmpty) {
      throw AuthException('Username dan password wajib diisi.');
    }

    final List<Map<String, dynamic>> rows;
    try {
      rows = await _apiService.query(
        'SELECT id, username, full_name, password_hash, role, is_active, created_at '
        'FROM users WHERE LOWER(username) = LOWER(?) LIMIT 1;',
        params: [cleanUsername],
      );
    } on ApiException catch (e) {
      throw AuthException(e.message);
    }

    if (rows.isEmpty) {
      throw AuthException('Username atau password salah.');
    }

    final row = rows.first;
    final storedHash = (row['password_hash'] ?? '').toString();
    final inputHash = hashPassword(password);

    if (storedHash != inputHash) {
      throw AuthException('Username atau password salah.');
    }

    final user = UserModel.fromMap(row);
    if (!user.isActive) {
      throw AuthException('Akun Anda sedang dinonaktifkan. Hubungi Admin.');
    }

    await _saveSession(user);
    return user;
  }

  /// Mengambil sesi login yang tersimpan secara permanen di perangkat.
  /// Sesi akan tetap aktif terus (termasuk saat aplikasi ditutup/restart)
  /// sampai pengguna menekan tombol Keluar / Logout.
  Future<UserModel?> getSavedUser() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_sessionKey);
    if (raw == null || raw.isEmpty) {
      return null;
    }
    try {
      return UserModel.fromJson(raw);
    } catch (_) {
      return null;
    }
  }

  Future<void> changePassword({
    required int userId,
    required String currentPassword,
    required String newPassword,
  }) async {
    if (currentPassword.isEmpty || newPassword.isEmpty) {
      throw AuthException('Password lama dan password baru wajib diisi.');
    }
    if (newPassword.length < 6) {
      throw AuthException('Password baru minimal 6 karakter.');
    }
    if (newPassword == currentPassword) {
      throw AuthException(
        'Password baru tidak boleh sama dengan password lama.',
      );
    }

    final List<Map<String, dynamic>> rows;
    try {
      rows = await _apiService.query(
        'SELECT password_hash FROM users WHERE id = ? LIMIT 1;',
        params: [userId],
      );
    } on ApiException catch (e) {
      throw AuthException(e.message);
    }

    if (rows.isEmpty) {
      throw AuthException('Akun tidak ditemukan.');
    }

    final storedHash = (rows.first['password_hash'] ?? '').toString();
    if (storedHash != hashPassword(currentPassword)) {
      throw AuthException('Password lama tidak sesuai.');
    }

    try {
      await _apiService.query(
        'UPDATE users SET password_hash = ?, updated_at = UTC_TIMESTAMP() '
        'WHERE id = ?;',
        params: [hashPassword(newPassword), userId],
      );
    } on ApiException catch (e) {
      throw AuthException(e.message);
    }
  }

  Future<void> logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_sessionKey);
  }

  Future<void> _saveSession(UserModel user) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_sessionKey, user.toJson());
  }
}
