import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/theme/app_colors.dart';
import '../../providers/user_profile_provider.dart';
import '../config/groups_remote_config.dart';
import '../models/study_group_models.dart';
import '../providers/groups_providers.dart';
import '../utils/study_clock.dart';
import 'groups_nav_button.dart';

/// Compact Study Groups summary card for Home Dashboard (Desktop & Mobile).
///
/// - Hidden completely when `GroupsRemoteConfig.instance.groupsEnabled == false`.
/// - Uses cached data (`myGroupsProvider` + `get()` snapshot) — NEVER attaches a live listener on Home.
/// - Empty state: "Join or create a group" CTA opening Study Groups layer/panel.
class HomeStudyGroupsCard extends ConsumerWidget {
  const HomeStudyGroupsCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!GroupsRemoteConfig.instance.groupsEnabled) {
      return const SizedBox.shrink();
    }

    final colors = AppColors.of(context);
    final profile = ref.watch(userProfileProvider);
    final groupsAsync = ref.watch(myGroupsProvider);
    final liveCachedAsync = ref.watch(cachedTopGroupLiveMembersProvider);
    final summaryAsync = ref.watch(personalStatsSummaryProvider);

    final groups = groupsAsync.valueOrNull ?? const <StudyGroup>[];
    final now = DateTime.now();

    void openInsightsGroups() {
      openStudyGroupsEntry(context, ref);
    }

    if (groups.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: colors.surfaceBorder),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isNarrow = constraints.maxWidth < 520;
            final headerRow = Row(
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
                        'Study Groups',
                        style: GoogleFonts.plusJakartaSans(
                          color: colors.textPrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Study alongside peers with live timers & daily leaderboards.',
                        style: GoogleFonts.plusJakartaSans(color: colors.textMuted, fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ],
            );

            final ctaButton = OutlinedButton(
              style: OutlinedButton.styleFrom(
                foregroundColor: colors.primary,
                side: BorderSide(color: colors.primary.withValues(alpha: 0.6)),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: openInsightsGroups,
              child: Text(
                'Join or create a group',
                style: GoogleFonts.plusJakartaSans(fontSize: 12, fontWeight: FontWeight.w700),
              ),
            );

            if (isNarrow) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  headerRow,
                  const SizedBox(height: 12),
                  Align(alignment: Alignment.centerRight, child: ctaButton),
                ],
              );
            }

            return Row(
              children: [
                Expanded(child: headerRow),
                const SizedBox(width: 12),
                ctaButton,
              ],
            );
          },
        ),
      );
    }

    final topGroup = groups.first;
    final members = liveCachedAsync.valueOrNull ?? const <LiveMemberState>[];
    final liveNow = members.where((m) => m.isCurrentlyLive(now)).toList();

    final ranked = List<LiveMemberState>.from(members)
      ..sort((a, b) => b.effectiveDaySeconds(now).compareTo(a.effectiveDaySeconds(now)));
    final myRankIdx = ranked.indexWhere((m) => m.uid == profile.uid);
    final myRankLabel = myRankIdx >= 0 ? '#${myRankIdx + 1}' : '—';

    final summary = summaryAsync.valueOrNull ?? const PersonalStatsSummary();
    final streak = StudyClock.effectiveStreak(summary.s, summary.ls, now);

    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: openInsightsGroups,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: colors.surfaceBorder),
        ),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 10,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.groups_rounded, color: colors.primary, size: 20),
                const SizedBox(width: 10),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        topGroup.name,
                        style: GoogleFonts.plusJakartaSans(
                          color: colors.textPrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        '${liveNow.length} studying now • ${topGroup.memberCount} members',
                        style: GoogleFonts.jetBrainsMono(
                          color: liveNow.isNotEmpty ? colors.secondary : colors.textMuted,
                          fontSize: 11,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (liveNow.isNotEmpty)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: liveNow.take(4).map((m) {
                  final ch = m.n.isNotEmpty ? m.n[0].toUpperCase() : 'S';
                  return Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: CircleAvatar(
                      radius: 13,
                      backgroundColor: colors.secondary.withValues(alpha: 0.2),
                      child: Text(
                        ch,
                        style: GoogleFonts.plusJakartaSans(
                          color: colors.secondary,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: colors.recessed,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: colors.surfaceBorder),
                  ),
                  child: Text(
                    'Rank $myRankLabel • ${streak}d streak',
                    style: GoogleFonts.jetBrainsMono(
                      color: colors.primary,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Icon(Icons.arrow_forward_rounded, color: colors.textMuted, size: 17),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
