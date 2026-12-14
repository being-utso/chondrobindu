import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/user_profile_provider.dart';
import '../config/groups_remote_config.dart';
import '../models/study_group_models.dart';
import '../repositories/groups_repository.dart';
import '../repositories/i_groups_repository.dart';
import '../repositories/mock_groups_repository.dart';

/// Layer 1 mock state mode (normal, empty, loading, offline, limited).
final mockGroupsModeProvider = StateProvider<MockGroupsMode>((ref) => MockGroupsMode.normal);

/// Whether to use the Layer 1 in-memory mock instead of Cloud Firestore.
/// Automatically `false` when Firebase is initialized (Layer 2 production),
/// and `true` in unit/widget tests without Firebase.
final useMockGroupsProvider = StateProvider<bool>((ref) => Firebase.apps.isEmpty);

/// Tracks whether the app is currently in the foreground so live listeners detach on blur/background.
final groupsForegroundProvider = StateProvider<bool>((ref) => true);

/// Simulated offline flag for Layer 1 review (or connectivity fallback).
final groupsOfflineProvider = StateProvider<bool>((ref) => false);

final groupsRepositoryProvider = Provider<IGroupsRepository>((ref) {
  final useMock = ref.watch(useMockGroupsProvider);
  if (useMock) {
    final mode = ref.watch(mockGroupsModeProvider);
    final repo = MockGroupsRepository(mode: mode);
    ref.onDispose(repo.dispose);
    return repo;
  }
  return GroupsRepository();
});

final _didVerifyUserGroupIdsProvider = StateProvider<bool>((ref) => false);

/// Cached list of the user's joined study groups (no background listeners).
final myGroupsProvider = FutureProvider<List<StudyGroup>>((ref) async {
  final profile = ref.watch(userProfileProvider);
  final repo = ref.watch(groupsRepositoryProvider);
  if (repo is MockGroupsRepository) {
    return repo.getMyGroups(profile.groupIds);
  }
  if (repo is GroupsRepository) {
    final authUid = Firebase.apps.isNotEmpty ? (FirebaseAuth.instance.currentUser?.uid ?? '') : '';
    final uid = profile.uid.isNotEmpty ? profile.uid : authUid;
    var ids = profile.groupIds;
    if (ids.isEmpty && !ref.read(_didVerifyUserGroupIdsProvider) && uid.isNotEmpty) {
      ref.read(_didVerifyUserGroupIdsProvider.notifier).state = true;
      final fetched = await repo.fetchUserGroupIdsOnce(uid);
      if (fetched.isNotEmpty) {
        ids = fetched;
        ref.read(userProfileProvider.notifier).setGroupIds(fetched);
      }
    }
    if (ids.isEmpty) return const [];
    final res = await repo.fetchAndPruneMyGroups(uid: uid, groupIds: ids);
    if (res.staleIds.isNotEmpty) {
      ref.read(userProfileProvider.notifier).setGroupIds(res.active.map((g) => g.gid).toList());
    }
    return res.active;
  }
  if (!profile.isLoaded || profile.groupIds.isEmpty) return const [];
  return repo.getMyGroups(profile.groupIds);
});

/// Optimistic in-memory overrides so create/join/delete reflect immediately
/// without waiting for a full reload or flashing a loading skeleton.
final optimisticAddedGroupsProvider = StateProvider<Map<String, StudyGroup>>((ref) => const {});
final optimisticRemovedGroupIdsProvider = StateProvider<Set<String>>((ref) => const {});

void applyOptimisticGroupAdded(WidgetRef ref, StudyGroup group) {
  final removed = Set<String>.from(ref.read(optimisticRemovedGroupIdsProvider))
    ..remove(group.gid);
  ref.read(optimisticRemovedGroupIdsProvider.notifier).state = removed;
  final added = Map<String, StudyGroup>.from(ref.read(optimisticAddedGroupsProvider));
  added[group.gid] = group;
  ref.read(optimisticAddedGroupsProvider.notifier).state = added;
}

void applyOptimisticGroupRemoved(WidgetRef ref, String gid) {
  final added = Map<String, StudyGroup>.from(ref.read(optimisticAddedGroupsProvider))
    ..remove(gid);
  ref.read(optimisticAddedGroupsProvider.notifier).state = added;
  final removed = Set<String>.from(ref.read(optimisticRemovedGroupIdsProvider))
    ..add(gid);
  ref.read(optimisticRemovedGroupIdsProvider.notifier).state = removed;
}

/// Synchronously merges [myGroupsProvider] with optimistic in-memory adds/removals.
final resolvedMyGroupsProvider = Provider<List<StudyGroup>>((ref) {
  final base = ref.watch(myGroupsProvider).valueOrNull ?? const <StudyGroup>[];
  final added = ref.watch(optimisticAddedGroupsProvider);
  final removed = ref.watch(optimisticRemovedGroupIdsProvider);
  final result = <StudyGroup>[];
  final seen = <String>{};
  for (final g in base) {
    if (removed.contains(g.gid)) continue;
    seen.add(g.gid);
    result.add(added[g.gid] ?? g);
  }
  for (final g in added.values) {
    if (!removed.contains(g.gid) && !seen.contains(g.gid)) {
      result.add(g);
    }
  }
  return result;
});

