import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:chondrobindu/import/models/import_models.dart';
import 'package:chondrobindu/import/parsers/syllabus_parser.dart';
import 'package:chondrobindu/models/syllabus_node.dart';
import 'package:chondrobindu/widgets/import/syllabus_review_screen.dart';

import 'fixtures/sample_syllabi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;
  group('SyllabusParser Unit Tests', () {
    test('parses noisy university syllabus, flags noise as unchecked, and isolates topic zone', () {
      final courses = SyllabusParser.parse(SampleSyllabi.noisyUniversityCourse);

      expect(courses.length, 1);
      final course = courses.first;
      expect(course.courseCode, 'EEE 2105');
      expect(course.courseTitle, 'Signals and Systems');
      expect(course.credits, 3.0);
      expect(course.isFlatParagraph, isFalse);

      // Selected chapters
      final chapters = course.items
          .where((i) => i.isSelected && i.kind == ReviewLineKind.chapter)
          .toList();
      expect(chapters.length, 2);
      expect(chapters[0].cleanText, 'Continuous-Time Signals & Systems');
      expect(chapters[1].cleanText, 'Fourier Analysis');

      // Selected topics
      final topics = course.items
          .where((i) => i.isSelected && i.kind == ReviewLineKind.topic)
          .toList();
      expect(topics.any((t) => t.cleanText.contains('Classification of signals')), isTrue);
      expect(topics.any((t) => t.cleanText.contains('energy and power signals')), isTrue);
      expect(topics.any((t) => t.cleanText.contains('Fourier series representation')), isTrue);

      // Noise & references are preserved (never silently dropped) but unchecked & ignored
      final ignored = course.items.where((i) => !i.isSelected).toList();
      expect(ignored.any((i) => i.rawText.contains('tariqul@eee.buet.ac.bd')), isTrue);
      expect(ignored.any((i) => i.rawText.contains('Oppenheim')), isTrue);
      expect(ignored.any((i) => i.rawText.contains('Marks Distribution')), isTrue);

      // Ensure no selected topic contains instructor email or reference book
      expect(topics.any((t) => t.cleanText.contains('Oppenheim')), isFalse);
      expect(topics.any((t) => t.cleanText.contains('tariqul@')), isFalse);
    });

    test('normalizes Bangla digits and parses Bangla section headings', () {
      final courses = SyllabusParser.parse(SampleSyllabi.banglaDigitsSyllabus);

      expect(courses.length, 1);
      final course = courses.first;
      expect(course.courseCode, 'CSE 101');
      expect(course.credits, 3.0);

      final chapters = course.items
          .where((i) => i.isSelected && i.kind == ReviewLineKind.chapter)
          .toList();
      expect(chapters.length, 2);
      expect(chapters[0].cleanText, 'পরিচিতি ও ডেটা টাইপ');
      expect(chapters[1].cleanText, 'অ্যারে ও পয়েন্টার');

      final topics = course.items
          .where((i) => i.isSelected && i.kind == ReviewLineKind.topic)
          .toList();
      expect(topics.any((t) => t.cleanText.contains('ভেরিয়েবল এবং ডেটা টাইপ')), isTrue);
      expect(topics.any((t) => t.cleanText.contains('লুপ এবং ফাংশন')), isTrue);
      expect(topics.any((t) => t.cleanText.contains('হাবার্ট শিল্ডট')), isFalse);
    });

    test('handles flat paragraph syllabus by creating one default chapter and flagging isFlatParagraph', () {
      final courses = SyllabusParser.parse(SampleSyllabi.flatParagraphSyllabus);

      expect(courses.length, 1);
      final course = courses.first;
      expect(course.courseCode, 'MATH 157');
      expect(course.isFlatParagraph, isTrue);

      final chapters = course.items
          .where((i) => i.isSelected && i.kind == ReviewLineKind.chapter)
          .toList();
      expect(chapters.length, 1);

      final topics = course.items
          .where((i) => i.isSelected && i.kind == ReviewLineKind.topic)
          .toList();
      expect(topics.length, 8);
      expect(topics.any((t) => t.cleanText == "Leibnitz's theorem"), isTrue);
      expect(topics.any((t) => t.cleanText == "Taylor's theorem"), isTrue);
      expect(topics.any((t) => t.cleanText.contains('Midterm 30%')), isFalse);
    });

    test('comma splitting is opt-in (off by default, splits when enabled)', () {
      final defaultCourses = SyllabusParser.parse(
        SampleSyllabi.commaCompoundTopics,
        options: const SyllabusParseOptions(splitByComma: false),
      );
      final defaultTopics = defaultCourses.first.items
          .where((i) => i.isSelected && i.kind == ReviewLineKind.topic)
          .toList();
      expect(defaultTopics.length, 2);

      final splitCourses = SyllabusParser.parse(
        SampleSyllabi.commaCompoundTopics,
        options: const SyllabusParseOptions(splitByComma: true),
      );
      final splitTopics = splitCourses.first.items
          .where((i) => i.isSelected && i.kind == ReviewLineKind.topic)
          .toList();
      expect(splitTopics.length, 6);
      expect(splitTopics.any((t) => t.cleanText == 'Simple harmonic motion'), isTrue);
      expect(splitTopics.any((t) => t.cleanText == "Newton's rings"), isTrue);
    });

    test('generates stable deterministic node IDs', () {
      expect(SyllabusParser.stableChapterId('EEE 2105', 0), 'eee2105.ch1');
      expect(SyllabusParser.stableTopicId('EEE 2105', 0, 2), 'eee2105.ch1.t3');
      expect(SyllabusParser.stableTopicId('CSE-101', 1, 0), 'cse101.ch2.t1');
    });
  });

  group('SyllabusReviewScreen Widget Tests', () {
    testWidgets('renders split view on desktop, supports comma toggle, and emits stable node IDs on save', (tester) async {
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      List<SyllabusNode>? savedNodes;

      await tester.pumpWidget(
        MaterialApp(
          home: SyllabusReviewScreen(
            rawText: SampleSyllabi.commaCompoundTopics,
            courseCode: 'PHY 105',
            courseTitle: 'Waves and Optics',
            existingNodes: const [],
            onSave: (nodes, replace) async {
              savedNodes = nodes;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Desktop split view shows RAW INPUT SOURCE and summary
      expect(find.text('RAW INPUT SOURCE'), findsOneWidget);
      expect(find.textContaining('2 topics in 1 chapter'), findsOneWidget);

      // Toggle opt-in Split by comma -> 6 topics
      await tester.tap(find.text('Split by comma'));
      await tester.pumpAndSettle();
      expect(find.textContaining('6 topics in 1 chapter'), findsOneWidget);

      // Save -> verify deterministic stable IDs
      await tester.tap(find.text('Save Syllabus'));
      await tester.pumpAndSettle();

      expect(savedNodes, isNotNull);
      expect(savedNodes!.length, 1);
      expect(savedNodes!.first.id, 'phy105.ch1');
      expect(savedNodes!.first.children.length, 6);
      expect(savedNodes!.first.children.first.id, 'phy105.ch1.t1');
    });
  });
}
