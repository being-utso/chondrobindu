import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/theme/app_colors.dart';
import '../../providers/user_profile_provider.dart';
import '../../utils/safe_haptics.dart';
import '../config/groups_remote_config.dart';
import '../models/study_group_models.dart';
import '../providers/groups_providers.dart';
import '../utils/study_clock.dart';
import 'groups_mobile_sheet.dart';
import 'groups_nav_button.dart';

/// Full-width Study Groups Bento section for Home Dashboard (Desktop & Mobile).
///
/// - Hidden completely when `GroupsRemoteConfig.instance.groupsEnabled == false`.
/// - Uses cached `get()` snapshots (`resolvedMyGroupsProvider` + `cachedTopGroupsSnapshotsProvider`) —
///   NEVER attaches a live Firestore listener on Home.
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
    ref.watch(myGroupsProvider);
    final groups = ref.watch(resolvedMyGroupsProvider);
    final rawSnapshotsMap =
        ref.watch(cachedTopGroupsSnapshotsProvider).valueOrNull ?? const <String, List<LiveMemberState>>{};
    final fallbackTopMembers =
        ref.watch(cachedTopGroupLiveMembersProvider).valueOrNull ?? const <LiveMemberState>[];
    final snapshotsMap = <String, List<LiveMemberState>>{
      ...rawSnapshotsMap,
      if (groups.isNotEmpty &&
          (rawSnapshotsMap[groups.first.gid] == null ||
              rawSnapshotsMap[groups.first.gid]!.isEmpty) &&
          fallbackTopMembers.isNotEmpty)
        groups.first.gid: fallbackTopMembers,
    };
    final summaryAsync = ref.watch(personalStatsSummaryProvider);
    final now = DateTime.now();

    void openWorkspace([String? gid]) {
      SafeHaptics.selectionClick();
      if (gid != null) {
        ref.read(activeGroupIdProvider.notifier).state = gid;
      }
      final width = MediaQuery.of(context).size.width;
      if (width >= 900) {
        Navigator.of(context).pushNamed(gid != null ? '/groups/$gid' : '/groups');
      } else {
        GroupsMobileSheet.show(context);
      }
    }

    if (groups.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(14),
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
                        style: GoogleFonts.plusJakartaSans(
                          color: colors.textMuted,
                          fontSize: 12,
                        ),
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
              onPressed: () => openStudyGroupsEntry(context, ref),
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

    // Sort by most active (cached live peers > 0 first, then memberCount desc)
    final sorted = List<StudyGroup>.from(groups)
      ..sort((a, b) {
        final aLive = (snapshotsMap[a.gid] ?? const <LiveMemberState>[])
            .where((m) => m.isCurrentlyLive(now))
            .length;
        final bLive = (snapshotsMap[b.gid] ?? const <LiveMemberState>[])
            .where((m) => m.isCurrentlyLive(now))
            .length;
        if (aLive != bLive) return bLive.compareTo(aLive);
        return b.memberCount.compareTo(a.memberCount);
      });

    final displayed = sorted.take(3).toList();
    final extraCount = groups.length - displayed.length;
    final summary = summaryAsync.valueOrNull ?? const PersonalStatsSummary();
    final fallbackStreak = StudyClock.effectiveStreak(summary.s, summary.ls, now);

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
          // Section Header matching Home's Today's Agenda cadence
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        'Study Groups',
                        style: GoogleFonts.plusJakartaSans(
                          color: colors.textPrimary,
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.3,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: colors.recessed,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: colors.surfaceBorder),
                      ),
                      child: Text(
                        '${groups.length}',
                        style: GoogleFonts.jetBrainsMono(
                          color: colors.textMuted,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              InkWell(
                onTap: () => openWorkspace(),
                borderRadius: BorderRadius.circular(6),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                  child: Text(
                    'See all →',
                    style: GoogleFonts.plusJakartaSans(
                      color: colors.primary,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Multi-group Bento Grid (3-col on desktop, vertical stack on mobile)
          LayoutBuilder(
            builder: (context, constraints) {
              final isWide = constraints.maxWidth >= 720;
              if (isWide) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (int i = 0; i < displayed.length; i++) ...[
                      if (i > 0) const SizedBox(width: 12),
                      Expanded(
                        child: _GroupBentoTile(
                          group: displayed[i],
                          members: snapshotsMap[displayed[i].gid] ?? const [],
                          currentUid: profile.uid,
                          fallbackStreak: fallbackStreak,
                          now: now,
                          onTap: () => openWorkspace(displayed[i].gid),
                        ),
                      ),
                    ],
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (int i = 0; i < displayed.length; i++) ...[
                    if (i > 0) const SizedBox(height: 10),
                    _GroupBentoTile(
                      group: displayed[i],
                      members: snapshotsMap[displayed[i].gid] ?? const [],
                      currentUid: profile.uid,
                      fallbackStreak: fallbackStreak,
                      now: now,
                      onTap: () => openWorkspace(displayed[i].gid),
                    ),
                  ],
                ],
              );
            },
          ),

          if (extraCount > 0) ...[
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerRight,
              child: InkWell(
                onTap: () => openWorkspace(),
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: colors.recessed,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: colors.surfaceBorder),
                  ),
                  child: Text(
                    '+$extraCount more ${extraCount == 1 ? 'group' : 'groups'} · See all →',
                    style: GoogleFonts.plusJakartaSans(
                      color: colors.primary,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _GroupBentoTile extends StatelessWidget {
  final StudyGroup group;
  final List<LiveMemberState> members;
  final String currentUid;
  final int fallbackStreak;
  final DateTime now;
  final VoidCallback onTap;

  const _GroupBentoTile({
    required this.group,
    required this.members,
    required this.currentUid,
    required this.fallbackStreak,
    required this.now,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final liveCount = members.where((m) => m.isCurrentlyLive(now)).length;
    final ranked = List<LiveMemberState>.from(members)
      ..sort((a, b) => b.effectiveDaySeconds(now).compareTo(a.effectiveDaySeconds(now)));
    final myIdx = ranked.indexWhere((m) => m.uid == currentUid);
    final rankLabel = myIdx >= 0 ? '#${myIdx + 1}' : '—';
    final streak = myIdx >= 0
        ? StudyClock.effectiveStreak(ranked[myIdx].streak.s, ranked[myIdx].streak.ls, now)
        : fallbackStreak;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: colors.recessed,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: colors.surfaceBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: liveCount > 0 ? colors.secondary : colors.textMuted.withValues(alpha: 0.45),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      group.name,
                      style: GoogleFonts.plusJakartaSans(
                        color: colors.textPrimary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '$liveCount studying now · ${group.memberCount} ${group.memberCount == 1 ? 'member' : 'members'}',
                style: GoogleFonts.jetBrainsMono(
                  color: liveCount > 0 ? colors.secondary : colors.textMuted,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: colors.surface,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: colors.surfaceBorder),
                      ),
                      child: Text(
                        'Rank $rankLabel · ${streak}d streak',
                        style: GoogleFonts.jetBrainsMono(
                          color: colors.primary,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(Icons.arrow_forward_rounded, color: colors.textMuted, size: 15),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
