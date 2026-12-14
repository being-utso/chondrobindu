import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/theme/app_colors.dart';
import '../../providers/user_profile_provider.dart';
import '../../utils/safe_haptics.dart';
import '../models/study_group_models.dart';
import '../providers/groups_providers.dart';
import '../utils/study_clock.dart';
import 'groups_banners.dart';
import 'groups_nav_button.dart';

enum _InsightsGroupPeriod { day, week, month }

/// Embedded Study Groups analytics & leaderboard tab inside [InsightsScreen].
///
/// - Uses cached `get()` snapshots by default (`insightsGroupSnapshotProvider`).
/// - Attaches a live listener (`activeGroupLiveMembersProvider`) ONLY if the user
///   explicitly toggles `Live` ON while viewing this tab, detaching immediately on unmount/tab switch.
class InsightsGroupsTab extends ConsumerStatefulWidget {
  final bool isDesktop;

  const InsightsGroupsTab({
    super.key,
    required this.isDesktop,
  });

  @override
  ConsumerState<InsightsGroupsTab> createState() => _InsightsGroupsTabState();
}

class _InsightsGroupsTabState extends ConsumerState<InsightsGroupsTab> {
  _InsightsGroupPeriod _period = _InsightsGroupPeriod.day;
  bool _liveSyncEnabled = false;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final profile = ref.watch(userProfileProvider);
    final groupsAsync = ref.watch(myGroupsProvider);
    final groups = ref.watch(resolvedMyGroupsProvider);
    final summary =
        ref.watch(personalStatsSummaryProvider).valueOrNull ?? const PersonalStatsSummary();
    final now = DateTime.now();

    if (groupsAsync.isLoading && !groupsAsync.hasValue && groups.isEmpty) {
      return const GroupsLoadingSkeleton(count: 4);
    }

