import 'package:cloud_firestore/cloud_firestore.dart';
import '../utils/study_clock.dart';

enum GroupVisibility {
  public,
  invite;

  static GroupVisibility fromString(String? value) {
    return value == 'public' ? GroupVisibility.public : GroupVisibility.invite;
  }
}

enum GroupRole {
  owner,
  admin,
  member;

  static GroupRole fromString(String? value) {
    switch (value) {
      case 'owner':
        return GroupRole.owner;
      case 'admin':
        return GroupRole.admin;
      default:
        return GroupRole.member;
    }
  }
}

/// Core study group metadata at `groups/{gid}`.
class StudyGroup {
  final String gid;
  final String name;
  final String description;
  final GroupVisibility visibility;
  final String ownerUid;
  final List<String> admins;
  final int memberCount;
  final int cap;
  final String trackTag; // '', 'university', 'college', 'admission'
  final String inviteCode;
  final List<String> rules;
  final bool deleted;
  final int rev;
  final int shardCount;
  final DateTime? createdAt;

  static const List<String> defaultRules = [
    'Log genuine focused study sessions only.',
    'Tag your active course or subject before starting.',
    'Quiet accountability space — display names only, zero chat.',
  ];

  const StudyGroup({
    required this.gid,
    required this.name,
    this.description = '',
    this.visibility = GroupVisibility.invite,
    required this.ownerUid,
    this.admins = const [],
    this.memberCount = 1,
    this.cap = 30,
    this.trackTag = '',
    required this.inviteCode,
    this.rules = const [],
    this.deleted = false,
    this.rev = 1,
    this.shardCount = 1,
    this.createdAt,
  });

  List<String> get effectiveRules => rules.isNotEmpty ? rules : defaultRules;

  /// URL-safe, case-insensitive normalized key for `group_names/{nameKey}`.
  static String normalizeNameKey(String name) {
    final trimmed = name.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
    var slug = trimmed
        .replaceAll(RegExp(r'[^a-z0-9_-]+'), '-')
        .replaceAll(RegExp(r'-+'), '-')
        .replaceAll(RegExp(r'^-|-$'), '');
    if (slug.isEmpty) {
      slug = 'g_${trimmed.codeUnits.fold<int>(0, (a, b) => (a * 31 + b) & 0x7fffffff)}';
    }
    return slug.length > 80 ? slug.substring(0, 80) : slug;
  }

  static String normalizeTrackTag(String? raw) {
    final v = (raw ?? '').trim().toLowerCase();
    if (v == 'university') return 'university';
    if (v == 'college' || v == 'hsc') return 'college';
    if (v == 'admission') return 'admission';
    return '';
  }

  static String trackDisplayLabel(String? raw) {
    switch (normalizeTrackTag(raw)) {
      case 'university':
        return 'University';
      case 'college':
        return 'College / HSC';
      case 'admission':
        return 'Admission';
      default:
        return 'All Tracks';
    }
  }

  static bool isTrackEligible({
    required String groupTrackTag,
    required String userTrackTag,
  }) {
    final g = normalizeTrackTag(groupTrackTag);
    if (g.isEmpty) return true;
    return g == normalizeTrackTag(userTrackTag);
  }

  bool isAdmin(String uid) => uid == ownerUid || admins.contains(uid);

