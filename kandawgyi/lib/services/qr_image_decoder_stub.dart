import 'dart:typed_data';

/// On mobile platforms, QR image decoding is handled by `MobileScannerController.analyzeImage`.
Future<String?> decodeQrFromImageBytes(
  Uint8List bytes, {
  String? mimeType,
}) async {
  return null;
}
