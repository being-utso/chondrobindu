import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/theme/app_colors.dart';
import '../../utils/safe_haptics.dart';
import '../models/study_group_models.dart';
import '../utils/study_clock.dart';

enum LeaderboardRange { day, week, month }

/// Group Leaderboard tab (`Day | Week | Month`) matching Stitch.
/// Adds live elapsed time client-side for currently studying members.
class GroupsLeaderboardTab extends StatefulWidget {
  final List<LiveMemberState> members;
  final String currentUid;
  final Set<String> blockedUids;
  final Map<String, GroupMember> membershipByUid;
  final int? maxRows;

  const GroupsLeaderboardTab({
    super.key,
    required this.members,
    required this.currentUid,
    this.blockedUids = const {},
    this.membershipByUid = const {},
    this.maxRows,
  });

  @override
  State<GroupsLeaderboardTab> createState() => _GroupsLeaderboardTabState();
}

class _GroupsLeaderboardTabState extends State<GroupsLeaderboardTab> {
  LeaderboardRange _range = LeaderboardRange.day;
  Timer? _ticker;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 5), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  int _secondsFor(LiveMemberState m) {
    switch (_range) {
      case LeaderboardRange.day:
        return m.effectiveDaySeconds(_now);
      case LeaderboardRange.week:
        return m.effectiveWeekSeconds(_now);
      case LeaderboardRange.month:
        return m.effectiveMonthSeconds(_now);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final visible = widget.members.where((m) => !widget.blockedUids.contains(m.uid)).toList();
    visible.sort((a, b) => _secondsFor(b).compareTo(_secondsFor(a)));
    final rows = widget.maxRows != null ? visible.take(widget.maxRows!).toList() : visible;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Day | Week | Month segmented pill
        Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: colors.recessed,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: colors.surfaceBorder),
          ),
          child: Row(
            children: [
              _rangeChip(colors, LeaderboardRange.day, 'Day'),
              _rangeChip(colors, LeaderboardRange.week, 'Week'),
              _rangeChip(colors, LeaderboardRange.month, 'Month'),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (rows.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 32),
            child: Center(
              child: Text(
                'No study time recorded yet for this period.',
                style: GoogleFonts.plusJakartaSans(color: colors.textMuted, fontSize: 13),
              ),
            ),
          )
        else
          ...List.generate(rows.length, (i) {
            final m = rows[i];
            final rank = i + 1;
            final isMe = m.uid == widget.currentUid;
            final isLive = m.isCurrentlyLive(_now);
            final secs = _secondsFor(m);
            final meta = widget.membershipByUid[m.uid];
            final showStreak = meta?.shareStreak ?? true;
            final streak = StudyClock.effectiveStreak(m.streak.s, m.streak.ls, _now);

            return Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              decoration: BoxDecoration(
                color: isMe ? colors.primary.withValues(alpha: 0.10) : colors.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isMe ? colors.primary.withValues(alpha: 0.5) : colors.surfaceBorder,
                ),
              ),
              child: Row(
                children: [
                  SizedBox(
                    width: 28,
                    child: Text(
                      rank.toString().padLeft(2, '0'),
                      style: GoogleFonts.jetBrainsMono(
                        color: rank <= 3 ? colors.secondary : colors.textMuted,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (isLive) ...[
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: colors.secondary,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: Text(
                      isMe ? '${m.n} (You)' : m.n,
                      style: GoogleFonts.plusJakartaSans(
                        color: colors.textPrimary,
                        fontSize: 13.5,
                        fontWeight: isMe ? FontWeight.w700 : FontWeight.w600,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (showStreak && streak > 0) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: colors.recessed,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.local_fire_department_rounded, size: 12, color: colors.secondary),
                          const SizedBox(width: 3),
                          Text(
                            '${streak}d',
                            style: GoogleFonts.jetBrainsMono(
                              color: colors.textMuted,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Text(
                    StudyClock.formatCompact(secs),
                    style: GoogleFonts.jetBrainsMono(
                      color: colors.primary,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            );
          }),
      ],
    );
  }

  Widget _rangeChip(ChondrobinduThemeColors colors, LeaderboardRange target, String label) {
    final active = _range == target;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          SafeHaptics.selectionClick();
          setState(() => _range = target);
        },
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 7),
          decoration: BoxDecoration(
            color: active ? colors.surface : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            border: active ? Border.all(color: colors.surfaceBorder, width: 0.8) : null,
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: GoogleFonts.plusJakartaSans(
              color: active ? colors.textPrimary : colors.textMuted,
              fontSize: 12,
              fontWeight: active ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}
