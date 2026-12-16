import 'package:flutter_bloc/flutter_bloc.dart';

import '../../repositories/plant_repository.dart';
import '../../services/api_exception.dart';
import 'sync_state.dart';

/// Backend `/sync` ကို ခေါ်ယူပြီး Offline Cache ကို Update လုပ်သော Cubit (FR-06)။
class SyncCubit extends Cubit<SyncState> {
  SyncCubit(this._repository)
    : super(SyncState(lastSync: _repository.cache.getLastSync()));

  final PlantRepository _repository;

  /// Delta Sync ကို စတင်သည်။ လုပ်ဆောင်နေစဉ် ထပ်ခေါ်လျှင် မလုပ်ပါ။
  /// အော့ဖ်လိုင်းဖြစ်နေပါက Error မတက်ဘဲ Local/Seed ဒေတာဖြင့် ဆက်လက်အလုပ်လုပ်သည်။
  Future<void> sync() async {
    if (state.isSyncing) return;

    if (!await _repository.isOnline()) {
      await _repository.ensureOfflineSeed();
      emit(
        SyncState(
          status: SyncStatus.idle,
          lastSync: _repository.cache.getLastSync(),
          isOffline: true,
        ),
      );
      return;
    }

    emit(
      state.copyWith(
        status: SyncStatus.syncing,
        isOffline: false,
        clearError: true,
      ),
    );

    try {
      final result = await _repository.sync();
      emit(
        SyncState(
          status: SyncStatus.success,
          result: result,
          lastSync: result.serverTime,
          isOffline: false,
        ),
      );
    } on ApiException catch (error) {
      await _repository.ensureOfflineSeed();
      if (error.isOffline || !await _repository.isOnline()) {
        emit(
          SyncState(
            status: SyncStatus.idle,
            lastSync: _repository.cache.getLastSync(),
            isOffline: true,
          ),
        );
        return;
      }
      emit(
        SyncState(
          status: SyncStatus.failure,
          lastSync: _repository.cache.getLastSync(),
          errorMy: error.messageMy,
          errorEn: error.messageEn,
        ),
      );
    } catch (_) {
      await _repository.ensureOfflineSeed();
      if (!await _repository.isOnline()) {
        emit(
          SyncState(
            status: SyncStatus.idle,
            lastSync: _repository.cache.getLastSync(),
            isOffline: true,
          ),
        );
        return;
      }
      emit(
        SyncState(
          status: SyncStatus.failure,
          lastSync: _repository.cache.getLastSync(),
          errorMy: 'Sync မအောင်မြင်ပါ။ ထပ်မံကြိုးစားပါ။',
          errorEn: 'Sync failed. Please try again.',
        ),
      );
    }
  }

  /// အမှား သတိပေးချက်ကို ရှင်းလင်းသည်။
  void resetStatus() {
    emit(state.copyWith(status: SyncStatus.idle, clearError: true));
  }
}
