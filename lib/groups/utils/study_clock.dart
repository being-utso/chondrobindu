/// Pure Dart time, period-key, lazy-reset, and streak engine for Study Groups.
///
/// Uses fixed UTC+6 (Bangladesh Standard Time) with a 04:00 AM study-day cutoff
/// and Saturday-start weeks, independent of device timezone or locale.
class StudyClock {
  static const Duration utcPlus6Offset = Duration(hours: 6);
  static const int studyDayCutoffHour = 4;
  static const int maxSessionCreditSeconds = 4 * 3600; // 4h cap per session
  static const int maxDailyCreditSeconds = 16 * 3600; // 16h cap per day
  static const int defaultMinStreakSeconds = 20 * 60; // 20 min default

  /// Converts any [DateTime] to the UTC+6 wall-clock representation.
  static DateTime toUtcPlus6(DateTime instant) {
    final utc = instant.isUtc ? instant : instant.toUtc();
    return utc.add(utcPlus6Offset);
  }

  /// Returns the logical study date (at midnight UTC) for [instant],
  /// shifting times before 04:00 AM UTC+6 back to the previous calendar day.
  static DateTime studyDate(DateTime instant) {
    final bdt = toUtcPlus6(instant);
    final shifted = bdt.hour < studyDayCutoffHour
        ? bdt.subtract(const Duration(days: 1))
        : bdt;
    return DateTime.utc(shifted.year, shifted.month, shifted.day);
  }

  /// Format YYYY-MM-DD for the logical study day of [instant].
  static String dayKey(DateTime instant) {
    final d = studyDate(instant);
    return _fmtDate(d);
  }

  /// Format YYYY-MM-DD for the logical study day immediately before [instant].
  static String yesterdayDayKey(DateTime instant) {
    final d = studyDate(instant).subtract(const Duration(days: 1));
    return _fmtDate(d);
  }

  /// Format YYYY-MM-DD of the Saturday starting the study week of [instant].
  static String weekKey(DateTime instant) {
    final d = studyDate(instant);
    // DateTime.weekday: Mon=1 .. Fri=5, Sat=6, Sun=7
    // Days since Saturday: Sat->0, Sun->1, Mon->2, ..., Fri->6
    final daysSinceSaturday = (d.weekday + 1) % 7;
    final saturday = d.subtract(Duration(days: daysSinceSaturday));
    return _fmtDate(saturday);
  }

  /// Format YYYY-MM for the study month of [instant].
  static String monthKey(DateTime instant) {
    final d = studyDate(instant);
    final m = d.month.toString().padLeft(2, '0');
    return '${d.year}-$m';
  }

  static String _fmtDate(DateTime d) {
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    return '${d.year}-$m-$day';
  }

  /// Lazy reset helper: returns [storedSeconds] if [storedKey] == [currentKey], else 0.
  static int lazyPeriodSeconds(int storedSeconds, String storedKey, String currentKey) {
    if (storedSeconds <= 0) return 0;
    return storedKey == currentKey ? storedSeconds : 0;
  }

  /// Returns effective streak days at [now]. Viewers see 0 if [lastStreakDayKey]
  /// is older than yesterday's study day.
  static int effectiveStreak(
    int storedStreak,
    String lastStreakDayKey,
    DateTime now,
  ) {
    if (storedStreak <= 0 || lastStreakDayKey.isEmpty) return 0;
    final today = dayKey(now);
    final yesterday = yesterdayDayKey(now);
    if (lastStreakDayKey == today || lastStreakDayKey == yesterday) {
      return storedStreak;
    }
    return 0;
  }

  /// Computes updated totals and streak when stopping a session at [now]
  /// with raw elapsed [rawSessionSeconds].
  static StopPeriodUpdate computeStopUpdate({
    required DateTime now,
    required int rawSessionSeconds,
    required int prevDaySeconds,
    required String prevDayKey,
    required int prevWeekSeconds,
    required String prevWeekKey,
    required int prevMonthSeconds,
    required String prevMonthKey,
    required int prevStreak,
    required String prevStreakDayKey,
    int minStreakSeconds = defaultMinStreakSeconds,
  }) {
    final dk = dayKey(now);
    final wk = weekKey(now);
    final mk = monthKey(now);
    final yk = yesterdayDayKey(now);

    final baseDay = lazyPeriodSeconds(prevDaySeconds, prevDayKey, dk);
    final baseWeek = lazyPeriodSeconds(prevWeekSeconds, prevWeekKey, wk);
    final baseMonth = lazyPeriodSeconds(prevMonthSeconds, prevMonthKey, mk);

    final cappedSession = rawSessionSeconds.clamp(0, maxSessionCreditSeconds);
    final remainingDailyRoom = (maxDailyCreditSeconds - baseDay).clamp(0, maxDailyCreditSeconds);
    final credited = cappedSession.clamp(0, remainingDailyRoom);

    final newDay = baseDay + credited;
    final newWeek = baseWeek + credited;
    final newMonth = baseMonth + credited;

    int newStreak = effectiveStreak(prevStreak, prevStreakDayKey, now);
    String newStreakDay = newStreak > 0 ? prevStreakDayKey : '';

    if (newDay >= minStreakSeconds && prevStreakDayKey != dk) {
      if (prevStreakDayKey == yk && prevStreak > 0) {
        newStreak = prevStreak + 1;
      } else {
        newStreak = 1;
      }
      newStreakDay = dk;
    }

    return StopPeriodUpdate(
      creditedSeconds: credited,
      daySeconds: newDay,
      dayKey: dk,
      weekSeconds: newWeek,
      weekKey: wk,
      monthSeconds: newMonth,
      monthKey: mk,
      streak: newStreak,
      lastStreakDayKey: newStreakDay,
    );
  }

  /// Deterministic cross-platform shard index for [uid] across [shardCount] shards.
  static int liveShardIndex(String uid, int shardCount) {
    if (shardCount <= 1) return 0;
    int hash = 2166136261;
    for (int i = 0; i < uid.length; i++) {
      hash ^= uid.codeUnitAt(i);
      hash = (hash * 16777619) & 0x7fffffff;
    }
    return hash % shardCount;
  }

  /// Formats [seconds] as `HH:MM:SS` for live ticking timers.
  static String formatHms(int seconds) {
    final s = seconds < 0 ? 0 : seconds;
    final h = s ~/ 3600;
    final m = (s % 3600) ~/ 60;
    final rem = s % 60;
    return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}:${rem.toString().padLeft(2, '0')}';
  }

  /// Formats [seconds] compactly as `Xh Ym` or `Ym` for leaderboards & stats.
  static String formatCompact(int seconds) {
    final s = seconds < 0 ? 0 : seconds;
    final h = s ~/ 3600;
    final m = (s % 3600) ~/ 60;
    if (h > 0) return '${h}h ${m}m';
    return '${m}m';
  }
}

class StopPeriodUpdate {
  final int creditedSeconds;
  final int daySeconds;
  final String dayKey;
  final int weekSeconds;
  final String weekKey;
  final int monthSeconds;
  final String monthKey;
  final int streak;
  final String lastStreakDayKey;

  const StopPeriodUpdate({
    required this.creditedSeconds,
    required this.daySeconds,
    required this.dayKey,
    required this.weekSeconds,
    required this.weekKey,
    required this.monthSeconds,
    required this.monthKey,
    required this.streak,
    required this.lastStreakDayKey,
  });
}
