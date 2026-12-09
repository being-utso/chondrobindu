import 'package:chondrobindu/groups/models/study_group_models.dart';
import 'package:chondrobindu/groups/services/presence_publisher.dart';
import 'package:chondrobindu/groups/utils/study_clock.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Fake-clock Study Groups rollover, streak, and leaderboard tests', () {
    test('multi-day fake clock progression across 04:00 cutoff, Saturday, and month boundary', () {
      // Day 1: Fri 2026-11-27 22:00 UTC+6 (Nov 27 16:00 UTC) -> 30 min session
      var clockNow = DateTime.utc(2026, 11, 27, 16, 0);
      var update = StudyClock.computeStopUpdate(
        now: clockNow,
        rawSessionSeconds: 1800,
        prevDaySeconds: 0,
        prevDayKey: '',
        prevWeekSeconds: 0,
        prevWeekKey: '',
        prevMonthSeconds: 0,
        prevMonthKey: '',
        prevStreak: 0,
        prevStreakDayKey: '',
      );
      expect(update.dayKey, '2026-11-27');
      expect(update.weekKey, '2026-11-21'); // Previous Saturday
      expect(update.monthKey, '2026-11');
      expect(update.streak, 1);

      // Day 2: Sat 2026-11-28 04:05 UTC+6 (Nov 27 22:05 UTC) -> new day AND new Saturday week!
      clockNow = DateTime.utc(2026, 11, 27, 22, 5);
      update = StudyClock.computeStopUpdate(
        now: clockNow,
        rawSessionSeconds: 1800,
        prevDaySeconds: update.daySeconds,
        prevDayKey: update.dayKey,
        prevWeekSeconds: update.weekSeconds,
        prevWeekKey: update.weekKey,
        prevMonthSeconds: update.monthSeconds,
        prevMonthKey: update.monthKey,
        prevStreak: update.streak,
        prevStreakDayKey: update.lastStreakDayKey,
      );
      expect(update.dayKey, '2026-11-28');
      expect(update.weekKey, '2026-11-28'); // Saturday reset
      expect(update.daySeconds, 1800);
      expect(update.weekSeconds, 1800);
      expect(update.monthSeconds, 3600);
      expect(update.streak, 2);

      // Skip 2 days -> Dec 01 03:30 UTC+6 (Nov 30 21:30 UTC, still Nov 30 study day)
      clockNow = DateTime.utc(2026, 11, 30, 21, 30);
      expect(StudyClock.effectiveStreak(update.streak, update.lastStreakDayKey, clockNow), 0);

      // Session on Dec 01 04:10 UTC+6 (Dec 01 study day & new month 2026-12)
      clockNow = DateTime.utc(2026, 11, 30, 22, 10);
      update = StudyClock.computeStopUpdate(
        now: clockNow,
        rawSessionSeconds: 1500,
        prevDaySeconds: update.daySeconds,
        prevDayKey: update.dayKey,
        prevWeekSeconds: update.weekSeconds,
        prevWeekKey: update.weekKey,
        prevMonthSeconds: update.monthSeconds,
        prevMonthKey: update.monthKey,
        prevStreak: update.streak,
        prevStreakDayKey: update.lastStreakDayKey,
      );
      expect(update.dayKey, '2026-12-01');
      expect(update.monthKey, '2026-12');
      expect(update.monthSeconds, 1500); // lazy month reset
      expect(update.streak, 1); // broken streak restarted
    });

    test('leaderboard includes live elapsed time and drops stale exp ghosts', () {
      final now = DateTime.utc(2026, 12, 10, 10, 0);
      final dk = StudyClock.dayKey(now);
      final wk = StudyClock.weekKey(now);
      final mk = StudyClock.monthKey(now);

      final liveUser = LiveMemberState(
        uid: 'u1',
        n: 'Alice',
        presence: LivePresence(
          run: true,
          sub: 'Physics',
          sa: now.subtract(const Duration(minutes: 40)),
          exp: now.add(const Duration(minutes: 20)),
        ),
        totals: LiveTotals(d: 1200, dk: dk, w: 3600, wk: wk, m: 7200, mk: mk),
        streak: LiveStreak(s: 4, ls: dk),
      );

      final ghostUser = LiveMemberState(
        uid: 'u2',
        n: 'Ghost',
        presence: LivePresence(
          run: true,
          sub: 'Math',
          sa: now.subtract(const Duration(hours: 5)),
          exp: now.subtract(const Duration(minutes: 1)), // expired!
        ),
        totals: LiveTotals(d: 3000, dk: dk, w: 3000, wk: wk, m: 3000, mk: mk),
      );

      expect(liveUser.isCurrentlyLive(now), isTrue);
      expect(liveUser.effectiveDaySeconds(now), 3600); // 1200 + 2400 live
      expect(ghostUser.isCurrentlyLive(now), isFalse);
      expect(ghostUser.effectiveDaySeconds(now), 3000); // 0 live added
    });

    test('away-gap suggestion defaults to capped minutes', () {
      expect(
        PresencePublisher.computeAwayGapDefaultMinutes(
          gap: const Duration(hours: 6),
          capMinutes: 240,
        ),
        240,
      );
      expect(
        PresencePublisher.computeAwayGapDefaultMinutes(
          gap: const Duration(minutes: 45),
          capMinutes: 240,
        ),
        45,
      );
    });
  });
}
