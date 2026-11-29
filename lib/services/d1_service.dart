import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config/env_config.dart';

class D1Exception implements Exception {
  D1Exception(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => 'D1Exception($statusCode): $message';
}

class D1Service {
  D1Service({
    http.Client? client,
    String? baseUrl,
    String? accountId,
    String? databaseId,
    String? apiToken,
  })  : _client = client ?? http.Client(),
        _baseUrl = baseUrl,
        _accountId = accountId,
        _databaseId = databaseId,
        _apiToken = apiToken;

  final http.Client _client;
  final String? _baseUrl;
  final String? _accountId;
  final String? _databaseId;
  final String? _apiToken;

  Uri get _queryUri {
    final base = _baseUrl ?? EnvConfig.cloudflareD1ApiBaseUrl;
    final account = _accountId ?? EnvConfig.cloudflareAccountId;
    final dbId = _databaseId ?? EnvConfig.cloudflareD1DatabaseId;
    return Uri.parse('$base/accounts/$account/d1/database/$dbId/query');
  }

  String get _token => _apiToken ?? EnvConfig.cloudflareApiToken;

  Future<List<Map<String, dynamic>>> query(
    String sql, {
    List<Object?> params = const [],
  }) async {
    final http.Response response;
    try {
      response = await _client
          .post(
            _queryUri,
            headers: {
              'Authorization': 'Bearer $_token',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'sql': sql,
              if (params.isNotEmpty) 'params': params,
            }),
          )
          .timeout(const Duration(seconds: 15));
    } catch (e) {
      throw D1Exception('Gagal terhubung ke server database: $e');
    }

    final Map<String, dynamic> decoded;
    try {
      decoded = jsonDecode(response.body) as Map<String, dynamic>;
    } catch (_) {
      throw D1Exception(
        'Respon database tidak valid.',
        statusCode: response.statusCode,
      );
    }

    if (response.statusCode < 200 ||
        response.statusCode >= 300 ||
        decoded['success'] != true) {
      final errors = decoded['errors'] as List<dynamic>?;
      final firstError = errors != null && errors.isNotEmpty
          ? (errors.first as Map<String, dynamic>)['message']?.toString()
          : null;
      throw D1Exception(
        firstError ?? 'Query D1 gagal (HTTP ${response.statusCode}).',
        statusCode: response.statusCode,
      );
    }

    final resultList = decoded['result'] as List<dynamic>? ?? const [];
    if (resultList.isEmpty) {
      return const [];
    }

    final firstResult = resultList.first as Map<String, dynamic>;
    final rows = firstResult['results'] as List<dynamic>? ?? const [];
    return rows
        .map((row) => Map<String, dynamic>.from(row as Map))
        .toList(growable: false);
  }
}
