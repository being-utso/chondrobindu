import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:chondrobindu/models/routine_models.dart';
import 'package:chondrobindu/services/exam_service.dart';
import 'package:chondrobindu/screens/main_nav.dart';
import 'package:chondrobindu/screens/journal_screen.dart';
import 'package:chondrobindu/groups/widgets/groups_home_screen.dart';
import 'package:chondrobindu/providers/user_profile_provider.dart';
import 'package:chondrobindu/providers/nav_provider.dart';
import 'package:chondrobindu/providers/journal_provider.dart';
import 'package:chondrobindu/providers/notes_provider.dart';
import 'package:chondrobindu/providers/firestore_providers.dart';

class FakeUserProfileNotifier extends UserProfileNotifier {
  FakeUserProfileNotifier(UserProfile initial) : super(firestore: null, auth: null, storage: null) {
    state = initial;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;

  group('Mobile Bottom Navigation Bar 5-Tab Tests', () {
    testWidgets('renders all 5 navigation destinations including Groups on compact mobile viewport (360dp)', (tester) async {
      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      const testProfile = UserProfile(
        uid: 'test-user',
        email: 'test@chondrobindu.edu',
        displayName: 'Shahriyer',
        isOnboarded: true,
        isUniversityStudent: false,
        primaryTarget: 'Engineering (BUET, CKRUET)',
        hscBatch: '2025',
        hscGroup: 'Science',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            userProfileProvider.overrideWith((ref) => FakeUserProfileNotifier(testProfile)),
            navigationIndexProvider.overrideWith((ref) => 0),
            journalStreamProvider.overrideWith((ref) => Stream.value([])),
            notesStreamProvider.overrideWith((ref) => Stream.value([])),
            universityCoursesStreamProvider.overrideWith((ref) => Stream.value([])),
            holidaySettingsStreamProvider.overrideWith((ref) => Stream.value(HolidaySettings.defaultSettings)),
            upcomingAssessmentsStreamProvider.overrideWith((ref) => Stream.value([])),
            coursesStreamProvider.overrideWith((ref) => Stream.value([])),
            examsStreamProvider.overrideWith((ref) => Stream.value([])),
          ],
          child: const MaterialApp(
            home: MainNavigationScreen(),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Verify all 5 tabs exist in the NavigationBar
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.text('Home'), findsWidgets);
      expect(find.text('Syllabus'), findsWidgets);
      expect(find.text('Timer'), findsWidgets);
      expect(find.text('Groups'), findsWidgets);
      expect(find.text('Planner'), findsWidgets);

      // Tap the Groups tab destination (index 3)
      await tester.tap(find.text('Groups'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.byIcon(Icons.groups_rounded),
        ),
        findsOneWidget,
      );
      expect(find.byType(GroupsHomeScreen), findsOneWidget);
    });

    testWidgets('top app bar journal icon opens JournalScreen', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      const testProfile = UserProfile(
        uid: 'test-user',
        email: 'test@chondrobindu.edu',
        displayName: 'Shahriyer',
        isOnboarded: true,
        isUniversityStudent: false,
        primaryTarget: 'Engineering (BUET, CKRUET)',
        hscBatch: '2025',
        hscGroup: 'Science',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            userProfileProvider.overrideWith((ref) => FakeUserProfileNotifier(testProfile)),
            navigationIndexProvider.overrideWith((ref) => 0),
            journalStreamProvider.overrideWith((ref) => Stream.value([])),
            notesStreamProvider.overrideWith((ref) => Stream.value([])),
            universityCoursesStreamProvider.overrideWith((ref) => Stream.value([])),
            holidaySettingsStreamProvider.overrideWith((ref) => Stream.value(HolidaySettings.defaultSettings)),
            upcomingAssessmentsStreamProvider.overrideWith((ref) => Stream.value([])),
            coursesStreamProvider.overrideWith((ref) => Stream.value([])),
            examsStreamProvider.overrideWith((ref) => Stream.value([])),
          ],
          child: const MaterialApp(
            home: MainNavigationScreen(),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Tap top app bar Journal shortcut icon
      final journalTopBarBtn = find.byTooltip('Academic Journal');
      expect(journalTopBarBtn, findsOneWidget);
      await tester.tap(journalTopBarBtn);
      await tester.pumpAndSettle();

      expect(find.byType(JournalScreen), findsOneWidget);
    });
  });
}
