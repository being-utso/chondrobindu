import 'dart:async';

import '../models/study_group_models.dart';
import '../utils/study_clock.dart';
import 'i_groups_repository.dart';

/// Simulated UI state for reviewing Layer 1 Study Groups in isolation.
enum MockGroupsMode {
  normal,
  empty,
  loading,
  offline,
  limited,
}

/// In-memory Layer 1 mock implementation of [IGroupsRepository] with realistic
/// Bangladeshi student profiles, course codes, and simulated live start/stop events.
class MockGroupsRepository implements IGroupsRepository {
  MockGroupsRepository({
    this.enableSimulation = true,
    this.mode = MockGroupsMode.normal,
  }) {
    _seed();
  }

  final bool enableSimulation;
  MockGroupsMode mode;

  final Map<String, StudyGroup> _groups = {};
  final Map<String, List<GroupMember>> _members = {};
  final Map<String, List<LiveMemberState>> _live = {};
  final Map<String, List<JoinRequest>> _joinRequests = {};
  final List<DirectoryGroupItem> _directory = [];
  final Map<String, StreamController<List<LiveMemberState>>> _controllers = {};
  Timer? _simTimer;
  int _simStep = 0;

  void _seed() {
    final now = DateTime.now();
    final dk = StudyClock.dayKey(now);
    final wk = StudyClock.weekKey(now);
    final mk = StudyClock.monthKey(now);

    const g1 = StudyGroup(
      gid: 'g_eee24',
      name: 'EEE 24 Batch',
      description: 'Quiet accountability room for semester finals, lab reports, and problem sets.',
      visibility: GroupVisibility.invite,
      ownerUid: 'u_rafi',
      admins: ['u_nusrat'],
      memberCount: 18,
      cap: 30,
      trackTag: 'university',
      inviteCode: 'CB7K4M',
    );
    const g2 = StudyGroup(
      gid: 'g_night_owls',
      name: 'BUET Night Owls',
      description: 'Late-night deep focus sessions from 10 PM to 3 AM.',
      visibility: GroupVisibility.public,
      ownerUid: 'u_tahmid',
      admins: [],
      memberCount: 12,
      cap: 25,
      trackTag: 'university',
      inviteCode: 'OWL42X',
    );
    const g3 = StudyGroup(
      gid: 'g_calc_crew',
      name: 'Calculus Crew',
      description: 'MATH 159 & differential equations daily practice.',
      visibility: GroupVisibility.invite,
      ownerUid: 'u_sadia',
      admins: [],
      memberCount: 8,
      cap: 15,
      trackTag: 'university',
      inviteCode: 'CAL159',
    );

    _groups[g1.gid] = g1;
    _groups[g2.gid] = g2;
    _groups[g3.gid] = g3;

    _members[g1.gid] = [
      GroupMember(uid: 'u_rafi', role: GroupRole.owner, shareSubject: true, joinedAt: now.subtract(const Duration(days: 28))),
      GroupMember(uid: 'u_nusrat', role: GroupRole.admin, shareSubject: true, joinedAt: now.subtract(const Duration(days: 24))),
      GroupMember(uid: 'u_tahmid', role: GroupRole.member, shareSubject: true, joinedAt: now.subtract(const Duration(days: 19))),
      GroupMember(uid: 'u_sadia', role: GroupRole.member, shareSubject: true, joinedAt: now.subtract(const Duration(days: 15))),
      GroupMember(uid: 'u_farhan', role: GroupRole.member, joinedAt: now.subtract(const Duration(days: 11))),
      GroupMember(
        uid: 'u_tariqul',
        role: GroupRole.member,
        shareLive: false,
        shareSubject: false,
        joinedAt: now.subtract(const Duration(days: 9)),
      ),
      GroupMember(uid: 'u_maliha', role: GroupRole.member, joinedAt: now.subtract(const Duration(days: 6))),
    ];

    _members[g2.gid] = [
      GroupMember(uid: 'u_tahmid', role: GroupRole.owner, joinedAt: now.subtract(const Duration(days: 20))),
      GroupMember(uid: 'u_nafisa', role: GroupRole.member, joinedAt: now.subtract(const Duration(days: 10))),
    ];

    _members[g3.gid] = [
      GroupMember(uid: 'u_sadia', role: GroupRole.owner, joinedAt: now.subtract(const Duration(days: 14))),
      GroupMember(uid: 'u_rafi', role: GroupRole.member, joinedAt: now.subtract(const Duration(days: 12))),
    ];

    _live[g1.gid] = [
      LiveMemberState(
        uid: 'u_rafi',
        n: 'Rafi A.',
        presence: LivePresence(
          run: true,
          sub: 'EEE 101',
          sa: now.subtract(const Duration(minutes: 72, seconds: 44)),
          exp: now.add(const Duration(hours: 2)),
        ),
        totals: LiveTotals(d: 9000, dk: dk, w: 38400, wk: wk, m: 124000, mk: mk),
        streak: LiveStreak(s: 11, ls: dk),
      ),
      LiveMemberState(
        uid: 'u_nusrat',
        n: 'Nusrat J.',
        presence: LivePresence(
          run: true,
          sub: 'MATH 159',
          sa: now.subtract(const Duration(minutes: 48, seconds: 19)),
          exp: now.add(const Duration(hours: 2)),
        ),
        totals: LiveTotals(d: 7800, dk: dk, w: 34200, wk: wk, m: 98000, mk: mk),
        streak: LiveStreak(s: 9, ls: dk),
      ),
      LiveMemberState(
        uid: 'u_tahmid',
        n: 'Tahmid H.',
        presence: LivePresence(
          run: true,
          sub: 'CSE 109',
          sa: now.subtract(const Duration(minutes: 23, seconds: 5)),
          exp: now.add(const Duration(hours: 2)),
        ),
        totals: LiveTotals(d: 5400, dk: dk, w: 28800, wk: wk, m: 76000, mk: mk),
        streak: LiveStreak(s: 6, ls: dk),
      ),
      LiveMemberState(
        uid: 'u_sadia',
        n: 'Sadia K.',
        presence: LivePresence(
          run: true,
          sub: 'EEE 101',
          sa: now.subtract(const Duration(minutes: 125, seconds: 11)),
          exp: now.add(const Duration(hours: 1)),
        ),
        totals: LiveTotals(d: 4200, dk: dk, w: 24500, wk: wk, m: 64000, mk: mk),
        streak: LiveStreak(s: 4, ls: dk),
      ),
      LiveMemberState(
        uid: 'u_farhan',
        n: 'Farhan S.',
        presence: const LivePresence(run: false, sub: 'PHY 102'),
        lu: now.subtract(const Duration(hours: 2)),
        totals: LiveTotals(d: 3600, dk: dk, w: 19200, wk: wk, m: 51000, mk: mk),
        streak: LiveStreak(s: 3, ls: dk),
      ),
      LiveMemberState(
        uid: 'u_maliha',
        n: 'Maliha K.',
        presence: const LivePresence(run: false, sub: 'EEE 204'),
        lu: now.subtract(const Duration(hours: 3)),
        totals: LiveTotals(d: 1800, dk: dk, w: 14100, wk: wk, m: 42000, mk: mk),
        streak: LiveStreak(s: 2, ls: dk),
      ),
      LiveMemberState(
        uid: 'u_tariqul',
        n: 'Tariqul I.',
        presence: const LivePresence(run: false),
        lu: now.subtract(const Duration(hours: 5)),
        totals: LiveTotals(d: 2700, dk: dk, w: 12600, wk: wk, m: 33000, mk: mk),
        streak: LiveStreak(s: 5, ls: dk),
      ),
    ];

    _live[g2.gid] = [
      LiveMemberState(
        uid: 'u_nafisa',
        n: 'Nafisa S.',
        presence: LivePresence(
          run: true,
          sub: 'CSE 109',
          sa: now.subtract(const Duration(minutes: 34)),
          exp: now.add(const Duration(hours: 2)),
        ),
        totals: LiveTotals(d: 6300, dk: dk, w: 29200, wk: wk, m: 82000, mk: mk),
        streak: LiveStreak(s: 7, ls: dk),
      ),
    ];

    _live[g3.gid] = [
      LiveMemberState(
        uid: 'u_sadia',
        n: 'Sadia K.',
        presence: const LivePresence(run: false, sub: 'MATH 159'),
        lu: now.subtract(const Duration(hours: 1)),
        totals: LiveTotals(d: 4200, dk: dk, w: 21000, wk: wk, m: 60000, mk: mk),
        streak: LiveStreak(s: 4, ls: dk),
      ),
    ];

    _directory.addAll([
      const DirectoryGroupItem(
        gid: 'g_buet_adm',
        name: "BUET Admission '26",
        trackTag: 'admission',
        visibility: GroupVisibility.public,
        memberCount: 24,
        cap: 50,
        inviteCode: 'BUET26',
        description: 'Quiet focus circle for physics, chemistry & higher math prep.',
      ),
      const DirectoryGroupItem(
        gid: 'g_cse109',
        name: 'CSE 109 Problem Solvers',
        trackTag: 'university',
        visibility: GroupVisibility.invite,
        memberCount: 15,
        cap: 30,
        inviteCode: 'CSE109',
        description: 'Structured C/C++ & algorithms problem-set accountability.',
      ),
      const DirectoryGroupItem(
        gid: 'g_dhaka_med',
        name: 'Dhaka Med Aspirants',
        trackTag: 'admission',
        visibility: GroupVisibility.public,
        memberCount: 31,
        cap: 50,
        inviteCode: 'DMED26',
        description: 'Biology & general knowledge daily revision cohort.',
      ),
    ]);

    _joinRequests['g_eee24'] = [
      JoinRequest(
        uid: 'u_req_1',
        displayName: 'Zayed R.',
        trackTag: 'university',
        requestedAt: now.subtract(const Duration(minutes: 18)),
      ),
    ];
  }

