import 'package:flutter_bloc/flutter_bloc.dart';

import '../../repositories/plant_repository.dart';
import '../../services/api_exception.dart';
import 'qr_scanner_state.dart';

/// QR Code ဖတ်ရှုမှုနှင့် စစ်ဆေးမှုကို စီမံသော Cubit (FR-01)။
class QrScannerCubit extends Cubit<QrScannerState> {
  QrScannerCubit(this._repository) : super(const QrScannerState());

  final PlantRepository _repository;

  /// QR Code တန်ဖိုးကို လက်ခံပြီး အပင်ရှိ/မရှိ စစ်ဆေးသည်။
  ///
  /// မမှန်ကန်သော QR ဖြစ်ပါက App မကျဘဲ `invalid` State သို့ ရောက်သည်။
  Future<void> handleCode(String rawCode) async {
    if (state.isBusy || state.isFound) return;

    final normalized = _normalize(rawCode);
    if (normalized.isEmpty ||
        !RegExp(r'^[A-Za-z0-9_-]{3,80}$').hasMatch(normalized)) {
      emit(
        QrScannerState(
          status: QrScannerStatus.invalid,
          rawCode: rawCode,
          messageMy: 'မမှန်ကန်သော အပင် QR Code',
          messageEn: 'Invalid Plant QR Code',
        ),
      );
      return;
    }

    emit(
      state.copyWith(
        status: QrScannerStatus.validating,
        rawCode: normalized,
        clearPlant: true,
        clearMessage: true,
      ),
    );

    try {
      final plant = await _repository.getPlantByQr(normalized);
      emit(
        QrScannerState(
          status: QrScannerStatus.found,
          rawCode: normalized,
          plant: plant,
        ),
      );
    } on ApiException catch (error) {
      if (error.isNotFound) {
        emit(
          QrScannerState(
            status: QrScannerStatus.invalid,
            rawCode: normalized,
            messageMy: 'မမှန်ကန်သော အပင် QR Code',
            messageEn: 'Invalid Plant QR Code',
          ),
        );
      } else {
        emit(
          QrScannerState(
            status: QrScannerStatus.error,
            rawCode: normalized,
            messageMy: error.messageMy,
            messageEn: error.messageEn,
          ),
        );
      }
    } catch (_) {
      emit(
        QrScannerState(
          status: QrScannerStatus.error,
          rawCode: normalized,
          messageMy: 'QR Code စစ်ဆေးမှု မအောင်မြင်ပါ။',
          messageEn: 'Unable to validate the QR code.',
        ),
      );
    }
  }

  /// နောက်တစ်ကြိမ် ဖတ်နိုင်ရန် ပြန်လည်သတ်မှတ်သည်။
  void reset() {
    emit(const QrScannerState());
  }

  String _normalize(String raw) {
    final trimmed = raw.trim();
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      final uri = Uri.tryParse(trimmed);
      if (uri != null && uri.pathSegments.isNotEmpty) {
        return uri.pathSegments.last.trim();
      }
    }
    return trimmed;
  }
}
