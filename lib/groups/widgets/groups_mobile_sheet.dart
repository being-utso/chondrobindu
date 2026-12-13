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
import 'groups_admin_tab.dart';
import 'groups_banners.dart';
import 'groups_empty_discover_view.dart';
import 'groups_leaderboard_tab.dart';
import 'groups_live_tab.dart';
import 'groups_members_tab.dart';
import 'groups_settings_tab.dart';

/// Mobile full-screen slide-up Study Groups layer with drag handle and back chevron.
/// Built against [IGroupsRepository] (Layer 1 mock or Layer 2 Firestore).
class GroupsMobileSheet extends ConsumerStatefulWidget {
  const GroupsMobileSheet({super.key});

  static Future<void> show(BuildContext context) async {
    if (!GroupsRemoteConfig.instance.groupsEnabled) return;
    final container = ProviderScope.containerOf(context, listen: false);
    container.read(groupsPanelOpenProvider.notifier).state = true;
    try {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: Colors.transparent,
        builder: (_) => const GroupsMobileSheet(),
      );
    } finally {
      container.read(groupsPanelOpenProvider.notifier).state = false;
    }
  }

  @override
  ConsumerState<GroupsMobileSheet> createState() => _GroupsMobileSheetState();
}

class _GroupsMobileSheetState extends ConsumerState<GroupsMobileSheet> {
  int _tabIndex = 0; // 0: Live, 1: Leaderboard, 2: Members, 3: Settings, 4: Admin
  List<GroupMember> _membersMeta = const [];
  List<JoinRequest> _joinRequests = const [];
  List<DirectoryGroupItem> _directory = const [];
  final Set<String> _requestedGroupIds = {};
  String? _loadedGid;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadDirectory();
      _consumePendingInvite();
    });
  }

  Future<void> _loadDirectory() async {
    try {
      final list = await ref.read(groupsRepositoryProvider).browsePublicDirectory();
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
    final colors = AppColors.of(context);
    final profile = ref.watch(userProfileProvider);
    final courseWord = profile.isUniversityStudent ? 'Course' : 'Subject';
    final groupsAsync = ref.watch(myGroupsProvider);
    final mode = ref.watch(mockGroupsModeProvider);
    final isOffline = ref.watch(groupsOfflineProvider) || mode == MockGroupsMode.offline;
    final isLimited =
        GroupsRemoteConfig.instance.isCircuitBreakerTripped || mode == MockGroupsMode.limited;
    final blocked = ref.watch(blockedGroupUserIdsProvider);
    final summary = ref.watch(personalStatsSummaryProvider).valueOrNull ?? const PersonalStatsSummary();
    final height = MediaQuery.of(context).size.height * 0.94;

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
      _loadMembersMeta(activeGroup.gid, isAdmin: activeGroup.isAdmin(profile.uid));
    }

    final liveAsync = activeGid != null
        ? ref.watch(activeGroupLiveMembersProvider(activeGid))
        : const AsyncValue<List<LiveMemberState>>.data([]);
    final liveMembers = liveAsync.valueOrNull ?? const <LiveMemberState>[];
    final now = DateTime.now();
    final liveCount = liveMembers.where((m) => m.isCurrentlyLive(now)).length;

    return Container(
      height: height,
      decoration: BoxDecoration(
        color: colors.background,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        border: Border.all(color: colors.surfaceBorder, width: 1),
      ),
      child: Column(
        children: [
          const SizedBox(height: 10),
          // Drag handle
          Container(
            width: 38,
            height: 4,
            decoration: BoxDecoration(
              color: colors.surfaceBorder,
              borderRadius: BorderRadius.circular(999),
            ),
          ),
          // Top bar with back chevron & live count
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 6, 14, 4),
            child: Row(
              children: [
                IconButton(
                  icon: Icon(Icons.chevron_left_rounded, color: colors.textPrimary, size: 26),
                  tooltip: 'Back',
                  onPressed: () {
                    SafeHaptics.selectionClick();
                    Navigator.of(context).pop();
                  },
                ),
                Expanded(
                  child: Text(
                    groups.isEmpty
                        ? 'STUDY GROUPS'
                        : 'STUDY GROUPS • $liveCount LIVE NOW',
                    style: GoogleFonts.jetBrainsMono(
                      color: liveCount > 0 ? colors.secondary : colors.textMuted,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.9,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                IconButton(
                  tooltip: 'Join with code',
                  icon: Icon(Icons.key_rounded, color: colors.textMuted, size: 19),
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (_) => const JoinGroupByCodeDialog(),
                  ),
                ),
                IconButton(
                  tooltip: 'Create group',
                  icon: Icon(Icons.add_circle_outline_rounded, color: colors.primary, size: 21),
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (_) => const CreateGroupDialog(),
                  ),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: colors.surfaceBorder),
          Expanded(
            child: (groupsAsync.isLoading && !groupsAsync.hasValue && groups.isEmpty)
                ? const SingleChildScrollView(
                    padding: EdgeInsets.all(16),
                    child: GroupsLoadingSkeleton(count: 5),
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
                          userTrackTag: profile.streamTrackTag,
                          joinedGroupIds: groups.map((g) => g.gid).toSet(),
                          requestedGroupIds: _requestedGroupIds,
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
                                  userTrackTag: profile.streamTrackTag,
                                  currentGroupIds: profile.groupIds,
                                );
                            applyOptimisticGroupAdded(ref, joined);
                            ref.read(userProfileProvider.notifier).addGroupId(joined.gid);
                            ref.read(activeGroupIdProvider.notifier).state = joined.gid;
                          },
                          onRequestToJoin: (item) async {
                            await ref.read(groupsRepositoryProvider).requestToJoin(
                                  gid: item.gid,
                                  uid: profile.uid,
                                  displayName: profile.displayName,
                                  userTrackTag: profile.streamTrackTag,
                                );
                            if (mounted) setState(() => _requestedGroupIds.add(item.gid));
                          },
                          onCancelRequest: (item) async {
                            await ref.read(groupsRepositoryProvider).cancelJoinRequest(
                                  gid: item.gid,
                                  uid: profile.uid,
                                );
                            if (mounted) setState(() => _requestedGroupIds.remove(item.gid));
                          },
                        )
                      else ...[
                        // Horizontal Group Switcher Pills
                        SizedBox(
                          height: 34,
                          child: ListView(
                            scrollDirection: Axis.horizontal,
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
                                avatar: Icon(Icons.add_rounded, size: 16, color: colors.primary),
                                label: Text(
                                  'New',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: colors.primary,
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

                        // YOUR TODAY Summary Card
                        _buildYourTodayCard(colors, liveMembers, profile.uid, summary, now),
                        const SizedBox(height: 14),

                        // Scrollable Tab Row with fade edge (never overflows at 390px)
                        _buildScrollableTabs(
                          colors,
                          isAdmin: activeGroup?.isAdmin(profile.uid) ?? false,
                        ),
                        const SizedBox(height: 14),

                        // Active Tab Body
                        _buildActiveTab(
                          colors: colors,
                          group: groups.firstWhere((g) => g.gid == activeGid, orElse: () => groups.first),
                          liveMembers: liveMembers,
                          currentUid: profile.uid,
                          blocked: blocked,
                          courseWord: courseWord,
                        ),
                      ],
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildYourTodayCard(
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
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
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
                  runSpacing: 2,
                  crossAxisAlignment: WrapCrossAlignment.center,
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
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: colors.secondary.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: colors.secondary.withValues(alpha: 0.35)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.local_fire_department_rounded, size: 13, color: colors.secondary),
                const SizedBox(width: 4),
                Text(
                  '$streak-day streak',
                  style: GoogleFonts.jetBrainsMono(
                    color: colors.secondary,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildScrollableTabs(ChondrobinduThemeColors colors, {bool isAdmin = false}) {
    final labels = ['Live', 'Leaderboard', 'Members', 'Settings', if (isAdmin) 'Admin'];
    return ShaderMask(
      shaderCallback: (bounds) => const LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: [Colors.white, Colors.white, Colors.transparent],
        stops: [0.0, 0.92, 1.0],
      ).createShader(bounds),
      blendMode: BlendMode.dstIn,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: List.generate(labels.length, (i) {
            final active = _tabIndex == i;
            return Padding(
              padding: EdgeInsets.only(right: i < labels.length - 1 ? 8 : 0),
              child: GestureDetector(
                onTap: () {
                  SafeHaptics.selectionClick();
                  setState(() => _tabIndex = i);
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                  decoration: BoxDecoration(
                    color: active ? colors.primary : colors.recessed,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: active ? colors.primary : colors.surfaceBorder,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    labels[i],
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
      ),
    );
  }

  Widget _buildActiveTab({
    required ChondrobinduThemeColors colors,
    required StudyGroup group,
    required List<LiveMemberState> liveMembers,
    required String currentUid,
    required Set<String> blocked,
    required String courseWord,
  }) {
    final metaByUid = {for (final m in _membersMeta) m.uid: m};
    switch (_tabIndex) {
      case 0:
        return GroupsLiveTab(
          members: liveMembers,
          currentUid: currentUid,
          blockedUids: blocked,
          membershipByUid: metaByUid,
        );
      case 1:
        return GroupsLeaderboardTab(
          members: liveMembers,
          currentUid: currentUid,
          blockedUids: blocked,
          membershipByUid: metaByUid,
        );
      case 2:
        return GroupsMembersTab(
          group: group,
          liveMembers: liveMembers,
          membershipList: _membersMeta,
          currentUid: currentUid,
          blockedUids: blocked,
          onToggleAdmin: (uid, role) =>
              ref.read(groupsRepositoryProvider).updateMemberRole(gid: group.gid, targetUid: uid, role: role),
          onRemoveMember: (uid) =>
              ref.read(groupsRepositoryProvider).kickMember(gid: group.gid, targetUid: uid),
          onBlockMember: (uid) =>
              ref.read(blockedGroupUserIdsProvider.notifier).update((s) => {...s, uid}),
          onReportGroup: () async {
            await ref.read(groupsRepositoryProvider).reportGroup(
                  gid: group.gid,
                  reporterUid: currentUid,
                  reason: 'Inappropriate activity',
                );
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Report submitted')),
              );
            }
          },
        );
      case 3:
        return GroupsSettingsTab(
          group: group,
          myMembership: metaByUid[currentUid],
          currentUid: currentUid,
          courseWord: courseWord,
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
            _loadMembersMeta(group.gid, isAdmin: group.isAdmin(currentUid));
          },
          onLeaveGroup: () async {
            await ref.read(groupsRepositoryProvider).leaveGroup(gid: group.gid, uid: currentUid);
            applyOptimisticGroupRemoved(ref, group.gid);
            ref.read(userProfileProvider.notifier).removeGroupId(group.gid);
            if (mounted) Navigator.of(context).pop();
          },
          onDeleteGroup: () async {
            await ref.read(groupsRepositoryProvider).softDeleteGroup(gid: group.gid);
            applyOptimisticGroupRemoved(ref, group.gid);
            ref.read(userProfileProvider.notifier).removeGroupId(group.gid);
            if (mounted) Navigator.of(context).pop();
          },
        );
      case 4:
      default:
        return GroupsAdminTab(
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
        );
    }
  }
}