  factory StudyGroup.fromMap(String gid, Map<String, dynamic> map) {
    final rawAdmins = map['admins'];
    final admins = rawAdmins is List
        ? rawAdmins.whereType<String>().toList()
        : const <String>[];
    final rawRules = map['rules'];
    final rules = rawRules is List
        ? rawRules.whereType<String>().map((s) => s.trim()).where((s) => s.isNotEmpty).toList()
        : const <String>[];
    final created = map['createdAt'];
    return StudyGroup(
      gid: gid,
      name: (map['name'] as String? ?? '').trim(),
      description: (map['description'] as String? ?? '').trim(),
      visibility: GroupVisibility.fromString(map['visibility'] as String?),
      ownerUid: map['ownerUid'] as String? ?? '',
      admins: admins,
      memberCount: (map['memberCount'] as num?)?.toInt() ?? 0,
      cap: ((map['cap'] as num?)?.toInt() ?? 30).clamp(2, 50),
      trackTag: normalizeTrackTag(map['trackTag'] as String?),
      inviteCode: (map['inviteCode'] as String? ?? '').trim().toUpperCase(),
      rules: rules,
      deleted: map['deleted'] as bool? ?? false,
      rev: (map['rev'] as num?)?.toInt() ?? 1,
      shardCount: ((map['shardCount'] as num?)?.toInt() ?? 1).clamp(1, 8),
      createdAt: _parseTimestamp(created),
    );
  }

  Map<String, dynamic> toMap({bool isCreate = false}) {
    return {
      'name': name,
      'description': description,
      'visibility': visibility.name,
      'ownerUid': ownerUid,
      'admins': admins,
      'memberCount': memberCount,
      'cap': cap.clamp(2, 50),
      'trackTag': trackTag,
      'inviteCode': inviteCode,
      if (rules.isNotEmpty) 'rules': rules,
      'deleted': deleted,
      'rev': rev,
      'shardCount': shardCount,
      if (isCreate) 'createdAt': FieldValue.serverTimestamp(),
    };
  }
}

/// Member document at `groups/{gid}/members/{uid}`.
class GroupMember {
  final String uid;
  final GroupRole role;
  final DateTime? joinedAt;
  final bool shareLive;
  final bool shareSubject;
  final bool shareStreak;

  const GroupMember({
    required this.uid,
    this.role = GroupRole.member,
    this.joinedAt,
    this.shareLive = true,
    this.shareSubject = false, // Opt-in by default for under-18 privacy
    this.shareStreak = true,
  });

  factory GroupMember.fromMap(String uid, Map<String, dynamic> map) {
    final joined = map['joinedAt'];
    return GroupMember(
      uid: uid,
      role: GroupRole.fromString(map['role'] as String?),
      joinedAt: joined is Timestamp ? joined.toDate() : null,
      shareLive: map['shareLive'] as bool? ?? true,
      shareSubject: map['shareSubject'] as bool? ?? false,
      shareStreak: map['shareStreak'] as bool? ?? true,
    );
  }

  Map<String, dynamic> toMap({bool isCreate = false}) {
    return {
      'role': role.name,
      if (isCreate) 'joinedAt': FieldValue.serverTimestamp(),
      'shareLive': shareLive,
      'shareSubject': shareSubject,
      'shareStreak': shareStreak,
    };
  }

  GroupMember copyWith({
    GroupRole? role,
    bool? shareLive,
    bool? shareSubject,
    bool? shareStreak,
  }) {
    return GroupMember(
      uid: uid,
      role: role ?? this.role,
      joinedAt: joinedAt,
      shareLive: shareLive ?? this.shareLive,
      shareSubject: shareSubject ?? this.shareSubject,
      shareStreak: shareStreak ?? this.shareStreak,
    );
  }
}

class LivePresence {
  final bool run;
  final String sub;
  final DateTime? sa;
  final DateTime? exp;

  const LivePresence({
    this.run = false,
    this.sub = '',
    this.sa,
    this.exp,
  });

  factory LivePresence.fromMap(Map<String, dynamic>? map) {
    if (map == null) return const LivePresence();
    return LivePresence(
      run: map['run'] as bool? ?? false,
      sub: (map['sub'] as String? ?? '').trim(),
      sa: _parseTimestamp(map['sa']),
      exp: _parseTimestamp(map['exp']),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'run': run,
      'sub': sub,
      'sa': sa != null ? Timestamp.fromDate(sa!) : null,
      'exp': exp != null ? Timestamp.fromDate(exp!) : null,
    };
  }
}

class LiveTotals {
  final int d;
  final String dk;
  final int w;
  final String wk;
  final int m;
  final String mk;

