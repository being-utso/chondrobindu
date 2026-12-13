import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/theme/app_colors.dart';
import '../../providers/nav_provider.dart';
import '../../providers/user_profile_provider.dart';
import '../../utils/safe_haptics.dart';
import '../../widgets/desktop_nav_bar.dart';
import '../config/groups_remote_config.dart';
import '../models/study_group_models.dart';
import '../providers/groups_providers.dart';
import '../repositories/mock_groups_repository.dart';
import '../utils/study_clock.dart';
import 'create_join_group_dialogs.dart';
import 'groups_admin_tab.dart';
import 'groups_banners.dart';
import 'groups_empty_discover_view.dart';
import 'groups_leaderboard_tab.dart';
import 'groups_live_tab.dart';
import 'groups_members_tab.dart';
import 'groups_mobile_sheet.dart';
import 'groups_settings_tab.dart';

/// Full Study Groups workspace route (`/groups` and `/groups/:gid`).
/// - Desktop (`>= 900px`): 3-pane layout matching Stitch (`My Groups` | `Tabs` | `Stats + Invite + Rules + Admin`).
/// - Compact (`< 900px`): collapses cleanly to the mobile Study Groups layout.
class GroupsWorkspaceScreen extends ConsumerStatefulWidget {
  final String? initialGroupId;
  final String? initialInviteCode;

  const GroupsWorkspaceScreen({
    super.key,
    this.initialGroupId,
    this.initialInviteCode,
  });

  @override
  ConsumerState<GroupsWorkspaceScreen> createState() => _GroupsWorkspaceScreenState();
}