  void _ensureSimTimer() {
    if (!enableSimulation || _simTimer != null) return;
    _simTimer = Timer.periodic(const Duration(seconds: 12), (_) {
      _simStep++;
      final list = _live['g_eee24'];
      if (list == null) return;
      final now = DateTime.now();
      final idx = list.indexWhere((m) => m.uid == 'u_farhan');
      if (idx >= 0) {
        final target = list[idx];
        final startRun = _simStep.isOdd;
        list[idx] = LiveMemberState(
          uid: target.uid,
          n: target.n,
          presence: startRun
              ? LivePresence(
                  run: true,
                  sub: 'PHY 102',
                  sa: now,
                  exp: now.add(const Duration(hours: 2)),
                )
              : const LivePresence(run: false, sub: 'PHY 102'),
          totals: target.totals,
          streak: target.streak,
          lu: now,
        );
      }
      for (final entry in _controllers.entries) {
        if (!entry.value.isClosed) {
          entry.value.add(List<LiveMemberState>.from(_live[entry.key] ?? const []));
        }
      }
    });
  }

  void dispose() {
    _simTimer?.cancel();
    _simTimer = null;
    for (final c in _controllers.values) {
      c.close();
    }
    _controllers.clear();
  }

  @override
  Future<List<StudyGroup>> getMyGroups(List<String> groupIds) async {
    if (mode == MockGroupsMode.loading) {
      await Future<void>.delayed(const Duration(seconds: 2));
    }
    if (mode == MockGroupsMode.empty) return const [];
    if (groupIds.isEmpty) return [_groups['g_eee24']!, _groups['g_night_owls']!, _groups['g_calc_crew']!];
    return groupIds.map((id) => _groups[id]).whereType<StudyGroup>().toList();
  }

