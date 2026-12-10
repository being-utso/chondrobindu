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
    String userTrackTag = '',
    List<String> currentGroupIds = const [],
    PersonalStatsSummary? statsSummary,
  });

  Future<StudyGroup> joinByGroupId({
    required String uid,
    required String displayName,
    required String gid,
    String userTrackTag = '',
    bool viaInviteCode = false,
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

  Future<StudyGroup> updateGroupSettings({
    required String gid,
    String? description,
    List<String>? rules,
    GroupVisibility? visibility,
    int? cap,
    bool rotateInviteCode = false,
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

  Future<void> requestToJoin({
    required String gid,
    required String uid,
    required String displayName,
    required String userTrackTag,
  });

  Future<void> cancelJoinRequest({
    required String gid,
    required String uid,
  });

  Future<List<JoinRequest>> getJoinRequests(String gid);

  Future<bool> hasPendingJoinRequest({
    required String gid,
    required String uid,
  });

  Future<void> acceptJoinRequest({
    required String gid,
    required String targetUid,
    required String displayName,
    int shardCount = 1,
    int cap = 30,
  });

  Future<void> rejectJoinRequest({
    required String gid,
    required String targetUid,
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
