import 'package:shared_preferences/shared_preferences.dart';

/// Feature flags for experimental on-device import capabilities.
class ImportFeatureFlags {
  ImportFeatureFlags._();

  static const String _betaOcrKey = 'chondrobindu_beta_ocr_enabled';

  /// Beta flag for free on-device photo OCR (ML Kit on Android, tesseract.js on Web).
  static bool enableBetaOcr = true;

  static Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      enableBetaOcr = prefs.getBool(_betaOcrKey) ?? true;
    } catch (_) {}
  }

  static Future<void> setBetaOcr(bool enabled) async {
    enableBetaOcr = enabled;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_betaOcrKey, enabled);
    } catch (_) {}
  }
}
