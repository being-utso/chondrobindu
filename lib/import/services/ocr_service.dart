import 'dart:typed_data';

import 'ocr_service_stub.dart'
    if (dart.library.io) 'ocr_service_mobile.dart'
    if (dart.library.js_interop) 'ocr_service_web.dart' as platform_ocr;

/// Cross-platform free on-device OCR service:
/// - Android / iOS: Google ML Kit Latin text recognition (BSD-3-Clause, offline)
/// - Web: tesseract.js v5 WASM engine (Apache-2.0, client-side)
/// Note: English / Latin script only; Bangla OCR is not promised.
class OcrService {
  const OcrService._();

  static Future<String> recognizeText(Uint8List imageBytes) {
    return platform_ocr.recognizeTextFromImageBytes(imageBytes);
  }
}