  const LiveTotals({
    this.d = 0,
    this.dk = '',
    this.w = 0,
    this.wk = '',
    this.m = 0,
    this.mk = '',
  });

  factory LiveTotals.fromMap(Map<String, dynamic>? map) {
    if (map == null) return const LiveTotals();
    return LiveTotals(
      d: (map['d'] as num?)?.toInt() ?? 0,
      dk: map['dk'] as String? ?? '',
      w: (map['w'] as num?)?.toInt() ?? 0,
      wk: map['wk'] as String? ?? '',
      m: (map['m'] as num?)?.toInt() ?? 0,
      mk: map['mk'] as String? ?? '',
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'd': d,
      'dk': dk,
      'w': w,
      'wk': wk,
      'm': m,
      'mk': mk,
    };
  }
}

class LiveStreak {
  final int s;
  final String ls;

  const LiveStreak({this.s = 0, this.ls = ''});

  factory LiveStreak.fromMap(Map<String, dynamic>? map) {
    if (map == null) return const LiveStreak();
    return LiveStreak(
      s: (map['s'] as num?)?.toInt() ?? 0,
      ls: map['ls'] as String? ?? '',
    );
  }

  Map<String, dynamic> toMap() => {'s': s, 'ls': ls};
}

/// Top-level field inside `groups/{gid}/live/state` (or `state_{k}`).
class LiveMemberState {
  final String uid;
  final String n; // Display name only (privacy-safe)
  final LivePresence presence;
  final LiveTotals totals;
  final LiveStreak streak;
  final DateTime? lu;

  const LiveMemberState({
    required this.uid,
    required this.n,
    this.presence = const LivePresence(),
    this.totals = const LiveTotals(),
    this.streak = const LiveStreak(),
    this.lu,
  });

  factory LiveMemberState.fromMap(String uid, Map<String, dynamic> map) {
    return LiveMemberState(
      uid: uid,
      n: (map['n'] as String? ?? 'Student').trim(),
      presence: LivePresence.fromMap(map['presence'] as Map<String, dynamic>?),
      totals: LiveTotals.fromMap(map['totals'] as Map<String, dynamic>?),
      streak: LiveStreak.fromMap(map['streak'] as Map<String, dynamic>?),
      lu: _parseTimestamp(map['lu']),
    );
  }

  /// True only if running AND before `exp` (ghost session protection).
  bool isCurrentlyLive(DateTime now) {
    if (!presence.run || presence.sa == null || presence.exp == null) {
      return false;
    }
    return now.isBefore(presence.exp!);
  }

  /// Live elapsed seconds for a currently-running session (clamped >= 0 and <= 4h).
  int liveElapsedSeconds(DateTime now) {
    if (!isCurrentlyLive(now)) return 0;
    final diff = now.difference(presence.sa!).inSeconds;
    return diff.clamp(0, StudyClock.maxSessionCreditSeconds);
  }

  int effectiveDaySeconds(DateTime now) {
    final base = StudyClock.lazyPeriodSeconds(totals.d, totals.dk, StudyClock.dayKey(now));
    return base + liveElapsedSeconds(now);
  }

  int effectiveWeekSeconds(DateTime now) {
    final base = StudyClock.lazyPeriodSeconds(totals.w, totals.wk, StudyClock.weekKey(now));
    return base + liveElapsedSeconds(now);
  }

  int effectiveMonthSeconds(DateTime now) {
    final base = StudyClock.lazyPeriodSeconds(totals.m, totals.mk, StudyClock.monthKey(now));
    return base + liveElapsedSeconds(now);
  }

  int effectiveStreakDays(DateTime now) {
    return StudyClock.effectiveStreak(streak.s, streak.ls, now);
  }
}

/// Personal source of truth at `users/{uid}/stats/summary`.
class PersonalStatsSummary {
  final int d;
  final String dk;
  final int w;
  final String wk;
  final int m;
  final String mk;
  final int s;
  final String ls;

