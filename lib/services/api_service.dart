import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config/env_config.dart';

class ApiException implements Exception {
  ApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => 'ApiException($statusCode): $message';
}

/// Client HTTP murni untuk berkomunikasi dengan CB3 API Backend (`api-backend/`).
class ApiService {
  ApiService({
    http.Client? client,
    String? baseUrl,
    String? secretKey,
  })  : _client = client ?? http.Client(),
        _baseUrl = baseUrl,
        _secretKey = secretKey;

  final http.Client _client;
  final String? _baseUrl;
  final String? _secretKey;

  String get _resolvedBaseUrl => _baseUrl ?? EnvConfig.apiBaseUrl;
  String get _resolvedSecret => _secretKey ?? EnvConfig.apiSecretKey;

  Future<List<Map<String, dynamic>>> query(
    String sql, {
    List<Object?> params = const [],
  }) async {
    final url = _resolvedBaseUrl;
    final http.Response response;
    try {
      response = await _client
          .post(
            Uri.parse(url),
            headers: {
              'Content-Type': 'application/json',
              if (_resolvedSecret.isNotEmpty) 'X-API-Key': _resolvedSecret,
            },
            body: jsonEncode({
              'sql': sql,
              'params': params,
            }),
          )
          .timeout(const Duration(seconds: 20));
    } catch (e) {
      throw ApiException('Gagal terhubung ke server backend ($url): $e');
    }

    final Map<String, dynamic> decoded;
    try {
      decoded = jsonDecode(response.body) as Map<String, dynamic>;
    } catch (_) {
      throw ApiException(
        'Respon server backend tidak valid (HTTP ${response.statusCode}).',
        statusCode: response.statusCode,
      );
    }

    if (response.statusCode < 200 ||
        response.statusCode >= 300 ||
        decoded['success'] != true) {
      throw ApiException(
        (decoded['message'] as String?) ??
            'Permintaan ke backend gagal (HTTP ${response.statusCode}).',
        statusCode: response.statusCode,
      );
    }

    final rows = decoded['rows'] as List<dynamic>? ?? const [];
    return rows
        .map((row) => Map<String, dynamic>.from(row as Map))
        .toList(growable: false);
  }

  /// Menjalankan query INSERT dan mengembalikan `last_insert_id` dari backend.
  Future<int?> executeAndReturnId(
    String sql, {
    List<Object?> params = const [],
  }) async {
    final url = _resolvedBaseUrl;
    final http.Response response;
    try {
      response = await _client
          .post(
            Uri.parse(url),
            headers: {
              'Content-Type': 'application/json',
              if (_resolvedSecret.isNotEmpty) 'X-API-Key': _resolvedSecret,
            },
            body: jsonEncode({
              'sql': sql,
              'params': params,
            }),
          )
          .timeout(const Duration(seconds: 20));
    } catch (e) {
      throw ApiException('Gagal terhubung ke server backend ($url): $e');
    }

    final Map<String, dynamic> decoded;
    try {
      decoded = jsonDecode(response.body) as Map<String, dynamic>;
    } catch (_) {
      throw ApiException(
        'Respon server backend tidak valid (HTTP ${response.statusCode}).',
        statusCode: response.statusCode,
      );
    }

    if (response.statusCode < 200 ||
        response.statusCode >= 300 ||
        decoded['success'] != true) {
      throw ApiException(
        (decoded['message'] as String?) ??
            'Permintaan ke backend gagal (HTTP ${response.statusCode}).',
        statusCode: response.statusCode,
      );
    }

    final rawId = decoded['last_insert_id'];
    if (rawId is num) return rawId.toInt();
    return int.tryParse(rawId?.toString() ?? '');
  }
}
