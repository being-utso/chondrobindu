/// Pure-Dart detector for garbled, legacy-encoded (Bijoy/SutonnyMJ), or
/// unreadable PDF text extraction output.
class MojibakeDetector {
  const MojibakeDetector._();

  static const String unreadablePdfMessage =
      "This PDF can't be read, try pasting or a photo.";

  /// Returns `true` if [text] appears empty, binary-corrupted, or legacy-encoded
  /// (e.g. Bijoy/SutonnyMJ ANSI-mapped Bangla producing Latin-1/Windows-1252 mojibake).
  static bool isGarbled(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return true;

    // 1. Replacement character or Private Use Area glyphs
    if (trimmed.contains('\uFFFD')) return true;
    final puaCount = RegExp(r'[\uE000-\uF8FF]').allMatches(trimmed).length;
    if (puaCount > 2) return true;

    // 2. Windows-1252 / Latin-1 Extended symbols characteristic of Bijoy/SutonnyMJ
    //    e.g., † (U+2020), ‡ (U+2021), ‰ (U+2030), Š (U+0160), ˆ (U+02C6),
    //    ÿ (U+00FF), ¡-¿, À-ÿ mixed with ASCII consonants.
    final bijoyArtifactRegex = RegExp(
      r'[†‡ˆ‰Š‹ŒŽŸ¡¢£¤¥¦§¨©ª«¬®¯°±²³´µ¶·¸¹º»¼½¾¿À-ÖØ-öø-ÿ]',
    );
    final artifactMatches = bijoyArtifactRegex.allMatches(trimmed).length;

    // If > 3% of non-whitespace characters are Bijoy/Latin-1 artifacts, it's garbled
    final nonWsLen = trimmed.replaceAll(RegExp(r'\s+'), '').length;
    if (nonWsLen == 0) return true;

    final artifactRatio = artifactMatches / nonWsLen;
    if (artifactMatches >= 3 && artifactRatio > 0.025) {
      return true;
    }

    // 3. Common Bijoy digraph/trigraph patterns when SutonnyMJ maps Bangla to ASCII
    //    e.g., "evsjv", "†Kvb", "Avwg", "cixÿv", "wek¦"
    final bijoySignatureRegex = RegExp(
      r'(?:evsjv|Avwg|cixÿ|†Kvb|†kÖ|wek¦|Aa¨vq|cvV¨)',
    );
    if (bijoySignatureRegex.hasMatch(trimmed)) {
      return true;
    }

    return false;
  }
}