  @override
  Future<StudyGroup> createGroup({
    required String uid,
    required String displayName,
    required String name,
    String description = '',
    GroupVisibility visibility = GroupVisibility.invite,
    int cap = 30,
    String trackTag = '',
    List<String> currentGroupIds = const [],
  }) async {
    final nameKey = StudyGroup.normalizeNameKey(name);
    if (_groups.values.any((g) => !g.deleted && StudyGroup.normalizeNameKey(g.name) == nameKey)) {
      throw StateError('A group with this name already exists.');
    }
    final gid = 'g_mock_${DateTime.now().millisecondsSinceEpoch}';
    final group = StudyGroup(
      gid: gid,
      name: name.trim(),
      description: description.trim(),
      visibility: visibility,
      ownerUid: uid,
      memberCount: 1,
      cap: cap.clamp(2, 50),
      trackTag: StudyGroup.normalizeTrackTag(trackTag),
      inviteCode: 'NEW${gid.substring(gid.length - 4)}',
    );
    _groups[gid] = group;
    _directory.add(DirectoryGroupItem(
      gid: group.gid,
      name: group.name,
      description: group.description,
      trackTag: group.trackTag,
      visibility: group.visibility,
      memberCount: 1,
      cap: group.cap,
      inviteCode: group.inviteCode,
    ));
    _members[gid] = [GroupMember(uid: uid, role: GroupRole.owner, joinedAt: DateTime.now())];
    final now = DateTime.now();
    _live[gid] = [
      LiveMemberState(
        uid: uid,
        n: displayName.isEmpty ? 'You' : displayName,
        totals: LiveTotals(
          d: 0,
          dk: StudyClock.dayKey(now),
          w: 0,
          wk: StudyClock.weekKey(now),
          m: 0,
          mk: StudyClock.monthKey(now),
        ),
      ),
    ];
    return group;
  }

