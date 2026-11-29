import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:chondrobindu/widgets/desktop_nav_bar.dart';
import 'package:chondrobindu/widgets/app_logo.dart';
import 'package:chondrobindu/screens/insights_screen.dart';
import 'package:chondrobindu/providers/user_profile_provider.dart';
import 'package:chondrobindu/providers/firestore_providers.dart';
import 'package:chondrobindu/providers/journal_provider.dart';
import 'package:chondrobindu/models/study_session_model.dart';
import 'package:chondrobindu/models/course_model.dart';

class FakeUserProfileNotifier extends StateNotifier<UserProfile> implements UserProfileNotifier {
  FakeUserProfileNotifier(super.state);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;

  group('DesktopNavBar Navigation Actions Tests', () {
    testWidgets('renders desktop navbar brand, search pill, notification bell and profile chip', (tester) async {
      tester.view.physicalSize = const Size(1200, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      const testProfile = UserProfile(
        uid: 'test-user',
        email: 'test@chondrobindu.edu',
        displayName: 'Ayesha Rahman',
        institutionType: InstitutionType.university,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            userProfileProvider.overrideWith((ref) => FakeUserProfileNotifier(testProfile)),
            upcomingAssessmentsStreamProvider.overrideWith((ref) => Stream.value([])),
          ],
          child: MaterialApp(
            home: Scaffold(
              appBar: PreferredSize(
                preferredSize: const Size.fromHeight(64),
                child: DesktopNavBar(
                  selectedIndex: 0,
                  onDestinationSelected: (_) {},
                ),
              ),
              body: const SizedBox(),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Brand
      expect(find.byType(AppLogo), findsOneWidget);
      expect(find.text('চন্দ্রবিন্দু'), findsOneWidget);
      expect(find.text('CHONDROBINDU'), findsOneWidget);

      // Search pill
      expect(find.text('Search anything...'), findsOneWidget);
      expect(find.text('⌘K'), findsOneWidget);

      // Profile chip
      expect(find.text('Ayesha Rahman'), findsOneWidget);
      expect(find.text('A'), findsOneWidget);

      // Notification bell icon
      expect(find.byIcon(Icons.notifications_none_rounded), findsOneWidget);
    });

    testWidgets('tapping search pill opens global search dialog', (tester) async {
      tester.view.physicalSize = const Size(1200, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            userProfileProvider.overrideWith((ref) => FakeUserProfileNotifier(UserProfile.defaultProfile)),
            upcomingAssessmentsStreamProvider.overrideWith((ref) => Stream.value([])),
            coursesStreamProvider.overrideWith((ref) => Stream.value([])),
            activeSyllabusSubjectsStreamProvider.overrideWith((ref) => Stream.value([])),
            allAssessmentsStreamProvider.overrideWith((ref) => Stream.value([])),
            journalStreamProvider.overrideWith((ref) => Stream.value([])),
          ],
          child: MaterialApp(
            home: Scaffold(
              appBar: PreferredSize(
                preferredSize: const Size.fromHeight(64),
                child: DesktopNavBar(
                  selectedIndex: 0,
                  onDestinationSelected: (_) {},
                ),
              ),
              body: const SizedBox(),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Tap search pill
      await tester.tap(find.text('Search anything...'));
      await tester.pumpAndSettle();

      // Dialog opens with zero-query Quick Navigation shortcuts
      expect(find.byType(TextField), findsOneWidget);
      expect(find.text('Search courses, subjects, topics, assessments, journal...'), findsOneWidget);
      expect(find.text('ESC'), findsOneWidget);
      expect(find.text('QUICK NAVIGATION'), findsOneWidget);

      // Empty results state
      await tester.enterText(find.byType(TextField), 'zzzz_nonexistent_query');
      await tester.pumpAndSettle();
      expect(find.text('No matching records found'), findsOneWidget);
    });

    testWidgets('tapping notification bell opens dropdown with empty state when no alerts', (tester) async {
      tester.view.physicalSize = const Size(1200, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            userProfileProvider.overrideWith((ref) => FakeUserProfileNotifier(UserProfile.defaultProfile)),
            upcomingAssessmentsStreamProvider.overrideWith((ref) => Stream.value([])),
            allAssessmentsStreamProvider.overrideWith((ref) => Stream.value([])),
            weeklyRoutineStreamProvider.overrideWith((ref) => Stream.value([])),
          ],
          child: MaterialApp(
            home: Scaffold(
              appBar: PreferredSize(
                preferredSize: const Size.fromHeight(64),
                child: DesktopNavBar(
                  selectedIndex: 0,
                  onDestinationSelected: (_) {},
                ),
              ),
              body: const SizedBox(),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Tap notification bell
      await tester.tap(find.byIcon(Icons.notifications_none_rounded));
      await tester.pumpAndSettle();

      // Popup menu contents
      expect(find.text("You're all caught up"), findsOneWidget);
    });

    testWidgets('tapping profile menu opens dropdown with academic track and sign out', (tester) async {
      tester.view.physicalSize = const Size(1200, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      const testProfile = UserProfile(
        uid: 'test-user',
        email: 'student@chondrobindu.edu',
        displayName: 'Tanvir Hossain',
        institutionType: InstitutionType.university,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            userProfileProvider.overrideWith((ref) => FakeUserProfileNotifier(testProfile)),
            upcomingAssessmentsStreamProvider.overrideWith((ref) => Stream.value([])),
          ],
          child: MaterialApp(
            home: Scaffold(
              appBar: PreferredSize(
                preferredSize: const Size.fromHeight(64),
                child: DesktopNavBar(
                  selectedIndex: 0,
                  onDestinationSelected: (_) {},
                ),
              ),
              body: const SizedBox(),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Tap profile chip
      await tester.tap(find.text('Tanvir Hossain'));
      await tester.pumpAndSettle();

      // Popup menu items (Academic Journal removed)
      expect(find.text('student@chondrobindu.edu'), findsOneWidget);
      expect(find.text('Academic Journal'), findsNothing);
      expect(find.text('Profile & Preferences'), findsOneWidget);
      expect(find.text('Help & Support'), findsOneWidget);
      expect(find.text('About Developer'), findsOneWidget);
      expect(find.text('Sign Out'), findsOneWidget);

      // Tap About Developer -> custom Stitch dialog
      await tester.tap(find.text('About Developer'));
      await tester.pumpAndSettle();

      expect(find.text('v1.0.0'), findsOneWidget);
      expect(find.text('Shahriyer Sayem (Utso)'), findsOneWidget);
      expect(find.text('Dept. of Electrical & Electronic Engineering, BUET'), findsOneWidget);
      expect(find.text('Open Source Licenses'), findsOneWidget);
    });
  });

  group('InsightsScreen Desktop Analytics Tests', () {
    testWidgets('renders desktop period selector and authentic zero KPI state', (tester) async {
      tester.view.physicalSize = const Size(1200, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            studySessionsRangeStreamProvider.overrideWith((ref, param) => Stream.value([])),
            coursesStreamProvider.overrideWith((ref) => Stream.value([])),
          ],
          child: const MaterialApp(
            home: InsightsScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Period filters
      expect(find.text('Day'), findsOneWidget);
      expect(find.text('Week'), findsOneWidget);
      expect(find.text('Month'), findsOneWidget);
      expect(find.text('Trend'), findsOneWidget);

      // KPIs for zero sessions
      expect(find.text('0h 0m'), findsWidgets);
      expect(find.text('TOTAL FOCUS TIME'), findsOneWidget);
      expect(find.text('SESSIONS RECORDED'), findsOneWidget);
      expect(find.text('MAX SINGLE SESSION'), findsOneWidget);
      expect(find.text('AVG DAILY FOCUS'), findsOneWidget);

      // Empty state prompt
      expect(find.text('No study sessions recorded for this period. Use the Timer to start logging focus blocks.'), findsOneWidget);
      expect(find.text('Start Focus'), findsOneWidget);

      // Switch to Day period
      await tester.tap(find.text('Day'));
      await tester.pumpAndSettle();
      expect(find.text('DAY FOCUS TIME'), findsOneWidget);

      // Verify date stepping chevrons
      final chevronRight = find.byIcon(Icons.chevron_right_rounded).first;
      expect(chevronRight, findsOneWidget);
      await tester.tap(chevronRight);
      await tester.pumpAndSettle();
    });

    testWidgets('renders full desktop Insights layout (7/5 split, charts, circadian rhythm, rigor matrix) with study sessions', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final now = DateTime.now();
      final sampleSessions = [
        StudySession(
          id: 's1',
          courseId: 'cse109',
          courseCode: 'CSE 109',
          courseTitle: 'Computer Prog',
          durationSeconds: 3600,
          startedAt: DateTime(now.year, now.month, now.day, 10, 0),
          endedAt: DateTime(now.year, now.month, now.day, 11, 0),
        ),
        StudySession(
          id: 's2',
          courseId: 'math159',
          courseCode: 'MATH 159',
          courseTitle: 'Calculus II',
          durationSeconds: 7200,
          startedAt: DateTime(now.year, now.month, now.day, 14, 0),
          endedAt: DateTime(now.year, now.month, now.day, 16, 0),
        ),
      ];

      const testProfile = UserProfile(
        uid: 'uni-scholar-1',
        email: 'scholar@buet.ac.bd',
        displayName: 'Shahriyer',
        institutionType: InstitutionType.university,
        level: '2',
        term: '24.2',
        universityName: 'BUET',
        department: 'CSE',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            userProfileProvider.overrideWith((ref) => FakeUserProfileNotifier(testProfile)),
            liveUserProfileProvider.overrideWith((ref) => Stream.value(testProfile)),
            studySessionsRangeStreamProvider.overrideWith((ref, param) => Stream.value(sampleSessions)),
            recentStudySessionsStreamProvider.overrideWith((ref) => Stream.value(sampleSessions)),
            coursesStreamProvider.overrideWith((ref) => Stream.value(const [
              Course(id: 'cse109', code: 'CSE 109', title: 'Computer Prog', credits: 3.0),
              Course(id: 'math159', code: 'MATH 159', title: 'Calculus II', credits: 3.0),
            ])),
            attendanceRecordsStreamProvider.overrideWith((ref) => Stream.value([])),
            upcomingAssessmentsStreamProvider.overrideWith((ref) => Stream.value([])),
          ],
          child: const MaterialApp(
            home: InsightsScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // Verify 1:1 Stitch structure
      expect(find.textContaining('UNIVERSITY TRACK'), findsOneWidget);
      expect(find.text('TOTAL FOCUS TIME'), findsOneWidget);
      expect(find.text('3h 0m'), findsAtLeastNWidgets(2)); // KPI card, Donut center, Course breakdown
      expect(find.text('SESSIONS RECORDED'), findsOneWidget);
      expect(find.text('2'), findsOneWidget);
      expect(find.text('MAX SINGLE SESSION'), findsOneWidget);
      expect(find.text('2h 0m'), findsNWidgets(2)); // KPI card and Course legend
      expect(find.text('AVG DAILY FOCUS'), findsOneWidget);

      // Verify sections
      expect(find.text('Course Allocation'), findsOneWidget);
      expect(find.text('Circadian Focus Rhythm'), findsOneWidget);
      expect(find.text('Study Rigor Matrix'), findsOneWidget);
      expect(find.text('ATELIER SPECIFICATION: CHONDROBINDU CORE 2.4 — FORMAL PROOF & REASONING SYSTEM'), findsOneWidget);
    });

    testWidgets('unmounting DesktopNavBar on breakpoint resize dismisses open popup menu barrier', (tester) async {
      tester.view.physicalSize = const Size(1200, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      const testProfile = UserProfile(
        uid: 'test-user',
        email: 'test@chondrobindu.edu',
        displayName: 'Ayesha Rahman',
        institutionType: InstitutionType.university,
      );

      bool isDesktop = true;
      late StateSetter toggleBreakpoint;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            userProfileProvider.overrideWith((ref) => FakeUserProfileNotifier(testProfile)),
            upcomingAssessmentsStreamProvider.overrideWith((ref) => Stream.value([])),
          ],
          child: MaterialApp(
            home: StatefulBuilder(
              builder: (context, setState) {
                toggleBreakpoint = setState;
                return Scaffold(
                  appBar: isDesktop
                      ? PreferredSize(
                          preferredSize: const Size.fromHeight(64),
                          child: DesktopNavBar(
                            selectedIndex: 0,
                            onDestinationSelected: (_) {},
                          ),
                        )
                      : null,
                  body: const SizedBox(),
                );
              },
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Desktop layout is active (DesktopNavBar present)
      expect(find.byType(DesktopNavBar), findsOneWidget);

      // Open Profile popup menu via Profile chip
      final profileMenuButton = find.text('Ayesha Rahman');
      expect(profileMenuButton, findsOneWidget);
      await tester.tap(profileMenuButton);
      await tester.pumpAndSettle();

      // PopupMenu is open, PopupRoute barrier is active
      expect(find.byType(ModalBarrier), findsWidgets);
      expect(find.text('Profile & Preferences'), findsOneWidget);

      // Switch to mobile breakpoint (unmounting DesktopNavBar)
      toggleBreakpoint(() {
        isDesktop = false;
      });
      await tester.pump();
      await tester.pumpAndSettle();

      // DesktopNavBar unmounted and active PopupRoute barrier was safely popped in deactivate()
      expect(find.byType(DesktopNavBar), findsNothing);
      expect(find.text('Profile & Preferences'), findsNothing);
    });
  });
}

