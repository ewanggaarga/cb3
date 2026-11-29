import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../config/env_config.dart';

class DriveUploadException implements Exception {
  DriveUploadException(this.message);

  final String message;

  @override
  String toString() => message;
}

class UploadedAttachment {
  const UploadedAttachment({
    required this.url,
    required this.name,
  });

  final String url;
  final String name;
}

class DriveUploadService {
  DriveUploadService({
    http.Client? client,
    String? uploadUrl,
    String? secret,
  })  : _client = client ?? http.Client(),
        _uploadUrl = uploadUrl,
        _secret = secret;

  final http.Client _client;
  final String? _uploadUrl;
  final String? _secret;

  String? get _resolvedUrl => _uploadUrl ?? EnvConfig.googleDriveUploadUrl;
  String get _resolvedSecret => _secret ?? EnvConfig.googleDriveUploadSecret;

  bool get isConfigured => _resolvedUrl != null && _resolvedUrl!.isNotEmpty;

  Future<UploadedAttachment> uploadBytes({
    required Uint8List bytes,
    required String fileName,
    String? mimeType,
  }) async {
    final url = _resolvedUrl;
    if (url == null || url.isEmpty) {
      throw DriveUploadException(
        'GOOGLE_DRIVE_UPLOAD_URL belum diatur di .env. '
        'Deploy scripts/google_drive_upload.gs terlebih dahulu.',
      );
    }

    if (bytes.lengthInBytes > 10 * 1024 * 1024) {
      throw DriveUploadException('Ukuran file maksimal 10 MB.');
    }

    final payload = jsonEncode({
      'secret': _resolvedSecret,
      'fileName': fileName,
      'mimeType': mimeType ?? _guessMimeType(fileName),
      'fileBase64': base64Encode(bytes),
    });

    http.Response response;
    try {
      final request = http.Request('POST', Uri.parse(url))
        ..headers['Content-Type'] = 'application/json'
        ..body = payload
        ..followRedirects = false;

      final streamed =
          await _client.send(request).timeout(const Duration(seconds: 45));
      response = await http.Response.fromStream(streamed);

      // Google Apps Script Web Apps respond with 302 redirect to googleusercontent
      if (response.statusCode == 302 ||
          response.statusCode == 301 ||
          response.statusCode == 303) {
        final redirectUrl = response.headers['location'];
        if (redirectUrl != null && redirectUrl.isNotEmpty) {
          response = await _client
              .get(Uri.parse(redirectUrl))
              .timeout(const Duration(seconds: 30));
        }
      }
    } catch (e) {
      throw DriveUploadException('Gagal mengunggah lampiran ke Google Drive: $e');
    }

    final Map<String, dynamic> decoded;
    try {
      decoded = jsonDecode(response.body) as Map<String, dynamic>;
    } catch (_) {
      throw DriveUploadException(
        'Respon Google Drive uploader tidak valid (HTTP ${response.statusCode}).',
      );
    }

    if (decoded['success'] != true) {
      throw DriveUploadException(
        (decoded['message'] as String?) ?? 'Gagal menyimpan file ke Google Drive.',
      );
    }

    final fileUrl = decoded['fileUrl'] as String?;
    final savedName = (decoded['fileName'] as String?) ?? fileName;
    if (fileUrl == null || fileUrl.isEmpty) {
      throw DriveUploadException('Google Drive tidak mengembalikan URL file.');
    }

    return UploadedAttachment(url: fileUrl, name: savedName);
  }

  static String _guessMimeType(String fileName) {
    final lower = fileName.toLowerCase();
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) return 'image/jpeg';
    if (lower.endsWith('.webp')) return 'image/webp';
    if (lower.endsWith('.pdf')) return 'application/pdf';
    return 'application/octet-stream';
  }
}
