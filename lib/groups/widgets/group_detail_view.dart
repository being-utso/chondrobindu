import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/theme/app_colors.dart';
import '../../providers/user_profile_provider.dart';
import '../models/study_group_models.dart';
import '../providers/groups_providers.dart';

enum LeaderboardPeriod { day, week, month }

/// Group workspace with Live (local 1s ticking, zero writes), Leaderboard
/// (Day/Week/Month), About/Members, and Settings tabs.
///
/// Listener lifecycle: attaches Firestore live stream ONLY when [isVisible] is true
/// and app lifecycle is resumed; detaches immediately on blur/background/unmount.
class GroupDetailView extends ConsumerStatefulWidget {
  final StudyGroup group;
  final bool isVisible;
  final VoidCallback? onLeftGroup;

  const GroupDetailView({
    super.key,
    required this.group,
    this.isVisible = true,
    this.onLeftGroup,
  });

  @override
  ConsumerState<GroupDetailView> createState() => _GroupDetailViewState();
}

class _GroupDetailViewState extends ConsumerState<GroupDetailView>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late TabController _tabController;
  Timer? _ticker;
  DateTime _now = DateTime.now();
  bool _isForeground = true;
  LeaderboardPeriod _lbPeriod = LeaderboardPeriod.day;

  List<GroupMember> _members = const [];
  bool _loadingMembers = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _tabController = TabController(length: 4, vsync: this);
    _startTickerIfActive();
    _loadMembers();
  }

  @override
  void didUpdateWidget(covariant GroupDetailView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.group.gid != widget.group.gid) {
      _loadMembers();
    }
    if (oldWidget.isVisible != widget.isVisible) {
      _syncTicker();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final fg = state == AppLifecycleState.resumed;
    if (_isForeground != fg) {
      setState(() => _isForeground = fg);
      _syncTicker();
    }
  }

  void _syncTicker() {
    if (widget.isVisible && _isForeground) {
      _startTickerIfActive();
    } else {
      _ticker?.cancel();
      _ticker = null;
    }
  }

  void _startTickerIfActive() {
    _ticker?.cancel();
    if (!widget.isVisible || !_isForeground) return;
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(() => _now = DateTime.now());
      }
    });
  }

  Future<void> _loadMembers() async {
    setState(() => _loadingMembers = true);
    final members = await ref.read(groupsRepositoryProvider).getGroupMembers(widget.group.gid);
    if (mounted) {
      setState(() {
        _members = members;
        _loadingMembers = false;
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker?.cancel();
    _tabController.dispose();
    super.dispose();
  }

  String _formatDuration(int totalSeconds) {
    final s = totalSeconds.clamp(0, 86400 * 7);
    final h = s ~/ 3600;
    final m = (s % 3600) ~/ 60;
    final sec = s % 60;
    if (h > 0) {
      return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}:${sec.toString().padLeft(2, '0')}';
    }
    return '${m.toString().padLeft(2, '0')}:${sec.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final profile = ref.watch(userProfileProvider);
    final bool listenLive = widget.isVisible && _isForeground;

    final liveAsync = listenLive
        ? ref.watch(activeGroupLiveMembersProvider(widget.group.gid))
        : const AsyncValue<List<LiveMemberState>>.data([]);

    final memberMap = <String, GroupMember>{
      for (final m in _members) m.uid: m,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Group Header + Tabs
        Container(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
          decoration: BoxDecoration(
            color: colors.surface,
            border: Border(bottom: BorderSide(color: colors.surfaceBorder)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.group.name,
                          style: GoogleFonts.plusJakartaSans(
                            color: colors.textPrimary,
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${widget.group.memberCount}/${widget.group.cap} members • Code ${widget.group.inviteCode}',
                          style: GoogleFonts.jetBrainsMono(
                            color: colors.textMuted,
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Copy invite code',
                    icon: Icon(Icons.copy_rounded, color: colors.primary, size: 19),
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: widget.group.inviteCode));
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Copied invite code ${widget.group.inviteCode}')),
                      );
                    },
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TabBar(
                controller: _tabController,
                labelColor: colors.primary,
                unselectedLabelColor: colors.textMuted,
                indicatorColor: colors.primary,
                labelStyle: GoogleFonts.plusJakartaSans(fontSize: 12.5, fontWeight: FontWeight.w700),
                tabs: const [
                  Tab(text: 'Live'),
                  Tab(text: 'Leaderboard'),
                  Tab(text: 'Members'),
                  Tab(text: 'Settings'),
                ],
              ),
            ],
          ),
        ),

        // Body
        Expanded(
          child: TabBarView(
            controller: _tabController,
            children: [
              _buildLiveTab(colors, liveAsync, memberMap, profile.uid),
              _buildLeaderboardTab(colors, liveAsync, memberMap, profile.uid),
              _buildMembersTab(colors, profile.uid),
              _buildSettingsTab(colors, memberMap[profile.uid], profile.uid),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildLiveTab(
    ChondrobinduThemeColors colors,
    AsyncValue<List<LiveMemberState>> liveAsync,
    Map<String, GroupMember> memberMap,
    String myUid,
  ) {
    return liveAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => Center(
        child: Text('Unable to load live status: $err', style: TextStyle(color: colors.textMuted)),
      ),
      data: (members) {
        if (members.isEmpty) {
          return Center(
            child: Text(
              'No members active yet. Start your timer to appear live!',
              style: GoogleFonts.plusJakartaSans(color: colors.textMuted),
            ),
          );
        }

        final blocked = ref.watch(blockedGroupUserIdsProvider);
        final sorted = List<LiveMemberState>.from(
          members.where((m) => !blocked.contains(m.uid)),
        )
          ..sort((a, b) {
            final aLive = a.isCurrentlyLive(_now);
            final bLive = b.isCurrentlyLive(_now);
            if (aLive != bLive) return aLive ? -1 : 1;
            return b.effectiveDaySeconds(_now).compareTo(a.effectiveDaySeconds(_now));
          });

        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: sorted.length,
          separatorBuilder: (_, __) => const SizedBox(height: 10),
          itemBuilder: (context, idx) {
            final m = sorted[idx];
            final privacy = memberMap[m.uid];
            final canSeeLive = m.uid == myUid || (privacy?.shareLive ?? true);
            final canSeeSub = m.uid == myUid || (privacy?.shareSubject ?? false);
            final isLive = canSeeLive && m.isCurrentlyLive(_now);
            final liveElapsed = isLive ? m.liveElapsedSeconds(_now) : 0;
            final todayTotal = m.effectiveDaySeconds(_now);

            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isLive ? colors.secondary.withValues(alpha: 0.65) : colors.surfaceBorder,
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: isLive ? const Color(0xFF4ADE80) : colors.textMuted.withValues(alpha: 0.4),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          m.uid == myUid ? '${m.n} (You)' : m.n,
                          style: GoogleFonts.plusJakartaSans(
                            color: colors.textPrimary,
                            fontWeight: FontWeight.w700,
                            fontSize: 13.5,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          isLive
                              ? (canSeeSub && m.presence.sub.isNotEmpty
                                  ? 'Studying ${m.presence.sub}'
                                  : 'Studying now')
                              : 'Idle • Today ${_formatDuration(todayTotal)}',
                          style: GoogleFonts.plusJakartaSans(
                            color: isLive ? colors.secondary : colors.textMuted,
                            fontSize: 12,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  Text(
                    isLive ? _formatDuration(liveElapsed) : _formatDuration(todayTotal),
                    style: GoogleFonts.jetBrainsMono(
                      color: isLive ? const Color(0xFF4ADE80) : colors.textMuted,
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildLeaderboardTab(
    ChondrobinduThemeColors colors,
    AsyncValue<List<LiveMemberState>> liveAsync,
    Map<String, GroupMember> memberMap,
    String myUid,
  ) {
    final blocked = ref.watch(blockedGroupUserIdsProvider);
    final members = (liveAsync.valueOrNull ?? const <LiveMemberState>[])
        .where((m) => !blocked.contains(m.uid))
        .toList();
    final ranked = List<LiveMemberState>.from(members)
      ..sort((a, b) {
        final aSec = switch (_lbPeriod) {
          LeaderboardPeriod.day => a.effectiveDaySeconds(_now),
          LeaderboardPeriod.week => a.effectiveWeekSeconds(_now),
          LeaderboardPeriod.month => a.effectiveMonthSeconds(_now),
        };
        final bSec = switch (_lbPeriod) {
          LeaderboardPeriod.day => b.effectiveDaySeconds(_now),
          LeaderboardPeriod.week => b.effectiveWeekSeconds(_now),
          LeaderboardPeriod.month => b.effectiveMonthSeconds(_now),
        };
        return bSec.compareTo(aSec);
      });

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Row(
            children: [
              for (final period in LeaderboardPeriod.values) ...[
                ChoiceChip(
                  label: Text(
                    period.name[0].toUpperCase() + period.name.substring(1),
                    style: GoogleFonts.plusJakartaSans(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                  selected: _lbPeriod == period,
                  onSelected: (_) => setState(() => _lbPeriod = period),
                ),
                const SizedBox(width: 8),
              ],
            ],
          ),
        ),
        Expanded(
          child: ranked.isEmpty
              ? Center(
                  child: Text('No study time recorded yet.', style: TextStyle(color: colors.textMuted)),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                  itemCount: ranked.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, idx) {
                    final m = ranked[idx];
                    final sec = switch (_lbPeriod) {
                      LeaderboardPeriod.day => m.effectiveDaySeconds(_now),
                      LeaderboardPeriod.week => m.effectiveWeekSeconds(_now),
                      LeaderboardPeriod.month => m.effectiveMonthSeconds(_now),
                    };
                    final showStreak = m.uid == myUid || (memberMap[m.uid]?.shareStreak ?? true);
                    final streak = showStreak ? m.effectiveStreakDays(_now) : 0;

                    return Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: colors.surface,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: colors.surfaceBorder),
                      ),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 28,
                            child: Text(
                              '#${idx + 1}',
                              style: GoogleFonts.jetBrainsMono(
                                color: idx < 3 ? colors.secondary : colors.textMuted,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          Expanded(
                            child: Text(
                              m.uid == myUid ? '${m.n} (You)' : m.n,
                              style: GoogleFonts.plusJakartaSans(
                                color: colors.textPrimary,
                                fontWeight: FontWeight.w600,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (showStreak && streak > 0) ...[
                            Icon(Icons.local_fire_department_rounded,
                                size: 15, color: colors.secondary),
                            const SizedBox(width: 3),
                            Text(
                              '${streak}d',
                              style: GoogleFonts.jetBrainsMono(
                                color: colors.secondary,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(width: 12),
                          ],
                          Text(
                            _formatDuration(sec),
                            style: GoogleFonts.jetBrainsMono(
                              color: colors.primary,
                              fontWeight: FontWeight.w700,
                              fontSize: 13.5,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildMembersTab(ChondrobinduThemeColors colors, String myUid) {
    final isAdmin = widget.group.isAdmin(myUid);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (widget.group.description.isNotEmpty) ...[
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: colors.surfaceBorder),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'GROUP RULES & ABOUT',
                  style: GoogleFonts.jetBrainsMono(
                    color: colors.textMuted,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  widget.group.description,
                  style: GoogleFonts.plusJakartaSans(color: colors.textPrimary, fontSize: 13),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Members (${_members.length})',
              style: GoogleFonts.plusJakartaSans(
                color: colors.textPrimary,
                fontWeight: FontWeight.w700,
                fontSize: 14,
              ),
            ),
            TextButton.icon(
              onPressed: () async {
                final reasonCtrl = TextEditingController();
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('Report Group'),
                    content: TextField(
                      controller: reasonCtrl,
                      decoration: const InputDecoration(hintText: 'Reason...'),
                    ),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                      ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Report')),
                    ],
                  ),
                );
                if (ok == true && mounted) {
                  await ref.read(groupsRepositoryProvider).reportGroup(
                        gid: widget.group.gid,
                        reporterUid: myUid,
                        reason: reasonCtrl.text,
                      );
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Report submitted.')),
                    );
                  }
                }
                reasonCtrl.dispose();
              },
              icon: const Icon(Icons.flag_outlined, size: 16),
              label: const Text('Report'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (_loadingMembers)
          const Center(child: Padding(padding: EdgeInsets.all(20), child: CircularProgressIndicator()))
        else
          ..._members.map((m) {
            final canKick = isAdmin && m.uid != widget.group.ownerUid && m.uid != myUid;
            final blockedSet = ref.watch(blockedGroupUserIdsProvider);
            final isBlocked = blockedSet.contains(m.uid);
            return ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 10),
              title: Text(
                m.uid == myUid ? 'You (${m.role.name})' : '${m.uid.substring(0, m.uid.length.clamp(0, 8))} • ${m.role.name}',
                style: GoogleFonts.plusJakartaSans(color: colors.textPrimary, fontSize: 13),
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (m.uid != myUid)
                    IconButton(
                      icon: Icon(
                        isBlocked ? Icons.visibility_off_rounded : Icons.block_rounded,
                        color: isBlocked ? colors.secondary : colors.textMuted,
                        size: 18,
                      ),
                      tooltip: isBlocked ? 'Unblock user' : 'Block user locally',
                      onPressed: () {
                        final next = Set<String>.from(blockedSet);
                        if (isBlocked) {
                          next.remove(m.uid);
                        } else {
                          next.add(m.uid);
                        }
                        ref.read(blockedGroupUserIdsProvider.notifier).state = next;
                      },
                    ),
                  if (canKick)
                    IconButton(
                      icon: const Icon(Icons.person_remove_outlined, color: Color(0xFFEF4444), size: 18),
                      tooltip: 'Remove member',
                      onPressed: () async {
                        await ref.read(groupsRepositoryProvider).kickMember(
                              targetUid: m.uid,
                              gid: widget.group.gid,
                              shardCount: widget.group.shardCount,
                            );
                        await _loadMembers();
                      },
                    ),
                ],
              ),
            );
          }),
      ],
    );
  }

  Widget _buildSettingsTab(
    ChondrobinduThemeColors colors,
    GroupMember? me,
    String myUid,
  ) {
    final shareLive = me?.shareLive ?? true;
    final shareSubject = me?.shareSubject ?? false;
    final shareStreak = me?.shareStreak ?? true;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        SwitchListTile(
          title: Text('Share my live studying status', style: TextStyle(color: colors.textPrimary)),
          subtitle: Text('Show when you are actively studying', style: TextStyle(color: colors.textMuted, fontSize: 12)),
          value: shareLive,
          onChanged: (v) async {
            await ref.read(groupsRepositoryProvider).updatePrivacyFlags(
                  gid: widget.group.gid,
                  uid: myUid,
                  shareLive: v,
                  shareSubject: shareSubject,
                  shareStreak: shareStreak,
                );
            await _loadMembers();
          },
        ),
        SwitchListTile(
          title: Text('Share subject label while live', style: TextStyle(color: colors.textPrimary)),
          subtitle: Text('Off by default for privacy', style: TextStyle(color: colors.textMuted, fontSize: 12)),
          value: shareSubject,
          onChanged: (v) async {
            await ref.read(groupsRepositoryProvider).updatePrivacyFlags(
                  gid: widget.group.gid,
                  uid: myUid,
                  shareLive: shareLive,
                  shareSubject: v,
                  shareStreak: shareStreak,
                );
            await _loadMembers();
          },
        ),
        SwitchListTile(
          title: Text('Share my streak on leaderboard', style: TextStyle(color: colors.textPrimary)),
          value: shareStreak,
          onChanged: (v) async {
            await ref.read(groupsRepositoryProvider).updatePrivacyFlags(
                  gid: widget.group.gid,
                  uid: myUid,
                  shareLive: shareLive,
                  shareSubject: shareSubject,
                  shareStreak: v,
                );
            await _loadMembers();
          },
        ),
        const SizedBox(height: 20),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            foregroundColor: const Color(0xFFEF4444),
            side: const BorderSide(color: Color(0xFFEF4444)),
          ),
          onPressed: () async {
            await ref.read(groupsRepositoryProvider).leaveGroup(
                  uid: myUid,
                  gid: widget.group.gid,
                  shardCount: widget.group.shardCount,
                );
            ref.invalidate(myGroupsProvider);
            widget.onLeftGroup?.call();
          },
          icon: const Icon(Icons.exit_to_app_rounded),
          label: const Text('Leave Group'),
        ),
      ],
    );
  }
}
