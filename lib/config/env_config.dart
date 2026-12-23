import 'package:flutter_dotenv/flutter_dotenv.dart';

class EnvConfig {
  EnvConfig._();

  static String get apiBaseUrl {
    final val = _require('API_BASE_URL');
    return val.endsWith('/') ? val.substring(0, val.length - 1) : val;
  }

  static String get apiSecretKey => dotenv.env['API_SECRET_KEY']?.trim() ?? '';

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