    if (groups.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: colors.surfaceBorder),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: colors.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(Icons.groups_rounded, color: colors.primary, size: 22),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Study Groups Analytics',
                        style: GoogleFonts.plusJakartaSans(
                          color: colors.textPrimary,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Join or create a study group to track your peer rank, daily standings, and group streaks.',
                        style: GoogleFonts.plusJakartaSans(
                          color: colors.textMuted,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: colors.primary,
                side: BorderSide(color: colors.primary.withValues(alpha: 0.6)),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: () {
                if (widget.isDesktop) {
                  Navigator.of(context).pushNamed('/groups');
                } else {
                  openStudyGroupsEntry(context, ref);
                }
              },
              icon: const Icon(Icons.arrow_forward_rounded, size: 16),
              label: Text(
                'Open Study Groups',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      );
    }

    String? selectedGid = ref.watch(activeGroupIdProvider);
    if (selectedGid == null || !groups.any((g) => g.gid == selectedGid)) {
      selectedGid = groups.first.gid;
    }
    final activeGroup = groups.firstWhere(
      (g) => g.gid == selectedGid,
      orElse: () => groups.first,
    );

    final membersAsync = _liveSyncEnabled
        ? ref.watch(activeGroupLiveMembersProvider(activeGroup.gid))
        : ref.watch(insightsGroupSnapshotProvider(activeGroup.gid));
    final members = membersAsync.valueOrNull ?? const <LiveMemberState>[];

    int secondsForMember(LiveMemberState m) {
      switch (_period) {
        case _InsightsGroupPeriod.day:
          return m.effectiveDaySeconds(now);
        case _InsightsGroupPeriod.week:
          return m.effectiveWeekSeconds(now);
        case _InsightsGroupPeriod.month:
          return m.effectiveMonthSeconds(now);
      }
    }

    final ranked = List<LiveMemberState>.from(members)
      ..sort((a, b) => secondsForMember(b).compareTo(secondsForMember(a)));
    final myIdx = ranked.indexWhere((m) => m.uid == profile.uid);
    final myRankLabel = myIdx >= 0 ? '#${myIdx + 1}' : '—';
    final mySeconds = myIdx >= 0 ? secondsForMember(ranked[myIdx]) : 0;
    final myStreak = myIdx >= 0
        ? StudyClock.effectiveStreak(ranked[myIdx].streak.s, ranked[myIdx].streak.ls, now)
        : StudyClock.effectiveStreak(summary.s, summary.ls, now);
    final activePeers = members.where((m) => m.isCurrentlyLive(now)).length;
    final topSeconds = ranked.isNotEmpty ? secondsForMember(ranked.first) : 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Top Controls Row: Group Dropdown + Period Switcher + Open Study Hall CTA
        _buildControlsBar(colors, groups, activeGroup),
        const SizedBox(height: 16),

        // KPI Bento Row
        _buildKpiRow(
          colors: colors,
          rankLabel: myRankLabel,
          totalMembers: ranked.isNotEmpty ? ranked.length : activeGroup.memberCount,
          mySeconds: mySeconds,
          streakDays: myStreak,
          activePeers: activePeers,
        ),
        const SizedBox(height: 16),

        // Leaderboard / Group Standings Bento Card
        _buildStandingsCard(
          colors: colors,
          group: activeGroup,
          ranked: ranked,
          isLoading: membersAsync.isLoading && !membersAsync.hasValue,
          hasError: membersAsync.hasError && !membersAsync.hasValue,
          onRetry: () {
            if (_liveSyncEnabled) {
              ref.invalidate(activeGroupLiveMembersProvider(activeGroup.gid));
            } else {
              ref.invalidate(insightsGroupSnapshotProvider(activeGroup.gid));
            }
          },
          currentUid: profile.uid,
          now: now,
          topSeconds: topSeconds,
          secondsForMember: secondsForMember,
        ),
      ],
    );
  }

  Widget _buildControlsBar(
    ChondrobinduThemeColors colors,
    List<StudyGroup> groups,
    StudyGroup activeGroup,
  ) {
    final groupDropdown = Container(
      height: 38,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: colors.surfaceBorder),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: activeGroup.gid,
          dropdownColor: colors.surface,
          icon: Icon(Icons.keyboard_arrow_down_rounded, color: colors.textMuted, size: 18),
          style: GoogleFonts.plusJakartaSans(
            color: colors.textPrimary,
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
          items: groups.map((g) {
            return DropdownMenuItem<String>(
              value: g.gid,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 200),
                child: Text(
                  g.name,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            );
          }).toList(),
          onChanged: (gid) {
            if (gid == null) return;
            SafeHaptics.selectionClick();
            ref.read(activeGroupIdProvider.notifier).state = gid;
          },
        ),
      ),
    );

    final periodTabs = Container(
      height: 38,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: colors.recessed,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: colors.surfaceBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          (_InsightsGroupPeriod.day, 'Day'),
          (_InsightsGroupPeriod.week, 'Week'),
          (_InsightsGroupPeriod.month, 'Month'),
        ].map((item) {
          final active = _period == item.$1;
          return InkWell(
            onTap: () {
              SafeHaptics.selectionClick();
              setState(() => _period = item.$1);
            },
            borderRadius: BorderRadius.circular(6),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: active ? colors.primary : Colors.transparent,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                item.$2,
                style: GoogleFonts.plusJakartaSans(
                  color: active
                      ? (Theme.of(context).brightness == Brightness.dark
                          ? const Color(0xFF171C24)
                          : Colors.white)
                      : colors.textMuted,
                  fontSize: 12,
                  fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );

    final liveChip = InkWell(
      onTap: () {
        SafeHaptics.selectionClick();
        setState(() => _liveSyncEnabled = !_liveSyncEnabled);
      },
      borderRadius: BorderRadius.circular(8),
      child: Container(
        height: 38,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: _liveSyncEnabled
              ? colors.secondary.withValues(alpha: 0.14)
              : colors.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: _liveSyncEnabled
                ? colors.secondary.withValues(alpha: 0.5)
                : colors.surfaceBorder,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: _liveSyncEnabled ? colors.secondary : colors.textMuted,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              _liveSyncEnabled ? 'Live On' : 'Cached',
              style: GoogleFonts.jetBrainsMono(
                color: _liveSyncEnabled ? colors.secondary : colors.textMuted,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );

    final openStudyHallBtn = OutlinedButton.icon(
      style: OutlinedButton.styleFrom(
        foregroundColor: colors.primary,
        side: BorderSide(color: colors.primary.withValues(alpha: 0.55)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        minimumSize: const Size(0, 38),
        padding: const EdgeInsets.symmetric(horizontal: 14),
      ),
      onPressed: () {
        SafeHaptics.selectionClick();
        ref.read(activeGroupIdProvider.notifier).state = activeGroup.gid;
        if (widget.isDesktop) {
          Navigator.of(context).pushNamed('/groups/${activeGroup.gid}');
        } else {
          openStudyGroupsEntry(context, ref);
        }
      },
      icon: const Icon(Icons.open_in_new_rounded, size: 15),
      label: Text(
        'Open Study Hall →',
        style: GoogleFonts.plusJakartaSans(
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
        ),
      ),
    );

    if (!widget.isDesktop) {
      return Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          groupDropdown,
          periodTabs,
          liveChip,
          openStudyHallBtn,
        ],
      );
    }

    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      runSpacing: 10,
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            groupDropdown,
            periodTabs,
            liveChip,
          ],
        ),
        openStudyHallBtn,
      ],
    );
  }

  Widget _buildKpiRow({
    required ChondrobinduThemeColors colors,
    required String rankLabel,
    required int totalMembers,
    required int mySeconds,
    required int streakDays,
    required int activePeers,
  }) {
    final cards = [
      _kpiCard(
        colors: colors,
        label: 'YOUR RANK',
        value: rankLabel,
        subtitle: 'of $totalMembers members',
        accent: colors.primary,
      ),
      _kpiCard(
        colors: colors,
        label: 'GROUP STUDY TIME',
        value: _formatDuration(mySeconds),
        subtitle: _periodLabel(),
        accent: colors.textPrimary,
      ),
      _kpiCard(
        colors: colors,
        label: 'GROUP STREAK',
        value: '${streakDays}d',
        subtitle: streakDays > 0 ? 'Active streak' : 'Log 20m to start',
        accent: colors.primary,
      ),
      _kpiCard(
        colors: colors,
        label: 'PEERS ACTIVE',
        value: '$activePeers',
        subtitle: activePeers > 0 ? 'Studying right now' : 'Cached snapshot',
        accent: activePeers > 0 ? colors.secondary : colors.textMuted,
      ),
    ];

    if (!widget.isDesktop) {
      return Column(
        children: [
          Row(
            children: [
              Expanded(child: cards[0]),
              const SizedBox(width: 10),
              Expanded(child: cards[1]),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(child: cards[2]),
              const SizedBox(width: 10),
              Expanded(child: cards[3]),
            ],
          ),
        ],
      );
    }

    return Row(
      children: [
        Expanded(child: cards[0]),
        const SizedBox(width: 16),
        Expanded(child: cards[1]),
        const SizedBox(width: 16),
        Expanded(child: cards[2]),
        const SizedBox(width: 16),
        Expanded(child: cards[3]),
      ],
    );
  }

  Widget _kpiCard({
    required ChondrobinduThemeColors colors,
    required String label,
    required String value,
    required String subtitle,
    required Color accent,
  }) {
    return Container(
      height: 118,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.surfaceBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: GoogleFonts.jetBrainsMono(
              color: colors.textMuted,
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.7,
            ),
            overflow: TextOverflow.ellipsis,
          ),
          Text(
            value,
            style: GoogleFonts.jetBrainsMono(
              color: accent,
              fontSize: 24,
              fontWeight: FontWeight.w700,
            ),
            overflow: TextOverflow.ellipsis,
          ),
          Text(
            subtitle,
            style: GoogleFonts.plusJakartaSans(
              color: colors.textMuted,
              fontSize: 11.5,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _buildStandingsCard({
    required ChondrobinduThemeColors colors,
    required StudyGroup group,
    required List<LiveMemberState> ranked,
    required bool isLoading,
    required bool hasError,
    required VoidCallback onRetry,
    required String currentUid,
    required DateTime now,
    required int topSeconds,
    required int Function(LiveMemberState) secondsForMember,
  }) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.surfaceBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Group Standings • ${group.name}',
                      style: GoogleFonts.plusJakartaSans(
                        color: colors.textPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${_periodLabel()} leaderboard (${ranked.length} ranked)',
                      style: GoogleFonts.plusJakartaSans(
                        color: colors.textMuted,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Refresh snapshot',
                icon: Icon(Icons.refresh_rounded, color: colors.textMuted, size: 19),
                onPressed: () {
                  ref.invalidate(insightsGroupSnapshotProvider(group.gid));
                },
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (isLoading)
            const GroupsLoadingSkeleton(count: 4)
          else if (hasError)
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: colors.recessed,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: colors.surfaceBorder),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Could not load standings. Check your connection and try again.',
                      style: GoogleFonts.plusJakartaSans(
                        color: colors.textMuted,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  OutlinedButton(
                    onPressed: onRetry,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: colors.primary,
                      side: BorderSide(color: colors.primary.withValues(alpha: 0.5)),
                    ),
                    child: Text(
                      'Retry',
                      style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            )
          else if (ranked.isEmpty)
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: colors.recessed,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: colors.surfaceBorder),
              ),
              child: Text(
                'No study time logged in this group for ${_periodLabel().toLowerCase()} yet.',
                style: GoogleFonts.plusJakartaSans(
                  color: colors.textMuted,
                  fontSize: 13,
                ),
              ),
            )
          else
            ...List.generate(ranked.length, (i) {
              final m = ranked[i];
              final sec = secondsForMember(m);
              final isMe = m.uid == currentUid;
              final isLive = m.isCurrentlyLive(now);
              final streak = StudyClock.effectiveStreak(m.streak.s, m.streak.ls, now);
              final ratio = topSeconds <= 0
                  ? 0.0
                  : (sec / topSeconds).clamp(0.0, 1.0);

              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: isMe
                      ? colors.primary.withValues(alpha: 0.08)
                      : colors.recessed,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: isMe
                        ? colors.primary.withValues(alpha: 0.45)
                        : colors.surfaceBorder,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        SizedBox(
                          width: 32,
                          child: Text(
                            '#${i + 1}',
                            style: GoogleFonts.jetBrainsMono(
                              color: i < 3 ? colors.secondary : colors.textMuted,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        CircleAvatar(
                          radius: 14,
                          backgroundColor: isLive
                              ? colors.secondary.withValues(alpha: 0.2)
                              : colors.surface,
                          child: Text(
                            m.n.isNotEmpty ? m.n[0].toUpperCase() : 'S',
                            style: GoogleFonts.plusJakartaSans(
                              color: isLive ? colors.secondary : colors.primary,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Row(
                            children: [
                              Flexible(
                                child: Text(
                                  m.n,
                                  style: GoogleFonts.plusJakartaSans(
                                    color: colors.textPrimary,
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (isMe) ...[
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: colors.primary.withValues(alpha: 0.16),
                                    borderRadius: BorderRadius.circular(5),
                                  ),
                                  child: Text(
                                    'YOU',
                                    style: GoogleFonts.jetBrainsMono(
                                      color: colors.primary,
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                              if (isLive) ...[
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: colors.secondary.withValues(alpha: 0.16),
                                    borderRadius: BorderRadius.circular(5),
                                  ),
                                  child: Text(
                                    m.presence.sub.isNotEmpty
                                        ? m.presence.sub
                                        : 'LIVE',
                                    style: GoogleFonts.jetBrainsMono(
                                      color: colors.secondary,
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        if (streak > 0) ...[
                          Text(
                            '${streak}d',
                            style: GoogleFonts.jetBrainsMono(
                              color: colors.textMuted,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(width: 10),
                        ],
                        Text(
                          _formatDuration(sec),
                          style: GoogleFonts.jetBrainsMono(
                            color: colors.textPrimary,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: ratio,
                        minHeight: 4,
                        backgroundColor: colors.surface,
                        valueColor: AlwaysStoppedAnimation<Color>(
                          isLive ? colors.secondary : colors.primary,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }

  String _periodLabel() {
    switch (_period) {
      case _InsightsGroupPeriod.day:
        return 'Today';
      case _InsightsGroupPeriod.week:
        return 'This Week';
      case _InsightsGroupPeriod.month:
        return 'This Month';
    }
  }

  String _formatDuration(int totalSeconds) {
    final safe = totalSeconds < 0 ? 0 : totalSeconds;
    final h = safe ~/ 3600;
    final m = (safe % 3600) ~/ 60;
    if (h > 0) return '${h}h ${m}m';
    return '${m}m';
  }
}