/// Group IDs currently toggled ON for live broadcasting from the Timer screen.
/// Defaults to all joined groups when null.
final broadcastGroupIdsProvider = StateProvider<Set<String>?>((ref) => null);

/// Helper resolving which group IDs the timer should broadcast to.
/// Defaults up to [GroupsRemoteConfig.maxActiveBroadcastGroups] (15).
final activeBroadcastGroupIdsProvider = Provider<List<String>>((ref) {
  final profile = ref.watch(userProfileProvider);
  final selected = ref.watch(broadcastGroupIdsProvider);
  final maxBroadcasts = GroupsRemoteConfig.instance.maxActiveBroadcastGroups;
  final list = selected == null
      ? profile.groupIds
      : profile.groupIds.where((id) => selected.contains(id)).toList();
  return list.take(maxBroadcasts).toList();
});

/// Currently visible group in the Groups screen (controls single live listener).
final activeGroupIdProvider = StateProvider<String?>((ref) => null);

/// Live stream attached ONLY to [activeGroupIdProvider] while the Groups UI is
/// visible and the app is foregrounded; `.autoDispose` cancels on close/unmount.
final activeGroupLiveMembersProvider =
    StreamProvider.autoDispose.family<List<LiveMemberState>, String>((ref, gid) {
  final isForeground = ref.watch(groupsForegroundProvider);
  if (gid.isEmpty || !isForeground) return Stream.value(const []);
  return ref.read(groupsRepositoryProvider).watchLiveMembers(gid);
});

/// Locally blocked member UIDs (hidden in Live and Leaderboard views, $0 cost).
final blockedGroupUserIdsProvider = StateProvider<Set<String>>((ref) => const {});

/// Controls whether the Study Groups slide-over panel or mobile layer is open.
final groupsPanelOpenProvider = StateProvider<bool>((ref) => false);

/// Controls whether the full `/groups` workspace route is currently active.
final groupsWorkspaceActiveProvider = StateProvider<bool>((ref) => false);

/// Controls whether Insights opens directly to its embedded Groups sub-tab.
final insightsShowGroupsProvider = StateProvider<bool>((ref) => false);

/// Optional deep-linked invite code to pre-fill Join dialog in Insights -> Groups.
final pendingGroupInviteCodeProvider = StateProvider<String?>((ref) => null);

/// Cached live members for the user's top group (used on Home & Timer, zero live listeners).
final cachedTopGroupLiveMembersProvider = FutureProvider<List<LiveMemberState>>((ref) async {
  final groups = await ref.watch(myGroupsProvider.future);
  if (groups.isEmpty) return const [];
  return ref.read(groupsRepositoryProvider).getGroupLiveSnapshotOnce(groups.first.gid);
});

/// Cached live snapshots for up to 3 joined groups on Home (get() only, zero live listeners).
final cachedTopGroupsSnapshotsProvider =
    FutureProvider<Map<String, List<LiveMemberState>>>((ref) async {
  final groups = ref.watch(resolvedMyGroupsProvider);
  if (groups.isEmpty) return const {};
  final repo = ref.read(groupsRepositoryProvider);
  final target = groups.take(3).toList();
  final entries = await Future.wait(
    target.map((g) async {
      try {
        final members = await repo.getGroupLiveSnapshotOnce(g.gid);
        return MapEntry(g.gid, members);
      } catch (_) {
        return MapEntry(g.gid, const <LiveMemberState>[]);
      }
    }),
  );
  return Map<String, List<LiveMemberState>>.fromEntries(entries);
});

/// Cached single-group snapshot for Insights -> Groups (1 get() read per group,
/// kept cached across Day/Week/Month and group switches for instant UI updates).
final insightsGroupSnapshotProvider =
    FutureProvider.family<List<LiveMemberState>, String>((ref, gid) async {
  if (gid.isEmpty) return const [];
  final repo = ref.read(groupsRepositoryProvider);
  if (repo is GroupsRepository) {
    return repo.getGroupLiveSnapshotOnce(gid, rethrowOnError: true);
  }
  return repo.getGroupLiveSnapshotOnce(gid);
});

/// Cached personal stats summary (`users/{uid}/stats/summary`).
final personalStatsSummaryProvider = FutureProvider<PersonalStatsSummary>((ref) async {
  final profile = ref.watch(userProfileProvider);
  if (!profile.isLoaded || profile.uid.isEmpty) return const PersonalStatsSummary();
  return ref.read(groupsRepositoryProvider).getPersonalStatsSummary(profile.uid);
});
