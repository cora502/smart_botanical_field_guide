import 'package:dio/dio.dart';

/// API ခေါ်ယူမှု မအောင်မြင်ချိန်တွင် UI သို့ ပေးပို့သော အမှားအမျိုးအစား။
class ApiException implements Exception {
  ApiException({
    required this.messageMy,
    required this.messageEn,
    this.statusCode,
    this.isOffline = false,
    this.serverDetail,
  });

  final String messageMy;
  final String messageEn;
  final int? statusCode;
  final bool isOffline;
  final String? serverDetail;

  factory ApiException.fromDio(DioException error) {
    final statusCode = error.response?.statusCode;
    final data = error.response?.data;
    String? detail;
    if (data is Map && data['detail'] != null) {
      detail = data['detail'].toString();
    } else if (data is String && data.isNotEmpty) {
      detail = data;
    }

    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return ApiException(
          messageMy: 'ဆာဗာ တုံ့ပြန်ချိန် ကျော်လွန်သွားပါသည်။ ထပ်မံကြိုးစားပါ။',
          messageEn: 'The server took too long to respond. Please try again.',
          statusCode: statusCode,
          isOffline: true,
          serverDetail: detail,
        );
      case DioExceptionType.connectionError:
      case DioExceptionType.unknown:
        return ApiException(
          messageMy: 'အင်တာနက်ချိတ်ဆက်မှု မရှိပါ။ အော့ဖ်လိုင်းဒေတာကို သုံးပါ။',
          messageEn: 'No internet connection. Using offline data.',
          statusCode: statusCode,
          isOffline: true,
          serverDetail: detail,
        );
      default:
        break;
    }

    if (statusCode == 404) {
      return ApiException(
        messageMy: 'တောင်းဆိုထားသော ဒေတာကို မတွေ့ပါ။',
        messageEn: 'The requested data was not found.',
        statusCode: statusCode,
        serverDetail: detail,
      );
    }
    if (statusCode == 401 || statusCode == 403) {
      return ApiException(
        messageMy: 'ဤလုပ်ဆောင်ချက်အတွက် ခွင့်ပြုချက် မရှိပါ။',
        messageEn: 'You are not authorised for this action.',
        statusCode: statusCode,
        serverDetail: detail,
      );
    }
    if (statusCode != null && statusCode >= 500) {
      return ApiException(
        messageMy: 'ဆာဗာ အမှားဖြစ်နေပါသည်။ နောက်မှ ထပ်မံကြိုးစားပါ။',
        messageEn: 'A server error occurred. Please try again later.',
        statusCode: statusCode,
        serverDetail: detail,
      );
    }

    return ApiException(
      messageMy: 'ဒေတာ ရယူမှု မအောင်မြင်ပါ။',
      messageEn: 'Unable to fetch data.',
      statusCode: statusCode,
      serverDetail: detail,
    );
  }

  bool get isNotFound => statusCode == 404;

  @override
  String toString() => messageEn;
}
