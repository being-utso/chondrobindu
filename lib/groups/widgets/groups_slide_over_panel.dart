import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/theme/app_colors.dart';
import '../../providers/user_profile_provider.dart';
import '../../utils/safe_haptics.dart';
import '../config/groups_remote_config.dart';
import '../models/study_group_models.dart';
import '../providers/groups_providers.dart';
import '../repositories/mock_groups_repository.dart';
import '../utils/study_clock.dart';
import 'create_join_group_dialogs.dart';
import 'groups_banners.dart';
import 'groups_empty_discover_view.dart';
import 'groups_leaderboard_tab.dart';
import 'groups_live_tab.dart';

/// Desktop (~400px) right-side slide-over Study Groups panel matching Stitch
/// `Groups - Slide-Over Panel over Timer`.
class GroupsSlideOverPanel extends ConsumerStatefulWidget {
  const GroupsSlideOverPanel({super.key});

  static Future<void> show(BuildContext context) async {
    if (!GroupsRemoteConfig.instance.groupsEnabled) return;
    final container = ProviderScope.containerOf(context, listen: false);
    if (container.read(groupsPanelOpenProvider)) return;
    container.read(groupsPanelOpenProvider.notifier).state = true;
    try {
      await showGeneralDialog<void>(
        context: context,
        barrierDismissible: true,
        barrierLabel: 'Close Study Groups',
        barrierColor: Colors.black.withValues(alpha: 0.45),
        transitionDuration: const Duration(milliseconds: 220),
        pageBuilder: (dialogCtx, anim, secondaryAnim) => const Align(
          alignment: Alignment.centerRight,
          child: GroupsSlideOverPanel(),
        ),
        transitionBuilder: (dialogCtx, anim, secondaryAnim, child) {
          final reduced = MediaQuery.disableAnimationsOf(dialogCtx);
          if (reduced) return child;
          final offset = Tween<Offset>(
            begin: const Offset(1, 0),
            end: Offset.zero,
          ).animate(CurvedAnimation(parent: anim, curve: Curves.easeOutCubic));
          return SlideTransition(position: offset, child: child);
        },
      );
    } finally {
      container.read(groupsPanelOpenProvider.notifier).state = false;
    }
  }

  @override
  ConsumerState<GroupsSlideOverPanel> createState() => _GroupsSlideOverPanelState();
}

