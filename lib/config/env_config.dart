import 'package:flutter_dotenv/flutter_dotenv.dart';

class EnvConfig {
  EnvConfig._();

  static String get cloudflareAccountId => _require('CLOUDFLARE_ACCOUNT_ID');
  static String get cloudflareD1DatabaseId =>
      _require('CLOUDFLARE_D1_DATABASE_ID');
  static String get cloudflareApiToken => _require('CLOUDFLARE_API_TOKEN');
  static String get cloudflareD1ApiBaseUrl =>
      dotenv.env['CLOUDFLARE_D1_API_BASE_URL']?.trim().isNotEmpty == true
          ? dotenv.env['CLOUDFLARE_D1_API_BASE_URL']!.trim()
          : 'https://api.cloudflare.com/client/v4';

  static String? get googleDriveUploadUrl {
    final val = dotenv.env['GOOGLE_DRIVE_UPLOAD_URL']?.trim();
    return (val == null || val.isEmpty) ? null : val;
  }

  static String get googleDriveUploadSecret =>
      dotenv.env['GOOGLE_DRIVE_UPLOAD_SECRET']?.trim() ?? '';

  static bool get isGoogleDriveConfigured => googleDriveUploadUrl != null;

  static String _require(String key) {
    final value = dotenv.env[key]?.trim();
    if (value == null || value.isEmpty) {
      throw StateError('Missing required environment variable: $key');
    }
    return value;
  }
}
