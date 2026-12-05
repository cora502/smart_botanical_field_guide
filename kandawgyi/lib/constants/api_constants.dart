import 'package:flutter/foundation.dart';

/// Backend REST API လိပ်စာများနှင့် Timeout သတ်မှတ်ချက်များ။
///
/// Android Emulator အတွက် မူလတန်ဖိုးသည် `10.0.2.2` ဖြစ်ပြီး Web အတွက်
/// `localhost` ဖြစ်သည်။ တကယ့်ဖုန်းဖြင့် စမ်းသပ်ရန် —
/// `flutter run --dart-define=API_BASE_URL=http://192.168.1.10:8000`
class ApiConstants {
  ApiConstants._();

  static const String _envBaseUrl = String.fromEnvironment('API_BASE_URL');

  /// `--dart-define` ဖြင့် ပြောင်းနိုင်သည်။
  static String get baseUrl {
    if (_envBaseUrl.isNotEmpty) return _envBaseUrl;
    return kIsWeb ? 'http://localhost:8000' : 'http://10.0.2.2:8000';
  }

  static const String apiPrefix = '/api/v1';
  static const String plants = '$apiPrefix/plants';
  static const String zones = '$apiPrefix/zones';
  static const String sync = '$apiPrefix/sync';
  static const String health = '$apiPrefix/health';

  static const Duration connectTimeout = Duration(seconds: 12);
  static const Duration receiveTimeout = Duration(seconds: 20);

  /// Backend မှ ပြန်ပေးသော Relative URL (ဥပမာ `/static/models/a.glb`) ကို
  /// အပြည့်အစုံ URL အဖြစ် ပြောင်းသည်။
  static String resolveUrl(String url) {
    final trimmed = url.trim();
    if (trimmed.isEmpty) return trimmed;
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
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
