import 'package:chondrobindu/core/theme/app_theme.dart';
import 'package:chondrobindu/groups/config/groups_remote_config.dart';
import 'package:chondrobindu/groups/models/study_group_models.dart';
import 'package:chondrobindu/groups/providers/groups_providers.dart';
import 'package:chondrobindu/groups/utils/study_clock.dart';
import 'package:chondrobindu/groups/widgets/groups_home_screen.dart';
import 'package:chondrobindu/providers/nav_provider.dart';
import 'package:chondrobindu/providers/user_profile_provider.dart';
import 'package:flutter/material.dart';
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
}