class _GroupsWorkspaceScreenState extends ConsumerState<GroupsWorkspaceScreen>
    with WidgetsBindingObserver {
  int _tabIndex = 0; // 0: Live, 1: Leaderboard, 2: Members, 3: Settings, 4: Admin
  bool _showDiscover = false;
  List<GroupMember> _membersMeta = const [];
  List<JoinRequest> _joinRequests = const [];
  List<DirectoryGroupItem> _directory = const [];
  final Set<String> _requestedGroupIds = {};
  String? _loadedGid;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(groupsWorkspaceActiveProvider.notifier).state = true;
      if (widget.initialGroupId != null && widget.initialGroupId!.isNotEmpty) {
        ref.read(activeGroupIdProvider.notifier).state = widget.initialGroupId;
      }
      if (widget.initialInviteCode != null && widget.initialInviteCode!.isNotEmpty) {
        final code = widget.initialInviteCode!.trim().toUpperCase();
        ref.read(pendingGroupInviteCodeProvider.notifier).state = code;
        showDialog<void>(
          context: context,
          builder: (_) => JoinGroupByCodeDialog(initialCode: code),
        );
      }
      _loadDirectory();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!mounted) return;
    final foreground = state == AppLifecycleState.resumed;
    ref.read(groupsForegroundProvider.notifier).state = foreground;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    try {
      ref.read(groupsWorkspaceActiveProvider.notifier).state = false;
    } catch (_) {}
    super.dispose();
  }

  Future<void> _loadDirectory() async {
    try {
      final list = await ref.read(groupsRepositoryProvider).browsePublicDirectory();
      if (mounted) setState(() => _directory = list);
    } catch (_) {}
  }

  Future<void> _loadMembersMeta(String gid, {bool isAdmin = false}) async {
    if (_loadedGid == gid) return;
    _loadedGid = gid;
    try {
      final list = await ref.read(groupsRepositoryProvider).getGroupMembers(gid);
      List<JoinRequest> reqs = const [];
      if (isAdmin) {
        reqs = await ref.read(groupsRepositoryProvider).getJoinRequests(gid);
      }
      if (mounted) {
        setState(() {
          _membersMeta = list;
          _joinRequests = reqs;
        });
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    if (!GroupsRemoteConfig.instance.groupsEnabled) {
      return const SizedBox.shrink();
    }

    final colors = AppColors.of(context);
    final isWide = MediaQuery.of(context).size.width >= 900;

    if (!isWide) {
      return const GroupsMobileSheet();
    }

    final profile = ref.watch(userProfileProvider);
    final courseWord = profile.isUniversityStudent ? 'Course' : 'Subject';
    final groupsAsync = ref.watch(myGroupsProvider);
    final mode = ref.watch(mockGroupsModeProvider);
    final isOffline = ref.watch(groupsOfflineProvider) || mode == MockGroupsMode.offline;
    final isLimited =
        GroupsRemoteConfig.instance.isCircuitBreakerTripped || mode == MockGroupsMode.limited;
    final blocked = ref.watch(blockedGroupUserIdsProvider);
    final summary = ref.watch(personalStatsSummaryProvider).valueOrNull ?? const PersonalStatsSummary();
    final groups = ref.watch(resolvedMyGroupsProvider);

    String? activeGid = ref.watch(activeGroupIdProvider);
    if (groups.isNotEmpty && (activeGid == null || !groups.any((g) => g.gid == activeGid))) {
      activeGid = groups.first.gid;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) ref.read(activeGroupIdProvider.notifier).state = activeGid;
      });
    }
    final activeGroup = groups.isNotEmpty
        ? groups.firstWhere((g) => g.gid == activeGid, orElse: () => groups.first)
        : null;
    if (activeGroup != null) {
      final isAdmin = activeGroup.isAdmin(profile.uid);
      _loadMembersMeta(activeGroup.gid, isAdmin: isAdmin);
    }
    final liveAsync = activeGroup != null
        ? ref.watch(activeGroupLiveMembersProvider(activeGroup.gid))
        : const AsyncValue<List<LiveMemberState>>.data([]);
    final liveMembers = liveAsync.valueOrNull ?? const <LiveMemberState>[];

    return Scaffold(
      backgroundColor: colors.background,
      appBar: DesktopNavBar(
        onDestinationSelected: (idx) {
          ref.read(navigationIndexProvider.notifier).state = idx;
          Navigator.of(context).popUntil((route) => route.isFirst);
        },
      ) as PreferredSizeWidget,
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1380),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: (groupsAsync.isLoading && !groupsAsync.hasValue && groups.isEmpty)
                ? const SingleChildScrollView(child: GroupsWorkspaceSkeleton())
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // LEFT PANE: My Groups + Actions + Discover
                      SizedBox(
                        width: 256,
                        child: _buildLeftPane(colors, groups, activeGroup),
                      ),
                      const SizedBox(width: 20),

                      // CENTER PANE: Active Group Tabs or Empty/Discover
                      Expanded(
                        child: SingleChildScrollView(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (isLimited) ...[
                                const GroupsLimitedBanner(),
                                const SizedBox(height: 12),
                              ] else if (isOffline) ...[
                                const GroupsOfflineBanner(),
                                const SizedBox(height: 12),
                              ],
                              if (activeGroup == null || _showDiscover)
                                GroupsEmptyDiscoverView(
                                  directory: _directory,
                                  userTrackTag: profile.streamTrackTag,
                                  joinedGroupIds: groups.map((g) => g.gid).toSet(),
                                  requestedGroupIds: _requestedGroupIds,
                                  showHero: !_showDiscover && activeGroup == null,
                                  onCreateGroup: () => showDialog<void>(
                                    context: context,
                                    builder: (_) => const CreateGroupDialog(),
                                  ),
                                  onJoinWithCode: () => showDialog<void>(
                                    context: context,
                                    builder: (_) => const JoinGroupByCodeDialog(),
                                  ),
                                  onJoinPublic: (item) async {
                                    try {
                                      final joined = await ref.read(groupsRepositoryProvider).joinByGroupId(
                                            uid: profile.uid,
                                            displayName: profile.displayName,
                                            gid: item.gid,
                                            userTrackTag: profile.streamTrackTag,
                                            currentGroupIds: profile.groupIds,
                                          );
                                      applyOptimisticGroupAdded(ref, joined);
                                      ref.read(userProfileProvider.notifier).addGroupId(joined.gid);
                                      ref.read(activeGroupIdProvider.notifier).state = joined.gid;
                                      setState(() => _showDiscover = false);
                                    } catch (e) {
                                      if (!context.mounted) return;
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(content: Text(e.toString().replaceFirst('Bad state: ', ''))),
                                      );
                                    }
                                  },
                                  onRequestToJoin: (item) async {
                                    try {
                                      await ref.read(groupsRepositoryProvider).requestToJoin(
                                            gid: item.gid,
                                            uid: profile.uid,
                                            displayName: profile.displayName,
                                            userTrackTag: profile.streamTrackTag,
                                          );
                                      if (mounted) {
                                        setState(() => _requestedGroupIds.add(item.gid));
                                      }
                                    } catch (e) {
                                      if (!context.mounted) return;
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(content: Text(e.toString().replaceFirst('Bad state: ', ''))),
                                      );
                                    }
                                  },
                                  onCancelRequest: (item) async {
                                    await ref.read(groupsRepositoryProvider).cancelJoinRequest(
                                          gid: item.gid,
                                          uid: profile.uid,
                                        );
                                    if (mounted) {
                                      setState(() => _requestedGroupIds.remove(item.gid));
                                    }
                                  },
                                )
                              else
                                _buildCenterGroupPane(
                                  colors: colors,
                                  group: activeGroup,
                                  liveMembers: liveMembers,
                                  currentUid: profile.uid,
                                  blocked: blocked,
                                  courseWord: courseWord,
                                ),
                            ],
                          ),
                        ),
                      ),

                      if (activeGroup != null && !_showDiscover) ...[
                        const SizedBox(width: 20),
                        // RIGHT PANE: Stats + Invite Code + Rules + Admin Tools
                        SizedBox(
                          width: 296,
                          child: _buildRightPane(
                            colors: colors,
                            group: activeGroup,
                            liveMembers: liveMembers,
                            currentUid: profile.uid,
                            summary: summary,
                            courseWord: courseWord,
                          ),
                        ),
                      ],
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  Widget _buildLeftPane(
    ChondrobinduThemeColors colors,
    List<StudyGroup> groups,
    StudyGroup? activeGroup,
  ) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.surfaceBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Text(
                'MY GROUPS',
                style: GoogleFonts.jetBrainsMono(
                  color: colors.textMuted,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.9,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                decoration: BoxDecoration(
                  color: colors.recessed,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '${groups.length}',
                  style: GoogleFonts.jetBrainsMono(
                    color: colors.primary,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ...groups.map((g) {
            final selected = !_showDiscover && g.gid == activeGroup?.gid;
            return InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () {
                SafeHaptics.selectionClick();
                setState(() => _showDiscover = false);
                ref.read(activeGroupIdProvider.notifier).state = g.gid;
              },
              child: Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: selected ? colors.primary.withValues(alpha: 0.14) : colors.recessed,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: selected ? colors.primary.withValues(alpha: 0.5) : colors.surfaceBorder,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      g.name,
                      style: GoogleFonts.plusJakartaSans(
                        color: colors.textPrimary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${g.memberCount} / ${g.cap} members',
                      style: GoogleFonts.jetBrainsMono(color: colors.textMuted, fontSize: 11),
                    ),
                  ],
                ),
              ),
            );
          }),
          const SizedBox(height: 6),
          OutlinedButton.icon(
            onPressed: () => showDialog<void>(
              context: context,
              builder: (_) => const CreateGroupDialog(),
            ),
            icon: const Icon(Icons.add_rounded, size: 16),
            label: const Text('Create group'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => showDialog<void>(
              context: context,
              builder: (_) => const JoinGroupByCodeDialog(),
            ),
            icon: const Icon(Icons.key_rounded, size: 15),
            label: const Text('Join with code'),
          ),
          const SizedBox(height: 12),
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () {
              SafeHaptics.selectionClick();
              setState(() => _showDiscover = !_showDiscover);
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: _showDiscover ? colors.primary.withValues(alpha: 0.14) : colors.recessed,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: colors.surfaceBorder),
              ),
              child: Row(
                children: [
                  Icon(Icons.explore_outlined, size: 17, color: colors.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'DISCOVER',
                      style: GoogleFonts.jetBrainsMono(
                        color: colors.textPrimary,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
                      ),
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded, size: 18, color: colors.textMuted),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCenterGroupPane({
    required ChondrobinduThemeColors colors,
    required StudyGroup group,
    required List<LiveMemberState> liveMembers,
    required String currentUid,
    required Set<String> blocked,
    required String courseWord,
  }) {
    final metaByUid = {for (final m in _membersMeta) m.uid: m};
    final isAdmin = group.isAdmin(currentUid);
    final tabs = [
      'Live',
      'Leaderboard',
      'Members',
      'Settings',
      if (isAdmin) 'Admin',
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Group Header Card
        Container(
          padding: const EdgeInsets.all(18),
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
                  Expanded(
                    child: Wrap(
                      spacing: 10,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          group.name,
                          style: GoogleFonts.plusJakartaSans(
                            color: colors.textPrimary,
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: colors.recessed,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: colors.surfaceBorder),
                          ),
                          child: Text(
                            group.visibility == GroupVisibility.public ? 'PUBLIC' : 'PRIVATE',
                            style: GoogleFonts.jetBrainsMono(
                              color: colors.primary,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: colors.secondary,
                      foregroundColor: colors.background,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    onPressed: () {
                      SafeHaptics.selectionClick();
                      ref.read(navigationIndexProvider.notifier).state = 2;
                      Navigator.of(context).popUntil((r) => r.isFirst);
                    },
                    icon: const Icon(Icons.timer_outlined, size: 16),
                    label: const Text('Start Session'),
                  ),
                ],
              ),
              if (group.description.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  group.description,
                  style: GoogleFonts.plusJakartaSans(color: colors.textMuted, fontSize: 13),
                ),
              ],
              const SizedBox(height: 14),
              // Tabs
              Row(
                children: List.generate(tabs.length, (i) {
                  final active = _tabIndex == i;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(9),
                      onTap: () {
                        SafeHaptics.selectionClick();
                        setState(() => _tabIndex = i);
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                        decoration: BoxDecoration(
                          color: active ? colors.primary : colors.recessed,
                          borderRadius: BorderRadius.circular(9),
                          border: Border.all(
                            color: active ? colors.primary : colors.surfaceBorder,
                          ),
                        ),
                        child: Text(
                          tabs[i],
                          style: GoogleFonts.plusJakartaSans(
                            color: active ? colors.background : colors.textMuted,
                            fontSize: 12.5,
                            fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        if (_tabIndex == 0)
          GroupsLiveTab(
            members: liveMembers,
            currentUid: currentUid,
            blockedUids: blocked,
            membershipByUid: metaByUid,
          )
        else if (_tabIndex == 1)
          GroupsLeaderboardTab(
            members: liveMembers,
            currentUid: currentUid,
            blockedUids: blocked,
            membershipByUid: metaByUid,
          )
        else if (_tabIndex == 2)
          GroupsMembersTab(
            group: group,
            liveMembers: liveMembers,
            membershipList: _membersMeta,
            currentUid: currentUid,
            blockedUids: blocked,
            onToggleAdmin: (uid, role) => ref
                .read(groupsRepositoryProvider)
                .updateMemberRole(gid: group.gid, targetUid: uid, role: role),
            onRemoveMember: (uid) =>
                ref.read(groupsRepositoryProvider).kickMember(gid: group.gid, targetUid: uid),
            onBlockMember: (uid) =>
                ref.read(blockedGroupUserIdsProvider.notifier).update((s) => {...s, uid}),
            onReportGroup: () => ref.read(groupsRepositoryProvider).reportGroup(
                  gid: group.gid,
                  reporterUid: currentUid,
                  reason: 'Inappropriate activity',
                ),
          )
        else if (_tabIndex == 3)
          GroupsSettingsTab(
            group: group,
            myMembership: metaByUid[currentUid],
            currentUid: currentUid,
            courseWord: courseWord,
            showInviteAndRules: false,
            onUpdatePrivacy: ({shareLive, shareSubject, shareStreak}) async {
              final current = metaByUid[currentUid];
              await ref.read(groupsRepositoryProvider).updatePrivacyFlags(
                    gid: group.gid,
                    uid: currentUid,
                    shareLive: shareLive ?? current?.shareLive ?? true,
                    shareSubject: shareSubject ?? current?.shareSubject ?? true,
                    shareStreak: shareStreak ?? current?.shareStreak ?? true,
                  );
              _loadedGid = null;
              _loadMembersMeta(group.gid, isAdmin: isAdmin);
            },
            onLeaveGroup: () async {
              await ref.read(groupsRepositoryProvider).leaveGroup(gid: group.gid, uid: currentUid);
              applyOptimisticGroupRemoved(ref, group.gid);
              ref.read(userProfileProvider.notifier).removeGroupId(group.gid);
            },
            onDeleteGroup: () async {
              await ref.read(groupsRepositoryProvider).softDeleteGroup(gid: group.gid);
              applyOptimisticGroupRemoved(ref, group.gid);
              ref.read(userProfileProvider.notifier).removeGroupId(group.gid);
            },
          )
        else if (isAdmin)
          GroupsAdminTab(
            group: group,
            joinRequests: _joinRequests,
            liveMembers: liveMembers,
            membershipList: _membersMeta,
            currentUid: currentUid,
            onAcceptRequest: (req) async {
              await ref.read(groupsRepositoryProvider).acceptJoinRequest(
                    gid: group.gid,
                    targetUid: req.uid,
                    displayName: req.displayName,
                    shardCount: group.shardCount,
                    cap: group.cap,
                  );
              _loadedGid = null;
              await _loadMembersMeta(group.gid, isAdmin: true);
              ref.invalidate(myGroupsProvider);
            },
            onRejectRequest: (req) async {
              await ref.read(groupsRepositoryProvider).rejectJoinRequest(
                    gid: group.gid,
                    targetUid: req.uid,
                  );
              _loadedGid = null;
              await _loadMembersMeta(group.gid, isAdmin: true);
            },
            onSaveGroupSettings: ({
              required description,
              required rules,
              required visibility,
              required cap,
              bool rotateInviteCode = false,
            }) async {
              await ref.read(groupsRepositoryProvider).updateGroupSettings(
                    gid: group.gid,
                    description: description,
                    rules: rules,
                    visibility: visibility,
                    cap: cap,
                    rotateInviteCode: rotateInviteCode,
                  );
              ref.invalidate(myGroupsProvider);
            },
            onToggleAdmin: (uid, role) => ref
                .read(groupsRepositoryProvider)
                .updateMemberRole(gid: group.gid, targetUid: uid, role: role),
            onRemoveMember: (uid) =>
                ref.read(groupsRepositoryProvider).kickMember(gid: group.gid, targetUid: uid),
          ),
      ],
    );
  }

  Widget _buildRightPane({
    required ChondrobinduThemeColors colors,
    required StudyGroup group,
    required List<LiveMemberState> liveMembers,
    required String currentUid,
    required PersonalStatsSummary summary,
    required String courseWord,
  }) {
    final now = DateTime.now();
    final ranked = List<LiveMemberState>.from(liveMembers)
      ..sort((a, b) => b.effectiveDaySeconds(now).compareTo(a.effectiveDaySeconds(now)));
    final idx = ranked.indexWhere((m) => m.uid == currentUid);
    final rankLabel = idx >= 0 ? '#${idx + 1} of ${ranked.length}' : '—';
    final todaySec = StudyClock.lazyPeriodSeconds(summary.d, summary.dk, StudyClock.dayKey(now));
    final weekSec = StudyClock.lazyPeriodSeconds(summary.w, summary.wk, StudyClock.weekKey(now));
    final streak = StudyClock.effectiveStreak(summary.s, summary.ls, now);
    final isAdmin = group.ownerUid == currentUid || group.admins.contains(currentUid);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        // YOUR STATS
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: colors.surfaceBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'YOUR STATS',
                style: GoogleFonts.jetBrainsMono(
                  color: colors.textMuted,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.8,
                ),
              ),
              const SizedBox(height: 12),
              _statRow(colors, 'Today', StudyClock.formatCompact(todaySec)),
              const SizedBox(height: 8),
              _statRow(colors, 'This Week', StudyClock.formatCompact(weekSec)),
              const SizedBox(height: 8),
              _statRow(colors, 'Streak', '${streak}d'),
              const SizedBox(height: 8),
              _statRow(colors, 'Rank', rankLabel),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // INVITE CODE
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: colors.surfaceBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'INVITE CODE',
                style: GoogleFonts.jetBrainsMono(
                  color: colors.textMuted,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.8,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      group.inviteCode,
                      style: GoogleFonts.jetBrainsMono(
                        color: colors.primary,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.4,
                      ),
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: () {
                      SafeHaptics.selectionClick();
                      Clipboard.setData(ClipboardData(text: group.inviteCode));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Invite code copied')),
                      );
                    },
                    icon: const Icon(Icons.content_copy_rounded, size: 14),
                    label: const Text('Copy'),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // GROUP RULES
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: colors.surfaceBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'GROUP RULES',
                style: GoogleFonts.jetBrainsMono(
                  color: colors.textMuted,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.8,
                ),
              ),
              const SizedBox(height: 10),
              ...List.generate(group.effectiveRules.length, (i) {
                final numStr = (i + 1).toString().padLeft(2, '0');
                return Padding(
                  padding: EdgeInsets.only(bottom: i < group.effectiveRules.length - 1 ? 6 : 0),
                  child: _ruleLine(colors, numStr, group.effectiveRules[i]),
                );
              }),
            ],
          ),
        ),

        if (isAdmin) ...[
          const SizedBox(height: 14),
          InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () {
              SafeHaptics.selectionClick();
              setState(() => _tabIndex = 4);
            },
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: _tabIndex == 4 ? colors.primary : colors.surfaceBorder,
                ),
              ),
              child: Row(
                children: [
                  Icon(Icons.admin_panel_settings_outlined, size: 18, color: colors.primary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Admin Tools',
                      style: GoogleFonts.plusJakartaSans(
                        color: colors.textPrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (_joinRequests.isNotEmpty) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: colors.secondary.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '${_joinRequests.length}',
                        style: GoogleFonts.jetBrainsMono(
                          color: colors.secondary,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                  ],
                  Icon(Icons.chevron_right_rounded, size: 18, color: colors.textMuted),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: 12),
        const Align(alignment: Alignment.centerRight, child: GroupsDebugQuotaPill()),
      ],
    );
  }

  Widget _statRow(ChondrobinduThemeColors colors, String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: GoogleFonts.plusJakartaSans(color: colors.textMuted, fontSize: 12.5)),
        Text(
          value,
          style: GoogleFonts.jetBrainsMono(
            color: colors.textPrimary,
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }

  Widget _ruleLine(ChondrobinduThemeColors colors, String num, String text) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          num,
          style: GoogleFonts.jetBrainsMono(
            color: colors.secondary,
            fontSize: 11,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: GoogleFonts.plusJakartaSans(color: colors.textMuted, fontSize: 12),
          ),
        ),
      ],
    );
  }
}
