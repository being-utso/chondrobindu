import 'package:chondrobindu/groups/models/study_group_models.dart';
import 'package:chondrobindu/groups/utils/study_clock.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('StudyClock UTC+6 04:00 cutoff, Saturday week, and lazy rollover', () {
    test('03:59 UTC+6 belongs to previous study day; 04:00 UTC+6 starts new study day', () {
      // 2026-12-10 03:59 UTC+6 == 2026-12-09 21:59 UTC
      final beforeCutoff = DateTime.utc(2026, 12, 9, 21, 59);
      // 2026-12-10 04:00 UTC+6 == 2026-12-09 22:00 UTC
      final atCutoff = DateTime.utc(2026, 12, 9, 22, 0);

      expect(StudyClock.dayKey(beforeCutoff), '2026-12-09');
      expect(StudyClock.dayKey(atCutoff), '2026-12-10');
      expect(StudyClock.yesterdayDayKey(atCutoff), '2026-12-09');
    });

    test('weekKey starts on Saturday', () {
      // Friday 2026-12-11 10:00 UTC+6 -> week started Sat 2026-12-05
      final friday = DateTime.utc(2026, 12, 11, 4, 0);
      // Saturday 2026-12-12 03:30 UTC+6 -> still Friday study day -> week 2026-12-05
      final satBeforeCutoff = DateTime.utc(2026, 12, 11, 21, 30);
      // Saturday 2026-12-12 04:00 UTC+6 -> new Saturday study week 2026-12-12
      final satAtCutoff = DateTime.utc(2026, 12, 11, 22, 0);

      expect(StudyClock.weekKey(friday), '2026-12-05');
      expect(StudyClock.weekKey(satBeforeCutoff), '2026-12-05');
      expect(StudyClock.weekKey(satAtCutoff), '2026-12-12');
    });

    test('monthKey rolls over at 04:00 on the 1st of the month', () {
      // 2026-12-01 03:59 UTC+6 -> still 2026-11
      final beforeMonthRollover = DateTime.utc(2026, 11, 30, 21, 59);
      // 2026-12-01 04:00 UTC+6 -> 2026-12
      final atMonthRollover = DateTime.utc(2026, 11, 30, 22, 0);

      expect(StudyClock.monthKey(beforeMonthRollover), '2026-11');
      expect(StudyClock.monthKey(atMonthRollover), '2026-12');
    });

    test('streak continues when ls == yesterday, breaks when older than yesterday', () {
      final today = DateTime.utc(2026, 12, 10, 6, 0); // 12:00 UTC+6

      expect(StudyClock.effectiveStreak(5, '2026-12-10', today), 5);
      expect(StudyClock.effectiveStreak(5, '2026-12-09', today), 5);
      expect(StudyClock.effectiveStreak(5, '2026-12-08', today), 0);

      // Stopping a 25-min session when ls == yesterday increments streak to 6
      final continued = StudyClock.computeStopUpdate(
        now: today,
        rawSessionSeconds: 1500,
        prevDaySeconds: 3600,
        prevDayKey: '2026-12-09', // stale day -> lazy resets to 0
        prevWeekSeconds: 3600,
        prevWeekKey: StudyClock.weekKey(today),
        prevMonthSeconds: 3600,
        prevMonthKey: '2026-12',
        prevStreak: 5,
        prevStreakDayKey: '2026-12-09',
      );
      expect(continued.daySeconds, 1500);
      expect(continued.weekSeconds, 5100);
      expect(continued.streak, 6);
      expect(continued.lastStreakDayKey, '2026-12-10');

      // Stopping a 25-min session after missing a day resets streak to 1
      final broken = StudyClock.computeStopUpdate(
        now: today,
        rawSessionSeconds: 1500,
        prevDaySeconds: 0,
        prevDayKey: '2026-12-08',
        prevWeekSeconds: 0,
        prevWeekKey: '2026-12-05',
        prevMonthSeconds: 0,
        prevMonthKey: '2026-12',
        prevStreak: 9,
        prevStreakDayKey: '2026-12-08',
      );
      expect(broken.streak, 1);
      expect(broken.lastStreakDayKey, '2026-12-10');
    });

    test('enforces 4h/session and 16h/day hard caps', () {
      final today = DateTime.utc(2026, 12, 10, 10, 0);
      final dk = StudyClock.dayKey(today);
      final wk = StudyClock.weekKey(today);
      final mk = StudyClock.monthKey(today);

      // Session > 4h is capped at 4h (14400s)
      final res1 = StudyClock.computeStopUpdate(
        now: today,
        rawSessionSeconds: 20000,
        prevDaySeconds: 0,
        prevDayKey: dk,
        prevWeekSeconds: 0,
        prevWeekKey: wk,
        prevMonthSeconds: 0,
        prevMonthKey: mk,
        prevStreak: 0,
        prevStreakDayKey: '',
      );
      expect(res1.creditedSeconds, 14400);
      expect(res1.daySeconds, 14400);

      // Already at 15h (54000s) today -> only 1h (3600s) room left before 16h cap
      final res2 = StudyClock.computeStopUpdate(
        now: today,
        rawSessionSeconds: 7200,
        prevDaySeconds: 54000,
        prevDayKey: dk,
        prevWeekSeconds: 54000,
        prevWeekKey: wk,
        prevMonthSeconds: 54000,
        prevMonthKey: mk,
        prevStreak: 1,
        prevStreakDayKey: dk,
      );
      expect(res2.creditedSeconds, 3600);
      expect(res2.daySeconds, 57600);
    });

    test('LiveMemberState treats stale exp as not live and adds live elapsed to totals', () {
      final sa = DateTime.utc(2026, 12, 10, 4, 0);
      final exp = DateTime.utc(2026, 12, 10, 5, 0);
      final nowLive = DateTime.utc(2026, 12, 10, 4, 30);
      final nowExpired = DateTime.utc(2026, 12, 10, 5, 1);

      final member = LiveMemberState(
        uid: 'u1',
        n: 'Utso',
        presence: LivePresence(run: true, sub: 'EEE 101', sa: sa, exp: exp),
        totals: LiveTotals(
          d: 600,
          dk: StudyClock.dayKey(nowLive),
          w: 1200,
          wk: StudyClock.weekKey(nowLive),
          m: 2400,
          mk: StudyClock.monthKey(nowLive),
        ),
      );

      expect(member.isCurrentlyLive(nowLive), isTrue);
      expect(member.liveElapsedSeconds(nowLive), 1800);
      expect(member.effectiveDaySeconds(nowLive), 2400);

      expect(member.isCurrentlyLive(nowExpired), isFalse);
      expect(member.liveElapsedSeconds(nowExpired), 0);
      expect(member.effectiveDaySeconds(nowExpired), 600);
    });
  });
}