  const PersonalStatsSummary({
    this.d = 0,
    this.dk = '',
    this.w = 0,
    this.wk = '',
    this.m = 0,
    this.mk = '',
    this.s = 0,
    this.ls = '',
  });

  factory PersonalStatsSummary.fromMap(Map<String, dynamic>? map) {
    if (map == null) return const PersonalStatsSummary();
    return PersonalStatsSummary(
      d: (map['d'] as num?)?.toInt() ?? 0,
      dk: map['dk'] as String? ?? '',
      w: (map['w'] as num?)?.toInt() ?? 0,
      wk: map['wk'] as String? ?? '',
      m: (map['m'] as num?)?.toInt() ?? 0,
      mk: map['mk'] as String? ?? '',
      s: (map['s'] as num?)?.toInt() ?? 0,
      ls: map['ls'] as String? ?? '',
    );
  }

  Map<String, dynamic> toMap() => {
        'd': d,
        'dk': dk,
        'w': w,
        'wk': wk,
        'm': m,
        'mk': mk,
        's': s,
        'ls': ls,
        'updatedAt': FieldValue.serverTimestamp(),
      };
}

/// Compact summary item stored inside `directory/groups_{track}_{shard}` (~50 per shard).
class DirectoryGroupItem {
  final String gid;
  final String name;
  final String description;
  final String trackTag;
  final GroupVisibility visibility;
  final int memberCount;
  final int cap;
  final String inviteCode;

  const DirectoryGroupItem({
    required this.gid,
    required this.name,
    this.description = '',
    this.trackTag = '',
    this.visibility = GroupVisibility.public,
    this.memberCount = 1,
    this.cap = 30,
    required this.inviteCode,
  });

  factory DirectoryGroupItem.fromMap(Map<String, dynamic> map) {
    return DirectoryGroupItem(
      gid: map['gid'] as String? ?? '',
      name: map['name'] as String? ?? '',
      description: map['description'] as String? ?? '',
      trackTag: StudyGroup.normalizeTrackTag(map['trackTag'] as String?),
      visibility: GroupVisibility.fromString(map['visibility'] as String?),
      memberCount: (map['memberCount'] as num?)?.toInt() ?? 0,
      cap: (map['cap'] as num?)?.toInt() ?? 30,
      inviteCode: map['inviteCode'] as String? ?? '',
    );
  }

  Map<String, dynamic> toMap() => {
        'gid': gid,
        'name': name,
        'description': description,
        'trackTag': trackTag,
        'visibility': visibility.name,
        'memberCount': memberCount,
        'cap': cap,
        'inviteCode': inviteCode,
      };
}

/// Pending join request at `groups/{gid}/join_requests/{uid}`.
class JoinRequest {
  final String uid;
  final String displayName;
  final String trackTag;
  final DateTime? requestedAt;
  final String status;

  const JoinRequest({
    required this.uid,
    required this.displayName,
    this.trackTag = '',
    this.requestedAt,
    this.status = 'pending',
  });

  factory JoinRequest.fromMap(String uid, Map<String, dynamic> map) {
    return JoinRequest(
      uid: uid,
      displayName: (map['displayName'] as String? ?? 'Student').trim(),
      trackTag: StudyGroup.normalizeTrackTag(map['trackTag'] as String?),
      requestedAt: _parseTimestamp(map['requestedAt']),
      status: map['status'] as String? ?? 'pending',
    );
  }

  Map<String, dynamic> toMap() => {
        'uid': uid,
        'displayName': displayName,
        'trackTag': trackTag,
        'requestedAt': FieldValue.serverTimestamp(),
        'status': status,
      };
}

DateTime? _parseTimestamp(dynamic value) {
  if (value is Timestamp) return value.toDate();
  if (value is int) return DateTime.fromMillisecondsSinceEpoch(value);
  if (value is String) return DateTime.tryParse(value);
  return null;
}
