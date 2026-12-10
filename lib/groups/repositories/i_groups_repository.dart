import '../models/study_group_models.dart';

/// Abstract repository contract for YPT-style Study Groups.
/// Layer 1 UI builds against this interface via [MockGroupsRepository];
/// Layer 2 swaps in [GroupsRepository] backed by Cloud Firestore.
abstract class IGroupsRepository {
  Future<StudyGroup> createGroup({
    required String uid,
    required String displayName,
    required String name,
    String description = '',
    GroupVisibility visibility = GroupVisibility.invite,
    int cap = 30,
    String trackTag = '',
    List<String> currentGroupIds = const [],
  });

  Future<StudyGroup> joinByInviteCode({
    required String uid,
    required String displayName,
    required String rawCode,
    List<String> currentGroupIds = const [],
    PersonalStatsSummary? statsSummary,
  });

  Future<StudyGroup> joinByGroupId({
    required String uid,
    required String displayName,
    required String gid,
    List<String> currentGroupIds = const [],
    PersonalStatsSummary? statsSummary,
  });

  Future<void> leaveGroup({
    required String gid,
    required String uid,
    int shardCount = 1,
  });

  Future<void> kickMember({
    required String gid,
    required String targetUid,
    int shardCount = 1,
  });

  Future<void> updateMemberRole({
    required String gid,
    required String targetUid,
    required GroupRole role,
  });

  Future<void> softDeleteGroup({
    required String gid,
  });

  Future<void> updatePrivacyFlags({
    required String gid,
    required String uid,
    required bool shareLive,
    required bool shareSubject,
    required bool shareStreak,
  });

  Future<List<StudyGroup>> getMyGroups(List<String> groupIds);

  Future<PersonalStatsSummary> getPersonalStatsSummary(String uid);

  Future<void> savePersonalStatsSummary(String uid, PersonalStatsSummary summary);

  Future<List<LiveMemberState>> getGroupLiveSnapshotOnce(String gid);

  Stream<List<LiveMemberState>> watchLiveMembers(String gid);

  Future<List<GroupMember>> getGroupMembers(String gid);

  Future<List<DirectoryGroupItem>> browsePublicDirectory({String trackTag = ''});

  Future<void> reportGroup({
    required String gid,
    required String reporterUid,
    required String reason,
  });

  Future<void> repairGroupEntriesFromSummary({
    required String uid,
    required String displayName,
    required List<String> groupIds,
  });
}
