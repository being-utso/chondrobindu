import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:chondrobindu/import/models/import_models.dart';
import 'package:chondrobindu/import/parsers/routine_parser.dart';
import 'package:chondrobindu/models/routine_slot_model.dart';
import 'package:chondrobindu/widgets/import/routine_review_builder_screen.dart';

import 'fixtures/sample_routines.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;

  group('RoutineParser Unit Tests', () {
    test('parses grouped university routine with room, teacher, and lab flag', () {
      final slots = RoutineParser.parseText(SampleRoutines.universityGroupedRoutine);

      expect(slots.length, 4);
      expect(slots[0].dayOfWeek, 6); // Saturday
      expect(slots[0].courseCode, 'EEE 2105');
      expect(slots[0].room, 'Room ECE-402');
      expect(slots[0].teacher, 'MSR');
      expect(slots[0].startTime, '08:00 AM');
      expect(slots[0].endTime, '08:50 AM');

      expect(slots[2].isLab, isTrue);
      expect(slots[3].dayOfWeek, 7); // Sunday
      expect(slots[3].courseCode, 'CSE 2101');
    });

    test('parses Bangla college routine with Bangla days and digits', () {
      final slots = RoutineParser.parseText(
        SampleRoutines.banglaCollegeRoutine,
        knownSubjectNames: const ['পদার্থবিজ্ঞান', 'রসায়ন', 'উচ্চতর গণিত'],
      );

      expect(slots.length, 3);
      expect(slots[0].dayOfWeek, 7); // রবিবার -> Sunday
      expect(slots[0].courseCode, 'পদার্থবিজ্ঞান');
      expect(slots[0].startTime, '09:00 AM');
      expect(slots[0].endTime, '10:00 AM');

      expect(slots[1].isLab, isTrue);
      expect(slots[2].dayOfWeek, 1); // সোমবার -> Monday
      expect(slots[2].courseCode, 'উচ্চতর গণিত');
    });

    test('clusters positioned PDF items by Y (rows) and X (time columns)', () {
      const items = [
        PositionedTextItem(text: 'Day', x: 10, y: 10),
        PositionedTextItem(text: '09:00-10:00', x: 120, y: 10),
        PositionedTextItem(text: '10:00-11:00', x: 240, y: 10),
        PositionedTextItem(text: 'Sun', x: 10, y: 40),
        PositionedTextItem(text: 'EEE 101', x: 122, y: 41),
        PositionedTextItem(text: 'MATH 157', x: 242, y: 39),
      ];

      final slots = RoutineParser.parsePositionedItems(items);
      expect(slots.length, 2);
      expect(slots[0].dayOfWeek, 7);
      expect(slots[0].courseCode, 'EEE 101');
      expect(slots[0].startTime, '09:00 AM');
      expect(slots[1].courseCode, 'MATH 157');
      expect(slots[1].startTime, '10:00 AM');
    });
  });

  group('RoutineReviewBuilderScreen Widget Tests', () {
    testWidgets('Manual Grid Builder assigns subject to tapped cell and saves slots[]', (tester) async {
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      List<RoutineSlot>? savedSlots;

      await tester.pumpWidget(
        MaterialApp(
          home: RoutineReviewBuilderScreen(
            startInGridMode: true,
            isUniversityTrack: false,
            availableSubjectNames: const ['Physics 1st Paper', 'Chemistry'],
            existingSlots: const [],
            onSave: (slots, replace) async {
              savedSlots = slots;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Tap the first '+' grid cell
      await tester.tap(find.byIcon(Icons.add_rounded).first);
      await tester.pumpAndSettle();

      // Quick pick 'Physics 1st Paper'
      await tester.tap(find.text('Physics 1st Paper'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();

      expect(find.text('1 class slots active'), findsOneWidget);

      await tester.tap(find.text('Save Routine'));
      await tester.pumpAndSettle();

      expect(savedSlots, isNotNull);
      expect(savedSlots!.length, 1);
      expect(savedSlots!.first.courseCode, 'Physics 1st Paper');
    });
  });
}
