import 'dart:js_interop';
import 'dart:typed_data';

@JS('kandawgyiDecodeQrFromBytes')
external JSPromise<JSString?> _decodeQrJs(JSUint8Array bytes, JSString? mime);

/// Decodes a QR code from picked image bytes using the browser's BarcodeDetector API.
Future<String?> decodeQrFromImageBytes(
  Uint8List bytes, {
  String? mimeType,
}) async {
  try {
    final result = await _decodeQrJs(bytes.toJS, mimeType?.toJS).toDart;
    final value = result?.toDart.trim();
    return (value == null || value.isEmpty) ? null : value;
  } catch (_) {
    return null;
  }
}
