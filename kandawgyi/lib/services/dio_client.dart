import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../constants/api_constants.dart';

/// Backend နှင့် ဆက်သွယ်ရန် Configure လုပ်ထားသော Dio HTTP Client။
///
/// Timeout၊ JSON Header နှင့် Debug Logging တို့ကို ဤနေရာတွင်
/// တစ်နေရာတည်း သတ်မှတ်ထားသည်။
class DioClient {
  DioClient({String? baseUrl}) {
    _dio = Dio(
      BaseOptions(
        baseUrl: baseUrl ?? ApiConstants.baseUrl,
        connectTimeout: ApiConstants.connectTimeout,
        receiveTimeout: ApiConstants.receiveTimeout,
        responseType: ResponseType.json,
        headers: const {
          'Accept': 'application/json',
          'Content-Type': 'application/json',
        },
      ),
    );

    if (kDebugMode) {
      _dio.interceptors.add(
        LogInterceptor(
          requestBody: true,
          responseBody: false,
          logPrint: (message) => debugPrint('[Dio] $message'),
        ),
      );
    }
  }

  late final Dio _dio;

  Dio get dio => _dio;
}
