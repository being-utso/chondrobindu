import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/theme/app_colors.dart';
import '../config/groups_remote_config.dart';
import '../models/study_group_models.dart';
import '../providers/groups_providers.dart';
import '../utils/study_clock.dart';
import 'create_join_group_dialogs.dart';
import 'group_detail_view.dart';

/// Groups Workspace:
/// - Desktop (>= 860px): Master-detail split (group list on left, active [GroupDetailView] on right).
/// - Mobile (< 860px): Group list -> taps push a dedicated [GroupDetailView] page.
/// - Attaches live Firestore listener ONLY to the currently visible group while active.
class GroupsHomeScreen extends ConsumerStatefulWidget {
  final bool embedded;
  final bool isTabVisible;

  const GroupsHomeScreen({
    super.key,
    this.embedded = false,
    this.isTabVisible = true,
  });

  @override
  ConsumerState<GroupsHomeScreen> createState() => _GroupsHomeScreenState();
}

class _GroupsHomeScreenState extends ConsumerState<GroupsHomeScreen> {
  StudyGroup? _selectedDesktopGroup;

  String _formatHoursMinutes(int seconds) {
    final m = (seconds / 60).floor();
    final h = m ~/ 60;
    final rem = m % 60;
    if (h > 0) return '${h}h ${rem}m';
    return '${rem}m';
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final isGroupsTabActive = widget.isTabVisible;
    final groupsAsync = ref.watch(myGroupsProvider);
    final summaryAsync = ref.watch(personalStatsSummaryProvider);
    final pendingCode = ref.watch(pendingGroupInviteCodeProvider);
    final now = DateTime.now();

    if (pendingCode != null && pendingCode.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        ref.read(pendingGroupInviteCodeProvider.notifier).state = null;
        if (!mounted) return;
        final joined = await JoinGroupByCodeDialog.show(context, initialCode: pendingCode);
        if (joined != null && mounted) {
          setState(() => _selectedDesktopGroup = joined);
        }
      });
    }

    if (!GroupsRemoteConfig.instance.groupsEnabled) {
      return Scaffold(
        backgroundColor: colors.background,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.groups_rounded, size: 48, color: colors.textMuted),
                const SizedBox(height: 12),
                Text(
                  'Study Groups (Preview)',
                  style: GoogleFonts.plusJakartaSans(
                    color: colors.textPrimary,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Study Groups are currently gated by Remote Config.',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.plusJakartaSans(color: colors.textMuted, fontSize: 13),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final summary = summaryAsync.valueOrNull ?? const PersonalStatsSummary();
    final todaySec = StudyClock.lazyPeriodSeconds(summary.d, summary.dk, StudyClock.dayKey(now));
    final streak = StudyClock.effectiveStreak(summary.s, summary.ls, now);

    return Scaffold(
      backgroundColor: colors.background,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final isDesktop = constraints.maxWidth >= 860;
          final groups = groupsAsync.valueOrNull ?? const <StudyGroup>[];

          if (isDesktop && _selectedDesktopGroup == null && groups.isNotEmpty) {
            _selectedDesktopGroup = groups.first;
          }
          if (_selectedDesktopGroup != null &&
              !groups.any((g) => g.gid == _selectedDesktopGroup!.gid)) {
            _selectedDesktopGroup = groups.isNotEmpty ? groups.first : null;
          }

          final sidebar = _buildGroupsSidebar(
            context: context,
            colors: colors,
            groupsAsync: groupsAsync,
            todaySec: todaySec,
            streak: streak,
            isDesktop: isDesktop,
          );

          if (!isDesktop) {
            return sidebar;
          }

          return Row(
            children: [
              SizedBox(
                width: 330,
                child: Container(
                  decoration: BoxDecoration(
                    border: Border(right: BorderSide(color: colors.surfaceBorder)),
                  ),
                  child: sidebar,
                ),
              ),
              Expanded(
                child: _selectedDesktopGroup == null
                    ? Center(
                        child: Text(
                          'Select or join a Study Group to view live study rooms.',
                          style: GoogleFonts.plusJakartaSans(color: colors.textMuted),
                        ),
                      )
                    : GroupDetailView(
                        key: ValueKey(_selectedDesktopGroup!.gid),
                        group: _selectedDesktopGroup!,
                        isVisible: isGroupsTabActive,
                        onLeftGroup: () => setState(() => _selectedDesktopGroup = null),
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildGroupsSidebar({
    required BuildContext context,
    required ChondrobinduThemeColors colors,
    required AsyncValue<List<StudyGroup>> groupsAsync,
    required int todaySec,
    required int streak,
    required bool isDesktop,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Header: Today total + streak + Debug Quota Pill
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: colors.surface,
            border: Border(bottom: BorderSide(color: colors.surfaceBorder)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      'Study Groups',
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.plusJakartaSans(
                        color: colors.textPrimary,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (kDebugMode)
                    ValueListenableBuilder<int>(
                      valueListenable: GroupsRemoteConfig.instance.debugReadCount,
                      builder: (_, reads, __) => ValueListenableBuilder<int>(
                        valueListenable: GroupsRemoteConfig.instance.debugWriteCount,
                        builder: (_, writes, __) => Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: colors.recessed,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: colors.surfaceBorder),
                          ),
                          child: Text(
                            'R:$reads W:$writes',
                            style: GoogleFonts.jetBrainsMono(
                              color: colors.textMuted,
                              fontSize: 10.5,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(Icons.timer_outlined, size: 15, color: colors.primary),
                  const SizedBox(width: 5),
                  Text(
                    'Today: ${_formatHoursMinutes(todaySec)}',
                    style: GoogleFonts.jetBrainsMono(
                      color: colors.primary,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Icon(Icons.local_fire_department_rounded, size: 15, color: colors.secondary),
                  const SizedBox(width: 4),
                  Text(
                    '${streak}d streak',
                    style: GoogleFonts.jetBrainsMono(
                      color: colors.secondary,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              if (GroupsRemoteConfig.instance.isCircuitBreakerTripped) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: AppColors.errorContainer,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'Read-only cached mode active (quota guard).',
                    style: GoogleFonts.plusJakartaSans(color: AppColors.error, fontSize: 11.5),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: colors.primary,
                        foregroundColor: colors.background,
                        padding: const EdgeInsets.symmetric(vertical: 10),
                      ),
                      onPressed: () async {
                        final created = await CreateGroupDialog.show(context);
                        if (created != null && mounted && isDesktop) {
                          setState(() => _selectedDesktopGroup = created);
                        }
                      },
                      icon: const Icon(Icons.add_rounded, size: 17),
                      label: Text('Create', style: GoogleFonts.plusJakartaSans(fontSize: 12.5, fontWeight: FontWeight.w700)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: colors.secondary,
                        side: BorderSide(color: colors.secondary.withValues(alpha: 0.6)),
                        padding: const EdgeInsets.symmetric(vertical: 10),
                      ),
                      onPressed: () async {
                        final joined = await JoinGroupByCodeDialog.show(context);
                        if (joined != null && mounted && isDesktop) {
                          setState(() => _selectedDesktopGroup = joined);
                        }
                      },
                      icon: const Icon(Icons.vpn_key_rounded, size: 15),
                      label: Text('Join Code', style: GoogleFonts.plusJakartaSans(fontSize: 12.5, fontWeight: FontWeight.w700)),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: colors.primary,
                  side: BorderSide(color: colors.surfaceBorder),
                  padding: const EdgeInsets.symmetric(vertical: 9),
                ),
                onPressed: () async {
                  final joined = await DiscoverPublicGroupsDialog.show(context);
                  if (joined != null && mounted && isDesktop) {
                    setState(() => _selectedDesktopGroup = joined);
                  }
                },
                icon: const Icon(Icons.explore_outlined, size: 16),
                label: Text('Discover Public Groups', style: GoogleFonts.plusJakartaSans(fontSize: 12, fontWeight: FontWeight.w600)),
              ),
            ],
          ),
        ),

        // Group List
        Expanded(
          child: groupsAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (err, _) => Center(
              child: Text('Error loading groups: $err', style: TextStyle(color: colors.textMuted)),
            ),
            data: (groups) {
              if (groups.isEmpty) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'No study groups yet.\nCreate a room or join with an invite code!',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.plusJakartaSans(color: colors.textMuted, fontSize: 13),
                    ),
                  ),
                );
              }

              return ListView.separated(
                padding: const EdgeInsets.all(12),
                itemCount: groups.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (context, idx) {
                  final g = groups[idx];
                  final isSelected = isDesktop && _selectedDesktopGroup?.gid == g.gid;
                  return InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () {
                      if (isDesktop) {
                        setState(() => _selectedDesktopGroup = g);
                      } else {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => Scaffold(
                              backgroundColor: colors.background,
                              appBar: AppBar(
                                backgroundColor: colors.surface,
                                title: Text(g.name),
                              ),
                              body: GroupDetailView(
                                group: g,
                                isVisible: true,
                                onLeftGroup: () => Navigator.of(context).pop(),
                              ),
                            ),
                          ),
                        );
                      }
                    },
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: isSelected ? colors.primary.withValues(alpha: 0.12) : colors.surface,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isSelected ? colors.primary : colors.surfaceBorder,
                        ),
                      ),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 18,
                            backgroundColor: colors.recessed,
                            child: Text(
                              g.name.isNotEmpty ? g.name[0].toUpperCase() : 'G',
                              style: GoogleFonts.plusJakartaSans(
                                color: colors.primary,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  g.name,
                                  style: GoogleFonts.plusJakartaSans(
                                    color: colors.textPrimary,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13.5,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${g.memberCount}/${g.cap} • ${g.visibility == GroupVisibility.public ? 'Public' : 'Invite'}',
                                  style: GoogleFonts.jetBrainsMono(
                                    color: colors.textMuted,
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Icon(Icons.chevron_right_rounded, color: colors.textMuted, size: 18),
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}
