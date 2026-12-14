import 'package:chondrobindu/core/theme/app_theme.dart';
import 'package:chondrobindu/groups/config/groups_remote_config.dart';
import 'package:chondrobindu/groups/models/study_group_models.dart';
import 'package:chondrobindu/groups/providers/groups_providers.dart';
import 'package:chondrobindu/groups/repositories/mock_groups_repository.dart';
import 'package:chondrobindu/groups/utils/study_clock.dart';
import 'package:chondrobindu/groups/widgets/home_study_groups_card.dart';
import 'package:chondrobindu/groups/widgets/insights_groups_tab.dart';
import 'package:chondrobindu/providers/user_profile_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _TestUserProfileNotifier extends UserProfileNotifier {
  _TestUserProfileNotifier(UserProfile initial) {
    state = initial;
  }
}

void main() {
  final sampleGroups = List.generate(
    5,
    (i) => StudyGroup(
      gid: 'g_$i',
      name: 'BUET Study Circle ${i + 1}',
      ownerUid: 'u1',
      memberCount: 10 + i,
      inviteCode: 'CODE0$i',
    ),
  );

  final now = DateTime.now();
  final dk = StudyClock.dayKey(now);
  final wk = StudyClock.weekKey(now);
  final mk = StudyClock.monthKey(now);

  final sampleMembers = [
    LiveMemberState(
      uid: 'u1',
      n: 'Utso Sayem',
      presence: const LivePresence(run: true, sub: 'EEE 101'),
      totals: LiveTotals(d: 3600, dk: dk, w: 7200, wk: wk, m: 14400, mk: mk),
      streak: LiveStreak(s: 4, ls: dk),
    ),
    LiveMemberState(
      uid: 'u2',
      n: 'Ayan Karim',
      presence: const LivePresence(run: false),
      totals: LiveTotals(d: 1800, dk: dk, w: 3600, wk: wk, m: 7200, mk: mk),
      streak: LiveStreak(s: 2, ls: dk),
    ),
  ];

  final profile = UserProfile(
    uid: 'u1',
    displayName: 'Utso Sayem',
    groupIds: sampleGroups.map((g) => g.gid).toList(),
    isLoaded: true,
  );

  setUp(() {
    GroupsRemoteConfig.instance.groupsEnabled = true;
  });

  Widget wrapWidget({
    required Widget child,
    required Size size,
    required ThemeData theme,
  }) {
    return ProviderScope(
      overrides: [
        userProfileProvider.overrideWith((_) => _TestUserProfileNotifier(profile)),
        groupsRepositoryProvider.overrideWithValue(MockGroupsRepository(enableSimulation: false)),
        myGroupsProvider.overrideWith((_) async => sampleGroups),
        cachedTopGroupsSnapshotsProvider.overrideWith(
          (_) async => {for (final g in sampleGroups.take(3)) g.gid: sampleMembers},
        ),
        insightsGroupSnapshotProvider.overrideWith((ref, gid) async => sampleMembers),
        personalStatsSummaryProvider.overrideWith(
          (_) async => const PersonalStatsSummary(d: 3600, s: 4),
        ),
      ],
      child: MaterialApp(
        theme: theme,
        home: MediaQuery(
          data: MediaQueryData(size: size),
          child: Scaffold(
            body: SingleChildScrollView(child: child),
          ),
        ),
      ),
    );
  }

  testWidgets('HomeStudyGroupsCard renders 3 groups, See all, and +2 more on Desktop Dark & Light', (tester) async {
    for (final theme in [AppTheme.darkTheme, AppTheme.lightTheme]) {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        wrapWidget(
          child: const Padding(
            padding: EdgeInsets.all(24),
            child: HomeStudyGroupsCard(),
          ),
          size: const Size(1440, 900),
          theme: theme,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Study Groups'), findsOneWidget);
      expect(find.text('5'), findsOneWidget);
      expect(find.text('See all →'), findsOneWidget);
      expect(find.text('+2 more groups · See all →'), findsOneWidget);
      expect(find.text('BUET Study Circle 5'), findsOneWidget);
      expect(find.text('BUET Study Circle 4'), findsOneWidget);
      expect(find.text('BUET Study Circle 3'), findsOneWidget);
      expect(find.text('BUET Study Circle 1'), findsNothing);
    }
  });

  testWidgets('HomeStudyGroupsCard renders cleanly at 390px mobile without overflow', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      wrapWidget(
        child: const Padding(
          padding: EdgeInsets.all(16),
          child: HomeStudyGroupsCard(),
        ),
        size: const Size(390, 844),
        theme: AppTheme.darkTheme,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Study Groups'), findsOneWidget);
    expect(find.text('See all →'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('InsightsGroupsTab renders KPIs, period switcher, and standings on Desktop & Mobile', (tester) async {
    for (final isDesktop in [true, false]) {
      final size = isDesktop ? const Size(1440, 900) : const Size(390, 844);
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        wrapWidget(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: InsightsGroupsTab(isDesktop: isDesktop),
          ),
          size: size,
          theme: isDesktop ? AppTheme.darkTheme : AppTheme.lightTheme,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('YOUR RANK'), findsOneWidget);
      expect(find.text('GROUP STUDY TIME'), findsOneWidget);
      expect(find.text('GROUP STREAK'), findsOneWidget);
      expect(find.text('PEERS ACTIVE'), findsOneWidget);
      expect(find.text('Open Study Hall →'), findsOneWidget);
      expect(find.text('Utso Sayem'), findsOneWidget);
      expect(find.text('Ayan Karim'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('InsightsGroupsTab switches Day/Week/Month instantly without skeleton and shows Retry on error', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      wrapWidget(
        child: const Padding(
          padding: EdgeInsets.all(16),
          child: InsightsGroupsTab(isDesktop: true),
        ),
        size: const Size(1440, 900),
        theme: AppTheme.darkTheme,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('1h 0m'), findsWidgets); // Day total for u1 (3600s)

    await tester.tap(find.text('Week'));
    await tester.pump();
    expect(find.text('2h 0m'), findsWidgets); // Week total for u1 (7200s)

    await tester.tap(find.text('Month'));
    await tester.pump();
    expect(find.text('4h 0m'), findsWidgets); // Month total for u1 (14400s)

    // Error state shows Retry button instead of stuck skeleton
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          userProfileProvider.overrideWith((_) => _TestUserProfileNotifier(profile)),
          groupsRepositoryProvider.overrideWithValue(MockGroupsRepository(enableSimulation: false)),
          myGroupsProvider.overrideWith((_) async => sampleGroups),
          insightsGroupSnapshotProvider.overrideWith((ref, gid) => Future.error('network')),
          personalStatsSummaryProvider.overrideWith((_) async => const PersonalStatsSummary()),
        ],
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: const MediaQuery(
            data: MediaQueryData(size: Size(1440, 900)),
            child: Scaffold(body: SingleChildScrollView(child: InsightsGroupsTab(isDesktop: true))),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Retry'), findsOneWidget);
  });
}
