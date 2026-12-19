import 'package:flutter/foundation.dart';

/// Backend REST API လိပ်စာများနှင့် Timeout သတ်မှတ်ချက်များ။
///
/// မူလတန်ဖိုးသည် Render Production Server ဖြစ်ပြီး Local ဖြင့် စမ်းသပ်ရန် —
/// `flutter run --dart-define=API_BASE_URL=http://127.0.0.1:8000`
class ApiConstants {
  ApiConstants._();

  static const String _envBaseUrl = String.fromEnvironment('API_BASE_URL');

  /// `--dart-define=API_BASE_URL=...` ဖြင့် ပြောင်းနိုင်သည်။
  static String get baseUrl {
    if (_envBaseUrl.isNotEmpty) return _envBaseUrl;
    if (kDebugMode && kIsWeb) return 'http://127.0.0.1:8000';
    return 'https://smart-botanical-field-guide.onrender.com';
  }

  static const String apiPrefix = '/api/v1';
  static const String plants = '$apiPrefix/plants';
  static const String zones = '$apiPrefix/zones';
  static const String sync = '$apiPrefix/sync';
  static const String identify = '$apiPrefix/identify';
  static const String chat = '$apiPrefix/chat';
  static const String health = '$apiPrefix/health';

  static const Duration connectTimeout = Duration(seconds: 45);
  static const Duration receiveTimeout = Duration(seconds: 60);

  /// Backend မှ ပြန်ပေးသော Relative URL (ဥပမာ `/static/models/a.glb`) သို့မဟုတ်
  /// Localhost URL များကို Render Backend URL အဖြစ် ပြောင်းသည်။
  static String resolveUrl(String url) {
    final trimmed = url.trim();
    if (trimmed.isEmpty) return trimmed;
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      final uri = Uri.tryParse(trimmed);
      if (uri != null &&
          (uri.host == '127.0.0.1' || uri.host == 'localhost') &&
          !baseUrl.contains('127.0.0.1') &&
          !baseUrl.contains('localhost')) {
        final query = uri.hasQuery ? '?${uri.query}' : '';
        return '$baseUrl${uri.path}$query';
      }
      return trimmed;
    }
    if (trimmed.startsWith('/')) return '$baseUrl$trimmed';
    return '$baseUrl/$trimmed';
  }

  static String plantById(String plantId) =>
      '$plants/${Uri.encodeComponent(plantId)}';

  static String plantByQr(String qrCode) =>
      '$plants/qr/${Uri.encodeComponent(qrCode)}';
}
