import 'dart:js_interop';

import 'package:flutter/foundation.dart';

@JS('kandawgyiDecodeQrFromBytes')
external JSPromise<JSString?> _decodeQrJs(JSUint8Array bytes, JSString? mime);

/// Decodes a QR code from picked image bytes using the bundled local jsQR decoder.
Future<String?> decodeQrFromImageBytes(
  Uint8List bytes, {
  String? mimeType,
}) async {
  try {
    final result = await _decodeQrJs(bytes.toJS, mimeType?.toJS).toDart;
    final value = result?.toDart.trim();
    if (value == null || value.isEmpty) {
      debugPrint('Web QR image decode completed: no QR code found.');
      return null;
    }
    debugPrint('Web QR image decoded: $value');
    return value;
  } catch (error, stackTrace) {
    debugPrint('Web QR image decode error: $error\n$stackTrace');
    rethrow;
  }
}
