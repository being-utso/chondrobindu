import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/user_profile_provider.dart';
import '../models/study_group_models.dart';
import '../repositories/groups_repository.dart';

final groupsRepositoryProvider = Provider<GroupsRepository>(
  (ref) => GroupsRepository(),
);

/// Cached list of the user's joined study groups (no background listeners).
final myGroupsProvider = FutureProvider<List<StudyGroup>>((ref) async {
  final profile = ref.watch(userProfileProvider);
  if (!profile.isLoaded || profile.groupIds.isEmpty) return const [];
  return ref.read(groupsRepositoryProvider).getMyGroups(profile.groupIds);
});

/// Group IDs currently toggled ON for live broadcasting from the Timer screen.
/// Defaults to all joined groups when null.
final broadcastGroupIdsProvider = StateProvider<Set<String>?>((ref) => null);

/// Helper resolving which group IDs the timer should broadcast to.
final activeBroadcastGroupIdsProvider = Provider<List<String>>((ref) {
  final profile = ref.watch(userProfileProvider);
  final selected = ref.watch(broadcastGroupIdsProvider);
  if (selected == null) return profile.groupIds;
  return profile.groupIds.where((id) => selected.contains(id)).toList();
});

/// Currently visible group in the Groups screen (controls single live listener).
final activeGroupIdProvider = StateProvider<String?>((ref) => null);

/// Live stream attached ONLY to [activeGroupIdProvider] while Groups screen is visible.
final activeGroupLiveMembersProvider =
    StreamProvider.family<List<LiveMemberState>, String>((ref, gid) {
  if (gid.isEmpty) return Stream.value(const []);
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

/// Cached personal stats summary (`users/{uid}/stats/summary`).
final personalStatsSummaryProvider = FutureProvider<PersonalStatsSummary>((ref) async {
  final profile = ref.watch(userProfileProvider);
  if (!profile.isLoaded || profile.uid.isEmpty) return const PersonalStatsSummary();
  return ref.read(groupsRepositoryProvider).getPersonalStatsSummary(profile.uid);
});