  @override
  Future<StudyGroup> joinByInviteCode({
    required String uid,
    required String displayName,
    required String rawCode,
    String userTrackTag = '',
    List<String> currentGroupIds = const [],
    PersonalStatsSummary? statsSummary,
  }) async {
    final norm = rawCode.trim().toUpperCase().replaceAll('-', '');
    final found = _groups.values.firstWhere(
      (g) => g.inviteCode.toUpperCase() == norm,
      orElse: () => _groups['g_eee24']!,
    );
    return joinByGroupId(
      uid: uid,
      displayName: displayName,
      gid: found.gid,
      userTrackTag: userTrackTag,
      viaInviteCode: true,
      currentGroupIds: currentGroupIds,
      statsSummary: statsSummary,
    );
  }

  @override
  Future<StudyGroup> joinByGroupId({
    required String uid,
    required String displayName,
    required String gid,
    String userTrackTag = '',
    bool viaInviteCode = false,
    List<String> currentGroupIds = const [],
    PersonalStatsSummary? statsSummary,
  }) async {
    final existing = _groups[gid];
    if (existing != null) {
      if (!StudyGroup.isTrackEligible(groupTrackTag: existing.trackTag, userTrackTag: userTrackTag)) {
        throw StateError('This group is locked to ${StudyGroup.trackDisplayLabel(existing.trackTag)} students.');
      }
      if (existing.visibility == GroupVisibility.invite && !viaInviteCode) {
        throw StateError('This group is invite-only. Request to join or enter an invite code.');
      }
      _members.putIfAbsent(gid, () => []).add(
            GroupMember(uid: uid, role: GroupRole.member, joinedAt: DateTime.now()),
          );
      return existing;
    }
    final dirItem = _directory.firstWhere(
      (d) => d.gid == gid,
      orElse: () => _directory.first,
    );
    if (!StudyGroup.isTrackEligible(groupTrackTag: dirItem.trackTag, userTrackTag: userTrackTag)) {
      throw StateError('This group is locked to ${StudyGroup.trackDisplayLabel(dirItem.trackTag)} students.');
    }
    if (dirItem.visibility == GroupVisibility.invite && !viaInviteCode) {
      throw StateError('This group is invite-only. Request to join or enter an invite code.');
    }
    final created = StudyGroup(
      gid: dirItem.gid,
      name: dirItem.name,
      description: dirItem.description,
      visibility: dirItem.visibility,
      ownerUid: 'u_rafi',
      memberCount: dirItem.memberCount + 1,
      cap: dirItem.cap,
      trackTag: dirItem.trackTag,
      inviteCode: dirItem.inviteCode,
    );
    _groups[created.gid] = created;
    _live[created.gid] = _live['g_eee24'] ?? const [];
    return created;
  }

  @override
  Future<void> leaveGroup({required String gid, required String uid, int shardCount = 1}) async {
    _members[gid]?.removeWhere((m) => m.uid == uid);
    _live[gid]?.removeWhere((m) => m.uid == uid);
    _controllers[gid]?.add(List<LiveMemberState>.from(_live[gid] ?? const []));
  }

  @override
  Future<void> kickMember({required String gid, required String targetUid, int shardCount = 1}) async {
    await leaveGroup(gid: gid, uid: targetUid);
  }

  @override
  Future<void> updateMemberRole({
    required String gid,
    required String targetUid,
    required GroupRole role,
  }) async {
    final list = _members[gid];
    if (list == null) return;
    final idx = list.indexWhere((m) => m.uid == targetUid);
    if (idx >= 0) {
      final old = list[idx];
      list[idx] = GroupMember(
        uid: old.uid,
        role: role,
        joinedAt: old.joinedAt,
        shareLive: old.shareLive,
        shareSubject: old.shareSubject,
        shareStreak: old.shareStreak,
      );
    }
  }

  @override
  Future<StudyGroup> updateGroupSettings({
    required String gid,
    String? description,
    List<String>? rules,
    GroupVisibility? visibility,
    int? cap,
    bool rotateInviteCode = false,
  }) async {
    final old = _groups[gid]!;
    final updated = StudyGroup(
      gid: old.gid,
      name: old.name,
      description: description ?? old.description,
      visibility: visibility ?? old.visibility,
      ownerUid: old.ownerUid,
      admins: old.admins,
      memberCount: old.memberCount,
      cap: (cap ?? old.cap).clamp(2, 50),
      trackTag: old.trackTag,
      inviteCode: rotateInviteCode ? 'ROT${DateTime.now().millisecond.toString().padLeft(3, '0')}' : old.inviteCode,
      rules: rules ?? old.rules,
      deleted: old.deleted,
      rev: old.rev + 1,
      shardCount: old.shardCount,
      createdAt: old.createdAt,
    );
    _groups[gid] = updated;
    return updated;
  }

