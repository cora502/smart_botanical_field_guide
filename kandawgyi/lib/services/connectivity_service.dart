import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';

/// အင်တာနက်ချိတ်ဆက်မှု အခြေအနေကို စောင့်ကြည့်ပေးသော Service။
class ConnectivityService {
  ConnectivityService({Connectivity? connectivity})
    : _connectivity = connectivity ?? Connectivity();

  final Connectivity _connectivity;

  /// လက်ရှိ အင်တာနက်ရရှိနိုင်မှု။
  Future<bool> isOnline() async {
    final results = await _connectivity.checkConnectivity();
    return _hasConnection(results);
  }

  /// ချိတ်ဆက်မှု အခြေအနေ ပြောင်းလဲတိုင်း `true/false` ထုတ်ပေးသည်။
  Stream<bool> get onStatusChange =>
      _connectivity.onConnectivityChanged.map(_hasConnection).distinct();

  bool _hasConnection(List<ConnectivityResult> results) {
    return results.any((result) => result != ConnectivityResult.none);
  }
}
