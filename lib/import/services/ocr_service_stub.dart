import 'dart:typed_data';

Future<String> recognizeTextFromImageBytes(Uint8List imageBytes) async {
  throw UnsupportedError('On-device OCR is supported on Android/iOS (ML Kit) and Web (tesseract.js).');
}
