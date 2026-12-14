import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import '../config/groups_remote_config.dart';
import '../models/study_group_models.dart';
import '../utils/study_clock.dart';
import 'i_groups_repository.dart';

/// Quota-protected Firestore repository for YPT-style Study Groups.
class GroupsRepository implements IGroupsRepository {
  GroupsRepository({FirebaseFirestore? firestore, FirebaseAuth? auth})
      : _firestore = firestore,
        _auth = auth;

  final FirebaseFirestore? _firestore;
  final FirebaseAuth? _auth;

  FirebaseFirestore? get _db {
    if (_firestore != null) return _firestore;
    if (Firebase.apps.isEmpty) return null;
    return FirebaseFirestore.instance;
  }

  /// Resolves a non-empty user ID from [uid] or the active [FirebaseAuth] user.
  String _resolveUid(String uid) {
    final trimmed = uid.trim();
    if (trimmed.isNotEmpty) return trimmed;
    final authUid = _auth?.currentUser?.uid ??
        (Firebase.apps.isNotEmpty ? FirebaseAuth.instance.currentUser?.uid : null);
    if (authUid != null && authUid.trim().isNotEmpty) {
      return authUid.trim();
    }
    throw ArgumentError('Cannot perform group action: active user ID (uid) is empty. Please sign in again.');
  }

