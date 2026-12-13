import 'package:chondrobindu/core/theme/app_theme.dart';
import 'package:chondrobindu/groups/config/groups_remote_config.dart';
import 'package:chondrobindu/groups/models/study_group_models.dart';
import 'package:chondrobindu/groups/providers/groups_providers.dart';
import 'package:chondrobindu/groups/repositories/mock_groups_repository.dart';
import 'package:chondrobindu/groups/utils/study_clock.dart';
import 'package:chondrobindu/groups/widgets/create_join_group_dialogs.dart';
import 'package:chondrobindu/groups/widgets/groups_banners.dart';
import 'package:chondrobindu/groups/widgets/groups_home_screen.dart';
import 'package:chondrobindu/groups/widgets/groups_mobile_sheet.dart';
import 'package:chondrobindu/groups/widgets/groups_slide_over_panel.dart';
import 'package:chondrobindu/groups/widgets/groups_workspace_screen.dart';
import 'package:chondrobindu/groups/widgets/home_study_groups_card.dart';
import 'package:chondrobindu/groups/widgets/timer_group_broadcast_bar.dart';
import 'package:chondrobindu/providers/firestore_providers.dart';
import 'package:chondrobindu/providers/journal_provider.dart';
import 'package:chondrobindu/providers/nav_provider.dart';
import 'package:chondrobindu/providers/user_profile_provider.dart';
import 'package:chondrobindu/screens/insights_screen.dart';
import 'package:chondrobindu/services/exam_service.dart';
import 'package:chondrobindu/widgets/desktop_nav_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

class _FakeProfileNotifier extends UserProfileNotifier {
  _FakeProfileNotifier(UserProfile initial) : super(firestore: null, auth: null, storage: null) {
    state = initial;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;

  setUp(() {
    GroupsRemoteConfig.instance.groupsEnabled = true;
    GroupsRemoteConfig.instance.resetCircuitBreaker();
  });

  group('GroupsHomeScreen & GroupDetailView UI Tests', () {
    final now = DateTime.now();
    final dk = StudyClock.dayKey(now);
    final wk = StudyClock.weekKey(now);
    final mk = StudyClock.monthKey(now);

    const testGroup = StudyGroup(
      gid: 'g1',
      name: 'BUET EEE 23',
      description: 'Focus quietly together.',
      visibility: GroupVisibility.public,
      ownerUid: 'u1',
      memberCount: 2,
      cap: 30,
      trackTag: 'university',
      inviteCode: 'EEE23A',
    );

    final liveMembers = [
      LiveMemberState(
        uid: 'u1',
        n: 'Utso',
        presence: LivePresence(
          run: true,
          sub: 'EEE 101',
          sa: now.subtract(const Duration(minutes: 25)),
          exp: now.add(const Duration(minutes: 35)),
        ),
        totals: LiveTotals(d: 1800, dk: dk, w: 3600, wk: wk, m: 7200, mk: mk),
        streak: LiveStreak(s: 5, ls: dk),
      ),
      LiveMemberState(
        uid: 'u2',
        n: 'Ayan',
        presence: const LivePresence(run: false),
        totals: LiveTotals(d: 900, dk: dk, w: 1800, wk: wk, m: 3600, mk: mk),
        streak: LiveStreak(s: 2, ls: dk),
      ),
    ];

    testWidgets('renders Desktop master-detail in Dark & Light modes with Live and Leaderboard tabs', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      const profile = UserProfile(
        uid: 'u1',
        displayName: 'Utso',
        isLoaded: true,
        isUniversityStudent: true,
        groupIds: ['g1'],
      );

      for (final theme in [AppTheme.darkTheme, AppTheme.lightTheme]) {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              userProfileProvider.overrideWith((ref) => _FakeProfileNotifier(profile)),
              navigationIndexProvider.overrideWith((ref) => 3),
              myGroupsProvider.overrideWith((ref) async => [testGroup]),
              personalStatsSummaryProvider.overrideWith(
                (ref) async => PersonalStatsSummary(d: 1800, dk: dk, w: 3600, wk: wk, m: 7200, mk: mk, s: 5, ls: dk),
              ),
              activeGroupLiveMembersProvider('g1').overrideWith((ref) => Stream.value(liveMembers)),
            ],
            child: MaterialApp(
              theme: theme,
              home: const GroupsHomeScreen(),
            ),
          ),
        );

        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        expect(find.text('Study Groups'), findsOneWidget);
        expect(find.text('BUET EEE 23'), findsWidgets);
        expect(find.text('Utso (You)'), findsWidgets);
        expect(find.text('Ayan'), findsWidgets);
        expect(find.text('Studying EEE 101'), findsOneWidget);

        // Switch to Leaderboard tab
        await tester.tap(find.text('Leaderboard'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.text('#1'), findsOneWidget);
        expect(find.text('#2'), findsOneWidget);
      }
    });

