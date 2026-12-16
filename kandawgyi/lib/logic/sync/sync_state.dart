import 'package:flutter/foundation.dart';

import '../../models/sync_result_model.dart';

/// Delta Sync ၏ အခြေအနေ။
enum SyncStatus { idle, syncing, success, failure }

/// `SyncCubit` ၏ State။
@immutable
class SyncState {
  const SyncState({
    this.status = SyncStatus.idle,
    this.result,
    this.lastSync,
    this.errorMy,
    this.errorEn,
    this.isOffline = false,
  });

  final SyncStatus status;
  final SyncResultModel? result;
  final DateTime? lastSync;
  final String? errorMy;
  final String? errorEn;
  final bool isOffline;

  bool get isSyncing => status == SyncStatus.syncing;
  bool get isSuccess => status == SyncStatus.success;
  bool get isFailure => status == SyncStatus.failure;
  int get changeCount => result?.totalChanges ?? 0;

  SyncState copyWith({
    SyncStatus? status,
    SyncResultModel? result,
    DateTime? lastSync,
    String? errorMy,
    String? errorEn,
    bool? isOffline,
    bool clearError = false,
  }) {
    return SyncState(
      status: status ?? this.status,
      result: result ?? this.result,
      lastSync: lastSync ?? this.lastSync,
      errorMy: clearError ? null : (errorMy ?? this.errorMy),
      errorEn: clearError ? null : (errorEn ?? this.errorEn),
      isOffline: isOffline ?? this.isOffline,
    );
  }
}
