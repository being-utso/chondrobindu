/// Realistic syllabus text fixtures for testing the on-device SyllabusParser.
/// Paste real syllabi from your department into this file to expand test coverage.
class SampleSyllabi {
  const SampleSyllabi._();

  /// Noisy university course syllabus with teacher info, emails, phone,
  /// marks distribution, references, and numbered units.
  static const String noisyUniversityCourse = '''
EEE 2105: Signals and Systems (3.00 Credits)
Instructor: Dr. Tariqul Islam, Professor, Dept. of EEE
Email: tariqul@eee.buet.ac.bd | Phone: +8801711223344
Office Hours: Sunday 10:00 AM - 12:00 PM, Room ECE-402
Marks Distribution: Attendance 10%, Class Tests 20%, Final 70%

Course Contents:
Unit 1: Continuous-Time Signals & Systems
1.1 Classification of signals; energy and power signals.
1.2 Elementary signals, unit impulse and step functions.
1.3 Linear time-invariant (LTI) systems and convolution integral.

Unit 2: Fourier Analysis
2.1 Fourier series representation of periodic signals.
2.2 Continuous-time Fourier transform and its properties.

References:
1. A. V. Oppenheim, Signals and Systems, Prentice Hall.
2. B. P. Lathi, Linear Systems and Signals.
''';

  /// Syllabus with Bangla digits (১, ২, ৩) and Bangla section headings.
  static const String banglaDigitsSyllabus = '''
CSE 101 - Structured Programming (3 Credits)
বিষয়বস্তু:
অধ্যায় ১: পরিচিতি ও ডেটা টাইপ
১.১ ভেরিয়েবল এবং ডেটা টাইপ
১.২ কন্ডিশনাল স্টেটমেন্ট; লুপ এবং ফাংশন
অধ্যায় ২: অ্যারে ও পয়েন্টার
২.১ এক-মাত্রিক অ্যারে এবং স্ট্রিং।
তথ্যসূত্র:
হাবার্ট শিল্ডট, সি প্রোগ্রামিং
''';

  /// Flat paragraph syllabus with no explicit chapters/units.
  static const String flatParagraphSyllabus = '''
MATH 157: Differential Calculus
Detailed Syllabus:
Limits and continuity of functions; Differentiation of algebraic and transcendental functions; Leibnitz's theorem; Rolle's theorem; Mean value theorem; Taylor's theorem; Maclaurin's theorem; Maxima and minima of functions of one variable.
Grading Policy:
Midterm 30%, Final 70%.
''';

  /// Comma-separated compound topics (tests opt-in comma splitting toggle).
  static const String commaCompoundTopics = '''
PHY 105: Waves and Optics
Course Contents:
Simple harmonic motion, damped oscillations, forced vibrations and resonance
Interference of light, Young's double slit experiment, Newton's rings
''';
}