  @override
  Future<void> softDeleteGroup({required String gid}) async {
    _groups.remove(gid);
    _directory.removeWhere((d) => d.gid == gid);
  }

  @override
  Future<void> requestToJoin({
    required String gid,
    required String uid,
    required String displayName,
    required String userTrackTag,
  }) async {
    final list = _joinRequests.putIfAbsent(gid, () => []);
    list.removeWhere((r) => r.uid == uid);
    list.add(JoinRequest(
      uid: uid,
      displayName: displayName,
      trackTag: userTrackTag,
      requestedAt: DateTime.now(),
    ));
  }

  @override
  Future<void> cancelJoinRequest({required String gid, required String uid}) async {
    _joinRequests[gid]?.removeWhere((r) => r.uid == uid);
  }

  @override
  Future<List<JoinRequest>> getJoinRequests(String gid) async {
    return List<JoinRequest>.from(_joinRequests[gid] ?? const []);
  }

  @override
  Future<bool> hasPendingJoinRequest({required String gid, required String uid}) async {
    return (_joinRequests[gid] ?? const []).any((r) => r.uid == uid);
  }

  @override
  Future<void> acceptJoinRequest({
    required String gid,
    required String targetUid,
    required String displayName,
    int shardCount = 1,
    int cap = 30,
  }) async {
    _joinRequests[gid]?.removeWhere((r) => r.uid == targetUid);
    _members.putIfAbsent(gid, () => []).add(
          GroupMember(uid: targetUid, role: GroupRole.member, joinedAt: DateTime.now()),
        );
    final now = DateTime.now();
    _live.putIfAbsent(gid, () => []).add(
          LiveMemberState(
            uid: targetUid,
            n: displayName,
            totals: LiveTotals(
              d: 0,
              dk: StudyClock.dayKey(now),
              w: 0,
              wk: StudyClock.weekKey(now),
              m: 0,
              mk: StudyClock.monthKey(now),
            ),
          ),
        );
  }

  @override
  Future<void> rejectJoinRequest({required String gid, required String targetUid}) async {
    _joinRequests[gid]?.removeWhere((r) => r.uid == targetUid);
  }

  @override
  Future<void> updatePrivacyFlags({
    required String gid,
    required String uid,
    required bool shareLive,
    required bool shareSubject,
    required bool shareStreak,
  }) async {
    final list = _members[gid];
    if (list == null) return;
    final idx = list.indexWhere((m) => m.uid == uid);
    if (idx >= 0) {
      final old = list[idx];
      list[idx] = GroupMember(
        uid: old.uid,
        role: old.role,
        joinedAt: old.joinedAt,
        shareLive: shareLive,
        shareSubject: shareSubject,
        shareStreak: shareStreak,
      );
    }
  }

  @override
  Future<PersonalStatsSummary> getPersonalStatsSummary(String uid) async {
    final now = DateTime.now();
    return PersonalStatsSummary(
      d: 8040, // 2h 14m
      dk: StudyClock.dayKey(now),
      w: 53700, // 14h 55m
      wk: StudyClock.weekKey(now),
      m: 142000,
      mk: StudyClock.monthKey(now),
      s: 6,
      ls: StudyClock.dayKey(now),
    );
  }

  @override
  Future<void> savePersonalStatsSummary(String uid, PersonalStatsSummary summary) async {}

  @override
  Future<List<LiveMemberState>> getGroupLiveSnapshotOnce(String gid) async {
    if (mode == MockGroupsMode.empty) return const [];
    return List<LiveMemberState>.from(_live[gid] ?? _live['g_eee24'] ?? const []);
  }

  @override
  Stream<List<LiveMemberState>> watchLiveMembers(String gid) async* {
    _ensureSimTimer();
    yield List<LiveMemberState>.from(_live[gid] ?? const []);
    final ctrl = _controllers.putIfAbsent(gid, () => StreamController<List<LiveMemberState>>.broadcast());
    yield* ctrl.stream;
  }

  @override
  Future<List<GroupMember>> getGroupMembers(String gid) async {
    return List<GroupMember>.from(_members[gid] ?? const []);
  }

  @override
  Future<List<DirectoryGroupItem>> browsePublicDirectory({String trackTag = ''}) async {
    if (trackTag.isEmpty) return List<DirectoryGroupItem>.from(_directory);
    return _directory.where((d) => d.trackTag == trackTag || d.trackTag.isEmpty).toList();
  }

  @override
  Future<void> reportGroup({
    required String gid,
    required String reporterUid,
    required String reason,
  }) async {}

  @override
  Future<void> repairGroupEntriesFromSummary({
    required String uid,
    required String displayName,
    required List<String> groupIds,
  }) async {}
}
