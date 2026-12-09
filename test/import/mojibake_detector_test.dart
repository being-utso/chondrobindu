import 'package:flutter_test/flutter_test.dart';
import 'package:chondrobindu/import/parsers/mojibake_detector.dart';

void main() {
  group('MojibakeDetector Unit Tests', () {
    test('accepts clean English and Unicode Bangla text', () {
      expect(MojibakeDetector.isGarbled('EEE 2105: Signals and Systems'), isFalse);
      expect(MojibakeDetector.isGarbled('অধ্যায় ১: পরিচিতি ও ডেটা টাইপ'), isFalse);
    });

    test('detects Bijoy/SutonnyMJ mojibake, replacement chars, and empty strings', () {
      expect(MojibakeDetector.isGarbled(''), isTrue);
      expect(MojibakeDetector.isGarbled('   \n  '), isTrue);
      expect(MojibakeDetector.isGarbled('Avwg evsjvq Mvb MvB †Kvb cixÿv'), isTrue);
      expect(MojibakeDetector.isGarbled('†mwg÷vi †kl cixÿv ‰Zwi'), isTrue);
      expect(MojibakeDetector.isGarbled('Corrupted \uFFFD text'), isTrue);
    });
  });
}
