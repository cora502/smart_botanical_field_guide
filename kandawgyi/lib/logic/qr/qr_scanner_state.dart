import 'package:flutter/foundation.dart';

import '../../models/plant_model.dart';

/// QR Scanner ၏ အခြေအနေ။
enum QrScannerStatus { idle, validating, found, invalid, error }

/// `QrScannerCubit` ၏ State။
@immutable
class QrScannerState {
  const QrScannerState({
    this.status = QrScannerStatus.idle,
    this.rawCode = '',
    this.plant,
    this.messageMy,
    this.messageEn,
  });

  final QrScannerStatus status;
  final String rawCode;
  final PlantModel? plant;
  final String? messageMy;
  final String? messageEn;

  bool get isBusy => status == QrScannerStatus.validating;
  bool get isFound => status == QrScannerStatus.found && plant != null;
  bool get hasError =>
      status == QrScannerStatus.invalid || status == QrScannerStatus.error;

  QrScannerState copyWith({
    QrScannerStatus? status,
    String? rawCode,
    PlantModel? plant,
    String? messageMy,
    String? messageEn,
    bool clearPlant = false,
    bool clearMessage = false,
  }) {
    return QrScannerState(
      status: status ?? this.status,
      rawCode: rawCode ?? this.rawCode,
      plant: clearPlant ? null : (plant ?? this.plant),
      messageMy: clearMessage ? null : (messageMy ?? this.messageMy),
      messageEn: clearMessage ? null : (messageEn ?? this.messageEn),
    );
  }
}