    testWidgets('renders Mobile empty state cleanly at 390px', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      const profile = UserProfile(
        uid: 'u1',
        displayName: 'Utso',
        isLoaded: true,
        groupIds: [],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            userProfileProvider.overrideWith((ref) => _FakeProfileNotifier(profile)),
            navigationIndexProvider.overrideWith((ref) => 3),
            myGroupsProvider.overrideWith((ref) async => []),
            personalStatsSummaryProvider.overrideWith((ref) async => const PersonalStatsSummary()),
          ],
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            home: const GroupsHomeScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();
      expect(find.text('Discover Public Groups'), findsOneWidget);
      expect(find.textContaining('No study groups yet'), findsOneWidget);
    });
  });

  group('Study Groups Relocation & Remote Config Flag Gating', () {
    final now = DateTime.now();
    final dk = StudyClock.dayKey(now);
    final wk = StudyClock.weekKey(now);
    final mk = StudyClock.monthKey(now);

    const testGroup = StudyGroup(
      gid: 'g1',
      name: 'BUET EEE 23',
      description: 'Focus quietly together.',
      visibility: GroupVisibility.public,
      ownerUid: 'u1',
      memberCount: 2,
      cap: 30,
      trackTag: 'university',
      inviteCode: 'EEE23A',
    );

    final liveMembers = [
      LiveMemberState(
        uid: 'u1',
        n: 'Utso',
        presence: LivePresence(
          run: true,
          sub: 'EEE 101',
          sa: now.subtract(const Duration(minutes: 25)),
          exp: now.add(const Duration(minutes: 35)),
        ),
        totals: LiveTotals(d: 1800, dk: dk, w: 3600, wk: wk, m: 7200, mk: mk),
        streak: LiveStreak(s: 5, ls: dk),
      ),
      LiveMemberState(
        uid: 'u2',
        n: 'Ayan',
        presence: const LivePresence(run: false),
        totals: LiveTotals(d: 900, dk: dk, w: 1800, wk: wk, m: 3600, mk: mk),
        streak: LiveStreak(s: 2, ls: dk),
      ),
    ];

    testWidgets('groupsEnabled == false hides HomeStudyGroupsCard, TimerGroupBroadcastBar, and Insights Groups tab',
        (tester) async {
      GroupsRemoteConfig.instance.groupsEnabled = false;
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      const profile = UserProfile(
        uid: 'u1',
        displayName: 'Utso',
        isLoaded: true,
        isUniversityStudent: true,
        groupIds: ['g1'],
      );

      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            userProfileProvider.overrideWith((ref) => _FakeProfileNotifier(profile)),
            liveUserProfileProvider.overrideWith((ref) => Stream.value(profile)),
            myGroupsProvider.overrideWith((ref) async => [testGroup]),
            cachedTopGroupLiveMembersProvider.overrideWith((ref) async => liveMembers),
            cachedTopGroupsSnapshotsProvider.overrideWith((ref) async => {testGroup.gid: liveMembers}),
            personalStatsSummaryProvider.overrideWith(
              (ref) async => PersonalStatsSummary(d: 1800, dk: dk, w: 3600, wk: wk, m: 7200, mk: mk, s: 5, ls: dk),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            home: const Scaffold(
              body: Column(
                children: [
                  HomeStudyGroupsCard(),
                  TimerGroupBroadcastBar(),
                ],
              ),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();
      expect(find.text('Study Groups'), findsNothing);
      expect(find.text('Join or create a group'), findsNothing);
      expect(find.text('Broadcast to'), findsNothing);

      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            userProfileProvider.overrideWith((ref) => _FakeProfileNotifier(profile)),
            liveUserProfileProvider.overrideWith((ref) => Stream.value(profile)),
            studySessionsRangeStreamProvider.overrideWith((ref, param) => Stream.value([])),
            recentStudySessionsStreamProvider.overrideWith((ref) => Stream.value([])),
            coursesStreamProvider.overrideWith((ref) => Stream.value([])),
            journalStreamProvider.overrideWith((ref) => Stream.value([])),
            attendanceRecordsStreamProvider.overrideWith((ref) => Stream.value([])),
            examsStreamProvider.overrideWith((ref) => Stream.value([])),
            upcomingAssessmentsStreamProvider.overrideWith((ref) => Stream.value([])),
          ],
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            home: const InsightsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Groups'), findsNothing);
    });

    testWidgets('groupsEnabled == true renders HomeStudyGroupsCard empty CTA & populated state + TimerGroupBroadcastBar',
        (tester) async {
      GroupsRemoteConfig.instance.groupsEnabled = true;

      const emptyProfile = UserProfile(
        uid: 'u1',
        displayName: 'Utso',
        isLoaded: true,
        groupIds: [],
      );

      // 1. Empty state on HomeStudyGroupsCard
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            userProfileProvider.overrideWith((ref) => _FakeProfileNotifier(emptyProfile)),
            myGroupsProvider.overrideWith((ref) async => []),
            cachedTopGroupLiveMembersProvider.overrideWith((ref) async => []),
            cachedTopGroupsSnapshotsProvider.overrideWith((ref) async => const {}),
            personalStatsSummaryProvider.overrideWith((ref) async => const PersonalStatsSummary()),
          ],
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            home: const Scaffold(body: HomeStudyGroupsCard()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Join or create a group'), findsOneWidget);

      // 2. Populated state on HomeStudyGroupsCard & TimerGroupBroadcastBar
      const activeProfile = UserProfile(
        uid: 'u1',
        displayName: 'Utso',
        isLoaded: true,
        groupIds: ['g1'],
      );

      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            userProfileProvider.overrideWith((ref) => _FakeProfileNotifier(activeProfile)),
            myGroupsProvider.overrideWith((ref) async => [testGroup]),
            cachedTopGroupLiveMembersProvider.overrideWith((ref) async => liveMembers),
            cachedTopGroupsSnapshotsProvider.overrideWith((ref) async => {testGroup.gid: liveMembers}),
            personalStatsSummaryProvider.overrideWith(
              (ref) async => PersonalStatsSummary(d: 1800, dk: dk, w: 3600, wk: wk, m: 7200, mk: mk, s: 5, ls: dk),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            home: const Scaffold(
              body: Column(
                children: [
                  HomeStudyGroupsCard(),
                  SizedBox(height: 12),
                  TimerGroupBroadcastBar(),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('BUET EEE 23'), findsWidgets);
      expect(find.textContaining('studying now'), findsOneWidget);
      expect(find.textContaining('Rank #1'), findsOneWidget);
      expect(find.textContaining('5d streak'), findsOneWidget);
      expect(find.text('Broadcast to:'), findsOneWidget);
    });

    testWidgets('GroupsMobileSheet renders Live, Leaderboard, Members, Settings without overflow at 390x844 (Dark & Light)',
        (tester) async {
      GroupsRemoteConfig.instance.groupsEnabled = true;
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      const profile = UserProfile(
        uid: 'u_rafi',
        displayName: 'Rafi A.',
        isLoaded: true,
        isUniversityStudent: true,
      );

      for (final theme in [AppTheme.darkTheme, AppTheme.lightTheme]) {
        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              userProfileProvider.overrideWith((ref) => _FakeProfileNotifier(profile)),
            ],
            child: MaterialApp(
              theme: theme,
              home: const Scaffold(body: GroupsMobileSheet()),
            ),
          ),
        );

        await tester.pump();
        await tester.pump(const Duration(milliseconds: 120));
        await tester.pump(const Duration(milliseconds: 120));
        await tester.pump();

        expect(find.text('YOUR TODAY'), findsOneWidget);
        expect(find.text('STUDYING NOW'), findsOneWidget);
        expect(find.text('EEE 101'), findsWidgets);

        await tester.tap(find.text('Leaderboard'));
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.text('Day'), findsOneWidget);
        expect(find.text('Week'), findsOneWidget);
        expect(find.text('Month'), findsOneWidget);

        await tester.tap(find.text('Members'));
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.text('Owner'), findsOneWidget);

        await tester.ensureVisible(find.text('Settings'));
        await tester.tap(find.text('Settings'));
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.text('PRIVACY IN THIS GROUP'), findsOneWidget);
        expect(find.text('INVITE CODE'), findsOneWidget);
        expect(find.textContaining('group chat'), findsNothing);
      }
    });

    testWidgets('GroupsSlideOverPanel & GroupsWorkspaceScreen render cleanly at 1440x900 (Dark & Light) + banners',
        (tester) async {
      GroupsRemoteConfig.instance.groupsEnabled = true;
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      const profile = UserProfile(
        uid: 'u_rafi',
        displayName: 'Rafi A.',
        isLoaded: true,
        isUniversityStudent: true,
      );

      for (final theme in [AppTheme.darkTheme, AppTheme.lightTheme]) {
        // 1. Desktop Slide-Over Panel (~400px)
        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              userProfileProvider.overrideWith((ref) => _FakeProfileNotifier(profile)),
            ],
            child: MaterialApp(
              theme: theme,
              home: const Scaffold(body: Align(alignment: Alignment.centerRight, child: GroupsSlideOverPanel())),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 120));
        await tester.pump(const Duration(milliseconds: 120));
        await tester.pump();
        expect(find.text('YOUR TODAY'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('LEADERBOARD · TOP 5'),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('LEADERBOARD · TOP 5'), findsOneWidget);
        expect(find.text('Open full view'), findsWidgets);

        // 2. Desktop 3-Pane Workspace (/groups)
        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              userProfileProvider.overrideWith((ref) => _FakeProfileNotifier(profile)),
            ],
            child: MaterialApp(
              theme: theme,
              home: const GroupsWorkspaceScreen(),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 120));
        await tester.pump(const Duration(milliseconds: 120));
        await tester.pump();

        expect(find.text('MY GROUPS'), findsOneWidget);
        expect(find.text('YOUR STATS'), findsOneWidget);
        expect(find.text('INVITE CODE'), findsOneWidget);
        expect(find.text('GROUP RULES'), findsOneWidget);
        expect(find.text('Admin Tools'), findsOneWidget);
      }

      // 3. Offline, Limited, and Skeleton banners
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            userProfileProvider.overrideWith((ref) => _FakeProfileNotifier(profile)),
            mockGroupsModeProvider.overrideWith((ref) => MockGroupsMode.offline),
          ],
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            home: const Scaffold(
              body: Column(
                children: [
                  GroupsOfflineBanner(),
                  GroupsLimitedBanner(),
                  GroupsLoadingSkeleton(count: 2),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Showing saved data (offline)'), findsOneWidget);
      expect(find.text('Groups temporarily limited'), findsOneWidget);
    });

    testWidgets('Desktop Workspace: DISCOVER opens search/filters, Settings deduplicates, Admin Tools opens Admin tab',
        (tester) async {
      GroupsRemoteConfig.instance.groupsEnabled = true;
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      const profile = UserProfile(
        uid: 'u_rafi',
        displayName: 'Rafi A.',
        isLoaded: true,
        isUniversityStudent: true,
      );

      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            userProfileProvider.overrideWith((ref) => _FakeProfileNotifier(profile)),
          ],
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            home: const GroupsWorkspaceScreen(),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));
      await tester.pump(const Duration(milliseconds: 120));
      await tester.pump();

      // 1. Settings deduplication: INVITE CODE and GROUP RULES appear only once (right sidebar)
      await tester.tap(find.text('Settings'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('PRIVACY IN THIS GROUP'), findsOneWidget);
      expect(find.text('INVITE CODE'), findsOneWidget);
      expect(find.text('GROUP RULES'), findsOneWidget);

      // 2. Admin Tools opens real Admin tab with Pending Join Requests + Edit Group + Member Moderation
      await tester.tap(find.text('Admin Tools'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('PENDING JOIN REQUESTS'), findsOneWidget);
      expect(find.text('EDIT GROUP'), findsOneWidget);
      expect(find.text('MEMBER MODERATION'), findsOneWidget);
      expect(find.text('Zayed R.'), findsOneWidget);

      // 3. DISCOVER opens Discover & Search view (not empty placeholder)
      await tester.tap(find.text('DISCOVER'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('DISCOVER STUDY GROUPS'), findsOneWidget);
      expect(find.text('Study with others'), findsNothing);
      expect(find.text('INVITE ONLY'), findsWidgets);
      expect(find.text('Locked'), findsWidgets);
      expect(find.text('Request to Join'), findsOneWidget);
    });

    testWidgets('typing "g" inside CreateGroupDialog name field inserts "g" and does NOT open slide-over panel',
        (tester) async {
      GroupsRemoteConfig.instance.groupsEnabled = true;
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      const profile = UserProfile(
        uid: 'u_rafi',
        displayName: 'Rafi A.',
        isLoaded: true,
        isUniversityStudent: true,
      );

      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            userProfileProvider.overrideWith((ref) => _FakeProfileNotifier(profile)),
            upcomingAssessmentsStreamProvider.overrideWith((ref) => Stream.value([])),
            allAssessmentsStreamProvider.overrideWith((ref) => Stream.value([])),
            weeklyRoutineStreamProvider.overrideWith((ref) => Stream.value([])),
          ],
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            home: Scaffold(
              appBar: const DesktopNavBar(),
              body: Builder(
                builder: (ctx) => Center(
                  child: ElevatedButton(
                    onPressed: () => showDialog<void>(
                      context: ctx,
                      builder: (_) => const CreateGroupDialog(),
                    ),
                    child: const Text('Open Create'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      await tester.tap(find.text('Open Create'));
      await tester.pumpAndSettle();
      expect(find.text('Create Study Group'), findsOneWidget);

      final nameField = find.byType(TextField).first;
      await tester.tap(nameField);
      await tester.pump();
      await tester.enterText(nameField, 'group');
      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyG);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyG);
      await tester.pump();

      expect(find.text('group'), findsOneWidget);
      expect(find.byType(GroupsSlideOverPanel), findsNothing);
    });
  });
}