  String _requireNonEmpty(String value, String fieldName) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('Cannot perform group action: $fieldName must be non-empty.');
    }
    return trimmed;
  }

  static const String _codeAlphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

  String _generateInviteCode({int length = 6}) {
    final rng = Random.secure();
    return List.generate(
      length,
      (_) => _codeAlphabet[rng.nextInt(_codeAlphabet.length)],
    ).join();
  }

  DocumentReference<Map<String, dynamic>> _liveShardRef(
    FirebaseFirestore db,
    String gid,
    String uid,
    int shardCount,
  ) {
    final idx = StudyClock.liveShardIndex(uid, shardCount);
    final docId = shardCount <= 1 ? 'state' : 'state_$idx';
    return db.collection('groups').doc(gid).collection('live').doc(docId);
  }

  void _handleFirestoreError(Object e) {
    if (e is FirebaseException && e.code == 'resource-exhausted') {
      GroupsRemoteConfig.instance.tripCircuitBreaker();
    }
  }

  /// Creates a new study group in a single atomic [WriteBatch]:
  /// - `groups/{gid}`
  /// - `groups/{gid}/members/{uid}`
  /// - `groups/{gid}/live/state`
  /// - `invites/{inviteCode}`
  /// - `users/{uid}.groupIds`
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
    if (GroupsRemoteConfig.instance.isCircuitBreakerTripped) {
      throw StateError('Groups temporarily in read-only mode due to quota.');
    }
    final db = _db;
    if (db == null) throw StateError('Firestore unavailable.');

    final resolvedUid = _resolveUid(uid);
    if (currentGroupIds.length >= GroupsRemoteConfig.instance.maxGroupsPerUser) {
      final pruned = await fetchAndPruneMyGroups(uid: resolvedUid, groupIds: currentGroupIds);
      if (pruned.active.length >= GroupsRemoteConfig.instance.maxGroupsPerUser) {
        throw StateError('You can join at most ${GroupsRemoteConfig.instance.maxGroupsPerUser} groups.');
      }
    }
    final safeName = _requireNonEmpty(name, 'group name');
    final now = DateTime.now();
    final safeDisplay = displayName.trim().isEmpty ? 'Student' : displayName.trim();
    final clampedCap = cap.clamp(2, GroupsRemoteConfig.instance.maxGroupCap);
    final groupRef = db.collection('groups').doc();
    final resolvedGid = _requireNonEmpty(groupRef.id, 'group id');
    final inviteCode = _requireNonEmpty(_generateInviteCode(), 'invite code');

    final group = StudyGroup(
      gid: resolvedGid,
      name: safeName,
      description: description.trim(),
      visibility: visibility,
      ownerUid: resolvedUid,
      admins: const [],
      memberCount: 1,
      cap: clampedCap,
      trackTag: trackTag.trim(),
      inviteCode: inviteCode,
      deleted: false,
      rev: 1,
      shardCount: 1,
    );

    final member = GroupMember(
      uid: resolvedUid,
      role: GroupRole.owner,
      shareLive: true,
      shareSubject: false,
      shareStreak: true,
    );

    final initialEntry = {
      'n': safeDisplay.length > 40 ? safeDisplay.substring(0, 40) : safeDisplay,
      'presence': {'run': false, 'sub': '', 'sa': null, 'exp': null},
      'totals': {
        'd': 0,
        'dk': StudyClock.dayKey(now),
        'w': 0,
        'wk': StudyClock.weekKey(now),
        'm': 0,
        'mk': StudyClock.monthKey(now),
      },
      'streak': {'s': 0, 'ls': ''},
      'lu': FieldValue.serverTimestamp(),
    };

    try {
      final nameKey = StudyGroup.normalizeNameKey(safeName);
      final normalizedTrack = StudyGroup.normalizeTrackTag(trackTag);
      final batch = db.batch();
      batch.set(db.collection('group_names').doc(nameKey), {
        'gid': resolvedGid,
        'ownerUid': resolvedUid,
        'name': safeName,
      });
      batch.set(groupRef, group.toMap(isCreate: true));
      batch.set(groupRef.collection('members').doc(resolvedUid), member.toMap(isCreate: true));
      batch.set(groupRef.collection('live').doc('state'), {resolvedUid: initialEntry});
      batch.set(db.collection('invites').doc(inviteCode), {
        'gid': resolvedGid,
        'ownerUid': resolvedUid,
      });
      batch.set(
        db.collection('users').doc(resolvedUid),
        {'groupIds': FieldValue.arrayUnion([resolvedGid])},
        SetOptions(merge: true),
      );
      final dirItem = DirectoryGroupItem(
        gid: resolvedGid,
        name: safeName,
        description: description.trim(),
        trackTag: normalizedTrack,
        visibility: visibility,
        memberCount: 1,
        cap: clampedCap,
        inviteCode: inviteCode,
      );
      final shardIds = <String>{
        'groups_all_0',
        if (normalizedTrack.isNotEmpty) _directoryShardId(normalizedTrack),
      };
      for (final shardId in shardIds) {
        batch.set(
          db.collection('directory').doc(shardId),
          {
            'groups': FieldValue.arrayUnion([dirItem.toMap()])
          },
          SetOptions(merge: true),
        );
      }
      await batch.commit();
      GroupsRemoteConfig.instance.recordWrite('groups_create', 6 + shardIds.length);
      return group;
    } on FirebaseException catch (e) {
      _handleFirestoreError(e);
      if (e.code == 'already-exists' || e.code == 'permission-denied') {
        throw StateError('A group with this name already exists.');
      }
      rethrow;
    } catch (e) {
      _handleFirestoreError(e);
      rethrow;
    }
  }

  /// Joins a group by 6-char invite code (1 invite read + 1 group read + 1 batch write).
  @override
  Future<StudyGroup> joinByInviteCode({
    required String uid,
    required String displayName,
    required String rawCode,
    String userTrackTag = '',
    List<String> currentGroupIds = const [],
    PersonalStatsSummary? statsSummary,
  }) async {
    if (GroupsRemoteConfig.instance.isCircuitBreakerTripped) {
      throw StateError('Groups temporarily in read-only mode due to quota.');
    }
    final db = _db;
    if (db == null) throw StateError('Firestore unavailable.');

    final resolvedUid = _resolveUid(uid);
    if (currentGroupIds.length >= GroupsRemoteConfig.instance.maxGroupsPerUser) {
      final pruned = await fetchAndPruneMyGroups(uid: resolvedUid, groupIds: currentGroupIds);
      if (pruned.active.length >= GroupsRemoteConfig.instance.maxGroupsPerUser) {
        throw StateError('You can join at most ${GroupsRemoteConfig.instance.maxGroupsPerUser} groups.');
      }
    }

    final code = rawCode.trim().toUpperCase();
    if (code.length < 4) throw ArgumentError('Invalid invite code.');

    try {
      final inviteSnap = await db.collection('invites').doc(code).get();
      GroupsRemoteConfig.instance.recordRead('groups_join', 1);
      if (!inviteSnap.exists || inviteSnap.data() == null) {
        throw StateError('Invite code not found.');
      }
      final gid = inviteSnap.data()!['gid'] as String? ?? '';
      if (gid.isEmpty) throw StateError('Invalid invite mapping.');

      return joinByGroupId(
        uid: uid,
        displayName: displayName,
        gid: gid,
        userTrackTag: userTrackTag,
        viaInviteCode: true,
        currentGroupIds: currentGroupIds,
        statsSummary: statsSummary,
      );
    } catch (e) {
      _handleFirestoreError(e);
      rethrow;
    }
  }

  /// Joins an existing group by [gid] using a single atomic [WriteBatch].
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
    final db = _db;
    if (db == null) throw StateError('Firestore unavailable.');

    final resolvedUid = _resolveUid(uid);
    final resolvedGid = _requireNonEmpty(gid, 'group id');
    final groupRef = db.collection('groups').doc(resolvedGid);
    final groupSnap = await groupRef.get();
    GroupsRemoteConfig.instance.recordRead('groups_join', 1);
    if (!groupSnap.exists || groupSnap.data() == null) {
      throw StateError('Group not found.');
    }
    final group = StudyGroup.fromMap(resolvedGid, groupSnap.data()!);
    if (group.deleted) throw StateError('This group has been deleted.');
    if (!StudyGroup.isTrackEligible(groupTrackTag: group.trackTag, userTrackTag: userTrackTag)) {
      throw StateError('This group is locked to ${StudyGroup.trackDisplayLabel(group.trackTag)} students.');
    }
    if (group.visibility == GroupVisibility.invite && !viaInviteCode) {
      throw StateError('This group is invite-only. Request to join or enter an invite code.');
    }
    if (currentGroupIds.contains(resolvedGid)) return group;
    if (currentGroupIds.length >= GroupsRemoteConfig.instance.maxGroupsPerUser) {
      final pruned = await fetchAndPruneMyGroups(uid: resolvedUid, groupIds: currentGroupIds);
      if (pruned.active.length >= GroupsRemoteConfig.instance.maxGroupsPerUser) {
        throw StateError('You can join at most ${GroupsRemoteConfig.instance.maxGroupsPerUser} groups.');
      }
    }
    if (group.memberCount >= group.cap) {
      throw StateError('Group is full (${group.cap}/${group.cap}).');
    }

    final now = DateTime.now();
    final safeDisplay = displayName.trim().isEmpty ? 'Student' : displayName.trim();
    final summary = statsSummary ?? const PersonalStatsSummary();
    final dk = StudyClock.dayKey(now);
    final wk = StudyClock.weekKey(now);
    final mk = StudyClock.monthKey(now);

    final entry = {
      'n': safeDisplay.length > 40 ? safeDisplay.substring(0, 40) : safeDisplay,
      'presence': {'run': false, 'sub': '', 'sa': null, 'exp': null},
      'totals': {
        'd': StudyClock.lazyPeriodSeconds(summary.d, summary.dk, dk),
        'dk': dk,
        'w': StudyClock.lazyPeriodSeconds(summary.w, summary.wk, wk),
        'wk': wk,
        'm': StudyClock.lazyPeriodSeconds(summary.m, summary.mk, mk),
        'mk': mk,
      },
      'streak': {
        's': StudyClock.effectiveStreak(summary.s, summary.ls, now),
        'ls': summary.ls,
      },
      'lu': FieldValue.serverTimestamp(),
    };

    final member = GroupMember(
      uid: resolvedUid,
      role: GroupRole.member,
      shareLive: true,
      shareSubject: false,
      shareStreak: true,
    );

    final batch = db.batch();
    batch.set(groupRef.collection('members').doc(resolvedUid), member.toMap(isCreate: true));
    batch.update(groupRef, {'memberCount': FieldValue.increment(1)});
    batch.set(
      _liveShardRef(db, resolvedGid, resolvedUid, group.shardCount),
      {resolvedUid: entry},
      SetOptions(merge: true),
    );
    batch.set(
      db.collection('users').doc(resolvedUid),
      {'groupIds': FieldValue.arrayUnion([resolvedGid])},
      SetOptions(merge: true),
    );
    await batch.commit();
    GroupsRemoteConfig.instance.recordWrite('groups_join', 4);
    return group;
  }

  /// Leaves a group in a single [WriteBatch].
  @override
  Future<void> leaveGroup({
    required String uid,
    required String gid,
    int shardCount = 1,
  }) async {
    final db = _db;
    if (db == null) return;
    final resolvedUid = _resolveUid(uid);
    final resolvedGid = _requireNonEmpty(gid, 'group id');
    try {
      final groupRef = db.collection('groups').doc(resolvedGid);
      final batch = db.batch();
      batch.delete(groupRef.collection('members').doc(resolvedUid));
      batch.update(groupRef, {'memberCount': FieldValue.increment(-1)});
      batch.update(_liveShardRef(db, resolvedGid, resolvedUid, shardCount), {resolvedUid: FieldValue.delete()});
      batch.set(
        db.collection('users').doc(resolvedUid),
        {'groupIds': FieldValue.arrayRemove([resolvedGid])},
        SetOptions(merge: true),
      );
      await batch.commit();
      GroupsRemoteConfig.instance.recordWrite('groups_leave', 4);
    } catch (e) {
      _handleFirestoreError(e);
      rethrow;
    }
  }

  /// Admin/Owner kicks [targetUid] from the group.
  @override
  Future<void> kickMember({
    required String targetUid,
    required String gid,
    int shardCount = 1,
  }) async {
    final db = _db;
    if (db == null) return;
    final resolvedTargetUid = _requireNonEmpty(targetUid, 'target user id');
    final resolvedGid = _requireNonEmpty(gid, 'group id');
    try {
      final groupRef = db.collection('groups').doc(resolvedGid);
      final batch = db.batch();
      batch.delete(groupRef.collection('members').doc(resolvedTargetUid));
      batch.update(groupRef, {'memberCount': FieldValue.increment(-1)});
      batch.update(
        _liveShardRef(db, resolvedGid, resolvedTargetUid, shardCount),
        {resolvedTargetUid: FieldValue.delete()},
      );
      await batch.commit();
      GroupsRemoteConfig.instance.recordWrite('groups_kick', 3);
    } catch (e) {
      _handleFirestoreError(e);
      rethrow;
    }
  }

  @override
  Future<void> updateMemberRole({
    required String gid,
    required String targetUid,
    required GroupRole role,
  }) async {
    final db = _db;
    if (db == null) return;
    try {
      final groupRef = db.collection('groups').doc(gid);
      final batch = db.batch();
      batch.update(groupRef.collection('members').doc(targetUid), {
        'role': role.name,
      });
      if (role == GroupRole.admin) {
        batch.update(groupRef, {
          'admins': FieldValue.arrayUnion([targetUid]),
        });
      } else {
        batch.update(groupRef, {
          'admins': FieldValue.arrayRemove([targetUid]),
        });
      }
      await batch.commit();
      GroupsRemoteConfig.instance.recordWrite('groups_role', 2);
    } catch (e) {
      _handleFirestoreError(e);
      rethrow;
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
    final db = _db;
    if (db == null) throw StateError('Firestore unavailable.');
    final resolvedGid = _requireNonEmpty(gid, 'group id');
    try {
      final groupRef = db.collection('groups').doc(resolvedGid);
      final snap = await groupRef.get();
      GroupsRemoteConfig.instance.recordRead('groups_edit', 1);
      if (!snap.exists || snap.data() == null) throw StateError('Group not found.');
      final existing = StudyGroup.fromMap(resolvedGid, snap.data()!);
      final newCode = rotateInviteCode ? _generateInviteCode() : existing.inviteCode;
      final newDesc = description != null ? description.trim() : existing.description;
      final newRules = rules ?? existing.rules;
      final newVis = visibility ?? existing.visibility;
      final newCap = (cap ?? existing.cap).clamp(2, GroupsRemoteConfig.instance.maxGroupCap);

      final batch = db.batch();
      batch.update(groupRef, {
        'description': newDesc,
        'rules': newRules,
        'visibility': newVis.name,
        'cap': newCap,
        'inviteCode': newCode,
        'rev': existing.rev + 1,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      if (rotateInviteCode) {
        if (existing.inviteCode.isNotEmpty) {
          batch.delete(db.collection('invites').doc(existing.inviteCode));
        }
        batch.set(db.collection('invites').doc(newCode), {
          'gid': resolvedGid,
          'ownerUid': existing.ownerUid,
        });
      }
      await batch.commit();
      GroupsRemoteConfig.instance.recordWrite('groups_edit', rotateInviteCode ? 3 : 1);

      final updated = StudyGroup(
        gid: existing.gid,
        name: existing.name,
        description: newDesc,
        visibility: newVis,
        ownerUid: existing.ownerUid,
        admins: existing.admins,
        memberCount: existing.memberCount,
        cap: newCap,
        trackTag: existing.trackTag,
        inviteCode: newCode,
        rules: newRules,
        deleted: existing.deleted,
        rev: existing.rev + 1,
        shardCount: existing.shardCount,
        createdAt: existing.createdAt,
      );
      await _upsertDirectoryEntry(
        db,
        DirectoryGroupItem(
          gid: updated.gid,
          name: updated.name,
          description: updated.description,
          trackTag: updated.trackTag,
          visibility: updated.visibility,
          memberCount: updated.memberCount,
          cap: updated.cap,
          inviteCode: updated.inviteCode,
        ),
      );
      return updated;
    } catch (e) {
      _handleFirestoreError(e);
      rethrow;
    }
  }

  @override
  Future<void> softDeleteGroup({required String gid}) async {
    final db = _db;
    if (db == null) return;
    final resolvedGid = _requireNonEmpty(gid, 'group id');
    try {
      final groupRef = db.collection('groups').doc(resolvedGid);
      final snap = await groupRef.get();
      final data = snap.data();

      final callerUid = _auth?.currentUser?.uid ??
          (Firebase.apps.isNotEmpty ? FirebaseAuth.instance.currentUser?.uid : null) ??
          (data?['ownerUid'] as String? ?? '');

      // Collect all subcollection docs (live/state + shards, members, join_requests)
      // before deleting the parent group doc so security rules can verify ownerUid.
      final subDocsToDelete = <DocumentReference<Map<String, dynamic>>>[];
      for (final sub in const ['live', 'members', 'join_requests']) {
        final subSnap = await groupRef.collection(sub).get();
        for (final doc in subSnap.docs) {
          subDocsToDelete.add(doc.reference);
        }
      }

      final rootDeletes = <DocumentReference<Map<String, dynamic>>>[];
      if (data != null) {
        final name = (data['name'] as String? ?? '').trim();
        if (name.isNotEmpty) {
          rootDeletes.add(
            db.collection('group_names').doc(StudyGroup.normalizeNameKey(name)),
          );
        }
        final inviteCode = (data['inviteCode'] as String? ?? '').trim();
        if (inviteCode.isNotEmpty) {
          rootDeletes.add(db.collection('invites').doc(inviteCode));
        }
      }
      if (snap.exists) {
        rootDeletes.add(groupRef);
      }

      // Commit in chunks of <= 450 operations; parent groupRef is in the last batch.
      final allDeletes = [...subDocsToDelete, ...rootDeletes];
      const chunkSize = 450;
      if (allDeletes.isEmpty) {
        if (callerUid.trim().isNotEmpty) {
          await db.collection('users').doc(callerUid.trim()).set(
            {'groupIds': FieldValue.arrayRemove([resolvedGid])},
            SetOptions(merge: true),
          );
        }
      } else {
        for (int i = 0; i < allDeletes.length; i += chunkSize) {
          final end = (i + chunkSize < allDeletes.length)
              ? i + chunkSize
              : allDeletes.length;
          final isLastChunk = end == allDeletes.length;
          final batch = db.batch();
          for (final ref in allDeletes.sublist(i, end)) {
            batch.delete(ref);
          }
          if (isLastChunk && callerUid.trim().isNotEmpty) {
            batch.set(
              db.collection('users').doc(callerUid.trim()),
              {'groupIds': FieldValue.arrayRemove([resolvedGid])},
              SetOptions(merge: true),
            );
          }
          await batch.commit();
        }
      }

      if (data != null) {
        final track = StudyGroup.normalizeTrackTag(data['trackTag'] as String?);
        await _removeDirectoryEntry(db, resolvedGid, track);
      }
      GroupsRemoteConfig.instance.recordWrite('groups_delete', allDeletes.length + 1);
    } catch (e) {
      _handleFirestoreError(e);
      rethrow;
    }
  }

  Future<void> _upsertDirectoryEntry(FirebaseFirestore db, DirectoryGroupItem item) async {
    final shardIds = <String>{
      'groups_all_0',
      if (item.trackTag.isNotEmpty) _directoryShardId(item.trackTag),
    };
    for (final shardId in shardIds) {
      try {
        final ref = db.collection('directory').doc(shardId);
        final snap = await ref.get();
        final raw = (snap.data()?['groups'] as List<dynamic>?) ?? const [];
        final list = raw
            .whereType<Map<String, dynamic>>()
            .map(DirectoryGroupItem.fromMap)
            .where((g) => g.gid != item.gid)
            .toList()
          ..add(item);
        await ref.set({'groups': list.take(60).map((e) => e.toMap()).toList()});
      } catch (_) {}
    }
  }

  Future<void> _removeDirectoryEntry(FirebaseFirestore db, String gid, String trackTag) async {
    final shardIds = <String>{
      'groups_all_0',
      if (trackTag.isNotEmpty) _directoryShardId(trackTag),
    };
    for (final shardId in shardIds) {
      try {
        final ref = db.collection('directory').doc(shardId);
        final snap = await ref.get();
        final raw = (snap.data()?['groups'] as List<dynamic>?) ?? const [];
        final list = raw
            .whereType<Map<String, dynamic>>()
            .map(DirectoryGroupItem.fromMap)
            .where((g) => g.gid != gid)
            .toList();
        await ref.set({'groups': list.map((e) => e.toMap()).toList()});
      } catch (_) {}
    }
  }

  @override
  Future<void> requestToJoin({
    required String gid,
    required String uid,
    required String displayName,
    required String userTrackTag,
  }) async {
    final db = _db;
    if (db == null) throw StateError('Firestore unavailable.');
    final resolvedGid = _requireNonEmpty(gid, 'group id');
    final resolvedUid = _resolveUid(uid);
    final groupSnap = await db.collection('groups').doc(resolvedGid).get();
    if (!groupSnap.exists || groupSnap.data() == null) {
      throw StateError('Group not found.');
    }
    final group = StudyGroup.fromMap(resolvedGid, groupSnap.data()!);
    if (!StudyGroup.isTrackEligible(groupTrackTag: group.trackTag, userTrackTag: userTrackTag)) {
      throw StateError('This group is locked to ${StudyGroup.trackDisplayLabel(group.trackTag)} students.');
    }
    final req = JoinRequest(
      uid: resolvedUid,
      displayName: displayName.trim().isEmpty ? 'Student' : displayName.trim(),
      trackTag: StudyGroup.normalizeTrackTag(userTrackTag),
    );
    await db
        .collection('groups')
        .doc(resolvedGid)
        .collection('join_requests')
        .doc(resolvedUid)
        .set(req.toMap());
    GroupsRemoteConfig.instance.recordWrite('groups_join_req', 1);
  }

  @override
  Future<void> cancelJoinRequest({required String gid, required String uid}) async {
    final db = _db;
    if (db == null) return;
    final resolvedGid = _requireNonEmpty(gid, 'group id');
    final resolvedUid = _resolveUid(uid);
    await db
        .collection('groups')
        .doc(resolvedGid)
        .collection('join_requests')
        .doc(resolvedUid)
        .delete();
  }

  @override
  Future<List<JoinRequest>> getJoinRequests(String gid) async {
    final db = _db;
    if (db == null) return const [];
    final resolvedGid = _requireNonEmpty(gid, 'group id');
    final snap = await db.collection('groups').doc(resolvedGid).collection('join_requests').get();
    GroupsRemoteConfig.instance.recordRead('groups_join_req_list', 1);
    return snap.docs.map((d) => JoinRequest.fromMap(d.id, d.data())).toList();
  }

  @override
  Future<bool> hasPendingJoinRequest({required String gid, required String uid}) async {
    final db = _db;
    if (db == null) return false;
    final resolvedGid = _requireNonEmpty(gid, 'group id');
    final resolvedUid = _resolveUid(uid);
    final snap = await db
        .collection('groups')
        .doc(resolvedGid)
        .collection('join_requests')
        .doc(resolvedUid)
        .get();
    return snap.exists;
  }

  @override
  Future<void> acceptJoinRequest({
    required String gid,
    required String targetUid,
    required String displayName,
    int shardCount = 1,
    int cap = 30,
  }) async {
    final db = _db;
    if (db == null) throw StateError('Firestore unavailable.');
    final resolvedGid = _requireNonEmpty(gid, 'group id');
    final resolvedTarget = _requireNonEmpty(targetUid, 'target user id');
    final now = DateTime.now();
    final dk = StudyClock.dayKey(now);
    final wk = StudyClock.weekKey(now);
    final mk = StudyClock.monthKey(now);
    final safeDisplay = displayName.trim().isEmpty ? 'Student' : displayName.trim();

    final groupRef = db.collection('groups').doc(resolvedGid);
    final member = GroupMember(uid: resolvedTarget, role: GroupRole.member);
    final entry = {
      'n': safeDisplay.length > 40 ? safeDisplay.substring(0, 40) : safeDisplay,
      'presence': {'run': false, 'sub': '', 'sa': null, 'exp': null},
      'totals': {'d': 0, 'dk': dk, 'w': 0, 'wk': wk, 'm': 0, 'mk': mk},
      'streak': {'s': 0, 'ls': ''},
      'lu': FieldValue.serverTimestamp(),
    };

    final batch = db.batch();
    batch.set(groupRef.collection('members').doc(resolvedTarget), member.toMap(isCreate: true));
    batch.update(groupRef, {'memberCount': FieldValue.increment(1)});
    batch.set(
      _liveShardRef(db, resolvedGid, resolvedTarget, shardCount),
      {resolvedTarget: entry},
      SetOptions(merge: true),
    );
    batch.delete(groupRef.collection('join_requests').doc(resolvedTarget));
    batch.set(
      db.collection('users').doc(resolvedTarget),
      {'groupIds': FieldValue.arrayUnion([resolvedGid])},
      SetOptions(merge: true),
    );
    await batch.commit();
    GroupsRemoteConfig.instance.recordWrite('groups_accept_req', 5);
  }

  @override
  Future<void> rejectJoinRequest({required String gid, required String targetUid}) async {
    final db = _db;
    if (db == null) return;
    final resolvedGid = _requireNonEmpty(gid, 'group id');
    final resolvedTarget = _requireNonEmpty(targetUid, 'target user id');
    await db
        .collection('groups')
        .doc(resolvedGid)
        .collection('join_requests')
        .doc(resolvedTarget)
        .delete();
  }

  /// Updates the caller's per-group privacy flags.
  @override
  Future<void> updatePrivacyFlags({
    required String gid,
    required String uid,
    required bool shareLive,
    required bool shareSubject,
    required bool shareStreak,
  }) async {
    final db = _db;
    if (db == null) return;
    final resolvedUid = _resolveUid(uid);
    final resolvedGid = _requireNonEmpty(gid, 'group id');
    try {
      await db.collection('groups').doc(resolvedGid).collection('members').doc(resolvedUid).update({
        'shareLive': shareLive,
        'shareSubject': shareSubject,
        'shareStreak': shareStreak,
      });
      GroupsRemoteConfig.instance.recordWrite('groups_privacy', 1);
    } catch (e) {
      _handleFirestoreError(e);
      rethrow;
    }
  }

  /// Fetches `users/{uid}.groupIds` directly from Firestore once as a fallback.
  Future<List<String>> fetchUserGroupIdsOnce(String uid) async {
    final db = _db;
    if (db == null) return const [];
    final resolvedUid = _resolveUid(uid);
    final snap = await db.collection('users').doc(resolvedUid).get();
    GroupsRemoteConfig.instance.recordRead('user_group_ids', 1);
    final data = snap.data();
    if (data == null) return const [];
    final raw = data['groupIds'];
    if (raw is! List) return const [];
    return raw.whereType<String>().map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
  }

  /// Fetches active groups by ID and automatically prunes deleted/missing IDs
  /// from `users/{uid}.groupIds` in a single `FieldValue.arrayRemove` write.
  Future<({List<StudyGroup> active, List<String> staleIds})> fetchAndPruneMyGroups({
    required String uid,
    required List<String> groupIds,
  }) async {
    final db = _db;
    final cleanIds = groupIds.map((g) => g.trim()).where((g) => g.isNotEmpty).toSet().toList();
    if (db == null || cleanIds.isEmpty) {
      return (active: const <StudyGroup>[], staleIds: const <String>[]);
    }
    final active = <StudyGroup>[];
    final staleIds = <String>[];
    Object? lastError;
    int successCount = 0;

    final targetIds = cleanIds.take(20).toList();
    final results = await Future.wait(
      targetIds.map((gid) async {
        try {
          final snap = await db.collection('groups').doc(gid).get();
          GroupsRemoteConfig.instance.recordRead('groups_list', 1);
          return (gid: gid, snap: snap, error: null as Object?);
        } catch (e) {
          debugPrint('[GROUPS] Failed to load group $gid: $e');
          _handleFirestoreError(e);
          return (gid: gid, snap: null as DocumentSnapshot<Map<String, dynamic>>?, error: e);
        }
      }),
    );

    for (final res in results) {
      if (res.error != null) {
        lastError = res.error;
        continue;
      }
      final snap = res.snap!;
      successCount++;
      if (!snap.exists || snap.data() == null) {
        staleIds.add(res.gid);
      } else {
        final g = StudyGroup.fromMap(res.gid, snap.data()!);
        if (g.deleted) {
          staleIds.add(res.gid);
        } else {
          active.add(g);
        }
      }
    }

    if (successCount == 0 && lastError != null) {
      throw lastError;
    }

    final resolvedUid = uid.trim().isNotEmpty
        ? uid.trim()
        : (_auth?.currentUser?.uid ??
            (Firebase.apps.isNotEmpty ? FirebaseAuth.instance.currentUser?.uid : null) ??
            '');
    if (staleIds.isNotEmpty && resolvedUid.isNotEmpty) {
      try {
        await db.collection('users').doc(resolvedUid).set(
          {'groupIds': FieldValue.arrayRemove(staleIds)},
          SetOptions(merge: true),
        );
        GroupsRemoteConfig.instance.recordWrite('groups_prune', 1);
      } catch (e) {
        debugPrint('[GROUPS] Failed to prune stale groupIds: $e');
      }
    }

    return (active: active, staleIds: staleIds);
  }

  /// Fetches groups by ID using `get()` + Firestore local cache (no background listeners).
  /// Rethrows if every requested group fetch fails so callers can surface the error state.
  @override
  Future<List<StudyGroup>> getMyGroups(List<String> groupIds) async {
    final res = await fetchAndPruneMyGroups(uid: '', groupIds: groupIds);
    return res.active;
  }

  /// Fetches caller's personal stats summary (`users/{uid}/stats/summary`).
  @override
  Future<PersonalStatsSummary> getPersonalStatsSummary(String uid) async {
    final db = _db;
    if (db == null || uid.isEmpty) return const PersonalStatsSummary();
    try {
      final snap = await db.collection('users').doc(uid).collection('stats').doc('summary').get();
      GroupsRemoteConfig.instance.recordRead('stats_summary', 1);
      return PersonalStatsSummary.fromMap(snap.data());
    } catch (e) {
      _handleFirestoreError(e);
      return const PersonalStatsSummary();
    }
  }

  /// Persists personal stats summary (`users/{uid}/stats/summary`).
  @override
  Future<void> savePersonalStatsSummary(String uid, PersonalStatsSummary summary) async {
    final db = _db;
    if (db == null || uid.isEmpty) return;
    try {
      await db.collection('users').doc(uid).collection('stats').doc('summary').set(
            summary.toMap(),
            SetOptions(merge: true),
          );
      GroupsRemoteConfig.instance.recordWrite('stats_summary', 1);
    } catch (e) {
      _handleFirestoreError(e);
    }
  }

  /// Fetches a single cached snapshot of `groups/{gid}/live/state` via `get()`
  /// (used by Home and Timer — zero live listeners).
  @override
  Future<List<LiveMemberState>> getGroupLiveSnapshotOnce(
    String gid, {
    bool rethrowOnError = false,
  }) async {
    final db = _db;
    if (db == null || gid.isEmpty) return const [];
    try {
      final snap = await db.collection('groups').doc(gid).collection('live').doc('state').get();
      GroupsRemoteConfig.instance.recordRead('group_live_once', 1);
      final data = snap.data();
      if (data == null) return const <LiveMemberState>[];
      final list = <LiveMemberState>[];
      data.forEach((key, val) {
        if (val is Map<String, dynamic>) {
          list.add(LiveMemberState.fromMap(key, val));
        }
      });
      return list;
    } catch (e) {
      _handleFirestoreError(e);
      if (rethrowOnError) rethrow;
      return const [];
    }
  }

  /// Attaches a real-time listener ONLY to the currently visible group's live doc.
  @override
  Stream<List<LiveMemberState>> watchLiveMembers(String gid) {
    final db = _db;
    if (db == null || gid.isEmpty) return Stream.value(const []);
    return db.collection('groups').doc(gid).collection('live').doc('state').snapshots().map((snap) {
      GroupsRemoteConfig.instance.recordRead('group_live_stream', 1);
      final data = snap.data();
      if (data == null) return const <LiveMemberState>[];
      final list = <LiveMemberState>[];
      data.forEach((key, val) {
        if (val is Map<String, dynamic>) {
          list.add(LiveMemberState.fromMap(key, val));
        }
      });
      return list;
    });
  }

  /// Fetches group member metadata once (`get()`).
  @override
  Future<List<GroupMember>> getGroupMembers(String gid) async {
    final db = _db;
    if (db == null || gid.isEmpty) return const [];
    try {
      final snap = await db.collection('groups').doc(gid).collection('members').get();
      GroupsRemoteConfig.instance.recordRead('group_members', 1);
      return snap.docs.map((d) => GroupMember.fromMap(d.id, d.data())).toList();
    } catch (e) {
      _handleFirestoreError(e);
      return const [];
    }
  }

  static String _directoryShardId(String trackTag) {
    final normalized = trackTag.trim().toLowerCase();
    if (normalized == 'university' || normalized == 'college' || normalized == 'admission') {
      return 'groups_${normalized}_0';
    }
    return 'groups_all_0';
  }

  /// Browses public groups from directory shard docs (1-2 reads total, zero collection scans).
  @override
  Future<List<DirectoryGroupItem>> browsePublicDirectory({String trackTag = ''}) async {
    final db = _db;
    if (db == null) return const [];
    final shardIds = <String>{
      if (trackTag.trim().isNotEmpty) _directoryShardId(trackTag),
      'groups_all_0',
    };
    final items = <DirectoryGroupItem>[];
    final seen = <String>{};
    for (final shardId in shardIds) {
      try {
        final snap = await db.collection('directory').doc(shardId).get();
        GroupsRemoteConfig.instance.recordRead('groups_directory', 1);
        final rawList = snap.data()?['groups'];
        if (rawList is List) {
          for (final raw in rawList) {
            if (raw is Map<String, dynamic>) {
              final item = DirectoryGroupItem.fromMap(raw);
              if (item.gid.isNotEmpty && seen.add(item.gid)) {
                items.add(item);
              }
            }
          }
        }
      } catch (e) {
        _handleFirestoreError(e);
      }
    }
    return items;
  }

  /// Submits a safety/abuse report for a group.
  @override
  Future<void> reportGroup({
    required String gid,
    required String reporterUid,
    required String reason,
  }) async {
    final db = _db;
    if (db == null) return;
    final trimmed = reason.trim();
    if (trimmed.isEmpty) return;
    await db.collection('groups').doc(gid).collection('reports').doc(reporterUid).set({
      'reason': trimmed.length > 500 ? trimmed.substring(0, 500) : trimmed,
      'reporterUid': reporterUid,
      'createdAt': FieldValue.serverTimestamp(),
    });
    GroupsRemoteConfig.instance.recordWrite('groups_report', 1);
  }

  /// Repairs group live totals/streak entries from `users/{uid}/stats/summary`
  /// on app open/resume so group entries stay consistent with the personal source of truth.
  @override
  Future<void> repairGroupEntriesFromSummary({
    required String uid,
    required String displayName,
    required List<String> groupIds,
  }) async {
    if (!GroupsRemoteConfig.instance.groupsEnabled ||
        GroupsRemoteConfig.instance.isCircuitBreakerTripped ||
        uid.isEmpty ||
        groupIds.isEmpty) {
      return;
    }
    final db = _db;
    if (db == null) return;

    final summary = await getPersonalStatsSummary(uid);
    final now = DateTime.now();
    final dk = StudyClock.dayKey(now);
    final wk = StudyClock.weekKey(now);
    final mk = StudyClock.monthKey(now);
    final safeName = displayName.trim().isEmpty ? 'Student' : displayName.trim();

    for (final gid in groupIds.take(GroupsRemoteConfig.instance.maxGroupsPerUser)) {
      try {
        await db.collection('groups').doc(gid).collection('live').doc('state').update({
          '$uid.n': safeName.length > 40 ? safeName.substring(0, 40) : safeName,
          '$uid.totals': {
            'd': StudyClock.lazyPeriodSeconds(summary.d, summary.dk, dk),
            'dk': dk,
            'w': StudyClock.lazyPeriodSeconds(summary.w, summary.wk, wk),
            'wk': wk,
            'm': StudyClock.lazyPeriodSeconds(summary.m, summary.mk, mk),
            'mk': mk,
          },
          '$uid.streak': {
            's': StudyClock.effectiveStreak(summary.s, summary.ls, now),
            'ls': summary.ls,
          },
          '$uid.lu': FieldValue.serverTimestamp(),
        });
        GroupsRemoteConfig.instance.recordWrite('groups_repair', 1);
      } catch (e) {
        debugPrint('[GROUPS] repair skip for $gid: $e');
      }
    }
  }
}