class _GroupsSlideOverPanelState extends ConsumerState<GroupsSlideOverPanel> {
  List<DirectoryGroupItem> _directory = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadDirectory();
      _consumePendingInvite();
    });
  }

  Future<void> _loadDirectory() async {
    final profile = ref.read(userProfileProvider);
    final trackTag = profile.isUniversityStudent ? 'university' : 'hsc';
    try {
      final list = await ref.read(groupsRepositoryProvider).browsePublicDirectory(trackTag: trackTag);
      if (mounted) setState(() => _directory = list);
    } catch (_) {}
  }

  Future<void> _consumePendingInvite() async {
    final code = ref.read(pendingGroupInviteCodeProvider);
    if (code != null && code.isNotEmpty && mounted) {
      ref.read(pendingGroupInviteCodeProvider.notifier).state = null;
      await showDialog<void>(
        context: context,
        builder: (_) => JoinGroupByCodeDialog(initialCode: code),
      );
    }
  }

  void _openFullView({String? gid}) {
    SafeHaptics.selectionClick();
    Navigator.of(context).pop();
    Navigator.of(context).pushNamed(gid != null ? '/groups/$gid' : '/groups');
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final profile = ref.watch(userProfileProvider);
    final groupsAsync = ref.watch(myGroupsProvider);
    final mode = ref.watch(mockGroupsModeProvider);
    final isOffline = ref.watch(groupsOfflineProvider) || mode == MockGroupsMode.offline;
    final isLimited =
        GroupsRemoteConfig.instance.isCircuitBreakerTripped || mode == MockGroupsMode.limited;
    final blocked = ref.watch(blockedGroupUserIdsProvider);
    final summary = ref.watch(personalStatsSummaryProvider).valueOrNull ?? const PersonalStatsSummary();
    final panelWidth = MediaQuery.of(context).size.width.clamp(340.0, 408.0);

    final groups = ref.watch(resolvedMyGroupsProvider);
    String? activeGid = ref.watch(activeGroupIdProvider);
    if (groups.isNotEmpty && (activeGid == null || !groups.any((g) => g.gid == activeGid))) {
      activeGid = groups.first.gid;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) ref.read(activeGroupIdProvider.notifier).state = activeGid;
      });
    }

    final liveAsync = activeGid != null
        ? ref.watch(activeGroupLiveMembersProvider(activeGid))
        : const AsyncValue<List<LiveMemberState>>.data([]);
    final liveMembers = liveAsync.valueOrNull ?? const <LiveMemberState>[];
    final now = DateTime.now();
    final liveCount = liveMembers.where((m) => m.isCurrentlyLive(now)).length;

    return Material(
      color: Colors.transparent,
      child: Container(
        width: panelWidth,
        height: double.infinity,
        decoration: BoxDecoration(
          color: colors.background,
          border: Border(left: BorderSide(color: colors.surfaceBorder, width: 1)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.35),
              blurRadius: 28,
              offset: const Offset(-6, 0),
            ),
          ],
        ),
        child: SafeArea(
          child: Column(
            children: [
              // Header
              Container(
                padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
                decoration: BoxDecoration(
                  color: colors.surface,
                  border: Border(bottom: BorderSide(color: colors.surfaceBorder, width: 1)),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: liveCount > 0 ? colors.secondary : colors.textMuted,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        groups.isEmpty
                            ? 'STUDY GROUPS'
                            : 'STUDY GROUPS • $liveCount LIVE',
                        style: GoogleFonts.jetBrainsMono(
                          color: colors.textPrimary,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.8,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    TextButton(
                      onPressed: () => _openFullView(gid: activeGid),
                      child: Text(
                        'Open full view',
                        style: GoogleFonts.plusJakartaSans(
                          color: colors.primary,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: Icon(Icons.close_rounded, color: colors.textMuted, size: 19),
                      tooltip: 'Close',
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ),

              // Body
              Expanded(
                child: (groupsAsync.isLoading && !groupsAsync.hasValue && groups.isEmpty)
                    ? const SingleChildScrollView(
                        padding: EdgeInsets.all(16),
                        child: GroupsLoadingSkeleton(count: 4),
                      )
                    : ListView(
                        padding: const EdgeInsets.all(16),
                        children: [
                          if (isLimited) ...[
                            const GroupsLimitedBanner(),
                            const SizedBox(height: 12),
                          ] else if (isOffline) ...[
                            const GroupsOfflineBanner(),
                            const SizedBox(height: 12),
                          ],
                          if (groups.isEmpty)
                            GroupsEmptyDiscoverView(
                              directory: _directory,
                              onCreateGroup: () => showDialog<void>(
                                context: context,
                                builder: (_) => const CreateGroupDialog(),
                              ),
                              onJoinWithCode: () => showDialog<void>(
                                context: context,
                                builder: (_) => const JoinGroupByCodeDialog(),
                              ),
                              onJoinPublic: (item) async {
                                final joined = await ref.read(groupsRepositoryProvider).joinByGroupId(
                                      uid: profile.uid,
                                      displayName: profile.displayName,
                                      gid: item.gid,
                                      currentGroupIds: profile.groupIds,
                                    );
                                applyOptimisticGroupAdded(ref, joined);
                                ref.read(userProfileProvider.notifier).addGroupId(joined.gid);
                                ref.read(activeGroupIdProvider.notifier).state = joined.gid;
                              },
                            )
                          else ...[
                            // Group Switcher Chips
                            SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                children: [
                                  ...groups.map((g) {
                                    final selected = g.gid == activeGid;
                                    return Padding(
                                      padding: const EdgeInsets.only(right: 8),
                                      child: ChoiceChip(
                                        label: Text(
                                          g.name,
                                          style: GoogleFonts.plusJakartaSans(
                                            fontSize: 12,
                                            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                                            color: selected ? colors.background : colors.textPrimary,
                                          ),
                                        ),
                                        selected: selected,
                                        selectedColor: colors.primary,
                                        backgroundColor: colors.surface,
                                        side: BorderSide(
                                          color: selected ? colors.primary : colors.surfaceBorder,
                                        ),
                                        onSelected: (_) {
                                          SafeHaptics.selectionClick();
                                          ref.read(activeGroupIdProvider.notifier).state = g.gid;
                                        },
                                      ),
                                    );
                                  }),
                                  ActionChip(
                                    label: Text(
                                      '+',
                                      style: GoogleFonts.jetBrainsMono(
                                        color: colors.primary,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    backgroundColor: colors.recessed,
                                    side: BorderSide(color: colors.surfaceBorder),
                                    onPressed: () => showDialog<void>(
                                      context: context,
                                      builder: (_) => const CreateGroupDialog(),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 14),

                            // YOUR TODAY
                            _buildYourToday(colors, liveMembers, profile.uid, summary, now),
                            const SizedBox(height: 16),

                            // STUDYING NOW
                            GroupsLiveTab(
                              members: liveMembers,
                              currentUid: profile.uid,
                              blockedUids: blocked,
                            ),
                            const SizedBox(height: 18),

                            // LEADERBOARD · TOP 5
                            Text(
                              'LEADERBOARD · TOP 5',
                              style: GoogleFonts.jetBrainsMono(
                                color: colors.textMuted,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.9,
                              ),
                            ),
                            const SizedBox(height: 10),
                            GroupsLeaderboardTab(
                              members: liveMembers,
                              currentUid: profile.uid,
                              blockedUids: blocked,
                              maxRows: 5,
                            ),
                          ],
                        ],
                      ),
              ),

              // Footer CTA
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: colors.surface,
                  border: Border(top: BorderSide(color: colors.surfaceBorder)),
                ),
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: colors.primary,
                    side: BorderSide(color: colors.surfaceBorder),
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: () => _openFullView(gid: activeGid),
                  icon: const Icon(Icons.arrow_forward_rounded, size: 16),
                  label: Text(
                    'Open full view',
                    style: GoogleFonts.plusJakartaSans(fontSize: 13, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildYourToday(
    ChondrobinduThemeColors colors,
    List<LiveMemberState> members,
    String uid,
    PersonalStatsSummary summary,
    DateTime now,
  ) {
    final ranked = List<LiveMemberState>.from(members)
      ..sort((a, b) => b.effectiveDaySeconds(now).compareTo(a.effectiveDaySeconds(now)));
    final idx = ranked.indexWhere((m) => m.uid == uid);
    final rankLabel = idx >= 0 ? '#${idx + 1} of ${ranked.length}' : '—';
    final todaySec = StudyClock.lazyPeriodSeconds(summary.d, summary.dk, StudyClock.dayKey(now));
    final streak = StudyClock.effectiveStreak(summary.s, summary.ls, now);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.surfaceBorder),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'YOUR TODAY',
                  style: GoogleFonts.jetBrainsMono(
                    color: colors.textMuted,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                  ),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 10,
                  children: [
                    Text(
                      rankLabel,
                      style: GoogleFonts.jetBrainsMono(
                        color: colors.primary,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      StudyClock.formatCompact(todaySec),
                      style: GoogleFonts.jetBrainsMono(
                        color: colors.textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Text(
            '$streak-day streak active',
            style: GoogleFonts.jetBrainsMono(
              color: colors.secondary,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
