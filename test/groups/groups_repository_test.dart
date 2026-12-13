// ignore_for_file: subtype_of_sealed_class
import 'package:chondrobindu/groups/config/groups_remote_config.dart';
import 'package:chondrobindu/groups/models/study_group_models.dart';
import 'package:chondrobindu/groups/repositories/groups_repository.dart';
import 'package:chondrobindu/groups/repositories/mock_groups_repository.dart';
import 'package:chondrobindu/models/user_profile.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';

class _RecordingFirestore extends Fake implements FirebaseFirestore {
  final List<String> docPaths = [];
  final List<String> batchSetPaths = [];

  @override
  CollectionReference<Map<String, dynamic>> collection(String collectionPath) {
    assert(collectionPath.isNotEmpty, 'collectionPath must be non-empty');
    return _RecordingCollection(collectionPath, this);
  }

  @override
  WriteBatch batch() => _RecordingWriteBatch(this);
}

class _PruningFirestore extends Fake implements FirebaseFirestore {
  _PruningFirestore(this.groupDocs);
  final Map<String, Map<String, dynamic>?> groupDocs;
  final List<String> batchSetPaths = [];
  final List<Map<String, dynamic>> userSetPayloads = [];

  @override
  CollectionReference<Map<String, dynamic>> collection(String collectionPath) {
    return _PruningCollection(collectionPath, this);
  }

  @override
  WriteBatch batch() => _PruningWriteBatch(this);
}

class _PruningCollection extends Fake implements CollectionReference<Map<String, dynamic>> {
  _PruningCollection(this.path, this.db);
  @override
  final String path;
  final _PruningFirestore db;

  @override
  DocumentReference<Map<String, dynamic>> doc([String? docPath]) {
    final resolved = docPath ?? 'new_group_1';
    return _PruningDocRef(resolved, '$path/$resolved', db);
  }
}

class _PruningDocRef extends Fake implements DocumentReference<Map<String, dynamic>> {
  _PruningDocRef(this.id, this.path, this.db);
  @override
  final String id;
  @override
  final String path;
  final _PruningFirestore db;

  @override
  CollectionReference<Map<String, dynamic>> collection(String collectionPath) {
    return _PruningCollection('$path/$collectionPath', db);
  }

  @override
  Future<DocumentSnapshot<Map<String, dynamic>>> get([GetOptions? options]) async {
    return _FakeDocSnap(id, db.groupDocs[id]);
  }

  @override
  Future<void> set(Map<String, dynamic> data, [SetOptions? options]) async {
    if (path.startsWith('users/')) {
      db.userSetPayloads.add(data);
    }
  }
}

class _FakeDocSnap extends Fake implements DocumentSnapshot<Map<String, dynamic>> {
  _FakeDocSnap(this.id, this._data);
  @override
  final String id;
  final Map<String, dynamic>? _data;

  @override
  bool get exists => _data != null;

  @override
  Map<String, dynamic>? data() => _data;
}

class _PruningWriteBatch extends Fake implements WriteBatch {
  _PruningWriteBatch(this.db);
  final _PruningFirestore db;

  @override
  void set<T>(DocumentReference<T> document, T data, [SetOptions? options]) {
    db.batchSetPaths.add(document.path);
  }

  @override
  Future<void> commit() async {}
}

class _RecordingCollection extends Fake implements CollectionReference<Map<String, dynamic>> {
  _RecordingCollection(this.path, this.db);

  @override
  final String path;
  final _RecordingFirestore db;

  @override
  DocumentReference<Map<String, dynamic>> doc([String? docPath]) {
    if (docPath != null && docPath.isEmpty) {
      throw ArgumentError('A document path must be a non-empty string');
    }
    final resolved = docPath ?? 'auto_${db.docPaths.length + 1}';
    final fullPath = '$path/$resolved';
    db.docPaths.add(fullPath);
    return _RecordingDocRef(resolved, fullPath, db);
  }
}

class _RecordingDocRef extends Fake implements DocumentReference<Map<String, dynamic>> {
  _RecordingDocRef(this.id, this.path, this.db);

  @override
  final String id;
  @override
  final String path;
  final _RecordingFirestore db;

  @override
  CollectionReference<Map<String, dynamic>> collection(String collectionPath) {
    assert(collectionPath.isNotEmpty, 'collectionPath must be non-empty');
    return _RecordingCollection('$path/$collectionPath', db);
  }
}

class _RecordingWriteBatch extends Fake implements WriteBatch {
  _RecordingWriteBatch(this.db);
  final _RecordingFirestore db;

  @override
  void set<T>(DocumentReference<T> document, T data, [SetOptions? options]) {
    db.batchSetPaths.add(document.path);
  }

  @override
  Future<void> commit() async {}
}

class _FakeUser extends Fake implements User {
  _FakeUser(this.uid);
  @override
  final String uid;
}

class _FakeAuth extends Fake implements FirebaseAuth {
  _FakeAuth(this.currentUser);
  @override
  final User? currentUser;
}

class _FailingGetFirestore extends Fake implements FirebaseFirestore {
  @override
  CollectionReference<Map<String, dynamic>> collection(String collectionPath) {
    return _FailingCollection(collectionPath);
  }
}

class _FailingCollection extends Fake implements CollectionReference<Map<String, dynamic>> {
  _FailingCollection(this.path);
  @override
  final String path;

  @override
  DocumentReference<Map<String, dynamic>> doc([String? docPath]) {
    return _FailingDocRef('$path/${docPath ?? 'id'}');
  }
}

class _FailingDocRef extends Fake implements DocumentReference<Map<String, dynamic>> {
  _FailingDocRef(this.path);
  @override
  final String path;

  @override
  Future<DocumentSnapshot<Map<String, dynamic>>> get([GetOptions? options]) async {
    throw FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied');
  }
}

void main() {
  group('GroupsRepository empty-path & createGroup guards', () {
    test('createGroup succeeds with empty description and All Tracks (trackTag: "")', () async {
      final db = _RecordingFirestore();
      final repo = GroupsRepository(firestore: db, auth: _FakeAuth(_FakeUser('user_abc')));

      final group = await repo.createGroup(
        uid: 'user_abc',
        displayName: 'Utso',
        name: 'Test',
        description: '',
        visibility: GroupVisibility.invite,
        cap: 30,
        trackTag: '',
      );

      expect(group.name, 'Test');
      expect(group.ownerUid, 'user_abc');
      expect(group.trackTag, '');
      expect(group.cap, 30);
      expect(db.batchSetPaths, hasLength(7));
      expect(db.batchSetPaths, contains('group_names/test'));
      expect(db.batchSetPaths, contains('directory/groups_all_0'));
      for (final p in db.batchSetPaths) {
        expect(p.split('/').every((seg) => seg.isNotEmpty), isTrue, reason: 'Empty segment in $p');
      }
    });

    test('createGroup resolves uid from FirebaseAuth.currentUser when caller passes empty uid', () async {
      final db = _RecordingFirestore();
      final repo = GroupsRepository(firestore: db, auth: _FakeAuth(_FakeUser('auth_uid_99')));

      final group = await repo.createGroup(
        uid: '',
        displayName: 'Utso',
        name: 'Test',
        visibility: GroupVisibility.invite,
        cap: 30,
        trackTag: '',
      );

      expect(group.ownerUid, 'auth_uid_99');
      expect(db.batchSetPaths.any((p) => p == 'users/auth_uid_99'), isTrue);
    });

    test('createGroup throws clear ArgumentError when both uid and auth user are empty', () async {
      final db = _RecordingFirestore();
      final repo = GroupsRepository(firestore: db, auth: _FakeAuth(null));

      expect(
        () => repo.createGroup(
          uid: '',
          displayName: 'Utso',
          name: 'Test',
          visibility: GroupVisibility.invite,
          cap: 30,
          trackTag: '',
        ),
        throwsA(isA<ArgumentError>()),
      );
    });

    test('UserProfile.fromMap preserves docId as uid and reads groupIds', () {
      final profile = UserProfile.fromMap({
        'displayName': 'Utso',
        'groupIds': ['g1', 'g2'],
      }, 'doc_uid_1');
      expect(profile.uid, 'doc_uid_1');
      expect(profile.groupIds, ['g1', 'g2']);
    });

    test('StudyGroup.fromMap parses real Firestore fields null-safely', () {
      final g = StudyGroup.fromMap('g_real_1', {
        'admins': ['u2'],
        'cap': 30,
        'createdAt': Timestamp.fromDate(DateTime.utc(2026, 12, 10)),
        'deleted': false,
        'description': '',
        'inviteCode': 'ab12cd',
        'memberCount': 1,
        'name': 'Test',
        'ownerUid': 'u1',
        'rev': 1,
        'visibility': 'invite',
      });
      expect(g.gid, 'g_real_1');
      expect(g.name, 'Test');
      expect(g.admins, ['u2']);
      expect(g.inviteCode, 'AB12CD');
      expect(g.trackTag, '');
      expect(g.createdAt?.toUtc(), DateTime.utc(2026, 12, 10));
    });

    test('getMyGroups rethrows when all group fetches fail instead of returning empty', () async {
      final repo = GroupsRepository(firestore: _FailingGetFirestore(), auth: _FakeAuth(_FakeUser('u1')));
      expect(
        () => repo.getMyGroups(['g1']),
        throwsA(isA<FirebaseException>()),
      );
    });

    test('StudyGroup.normalizeNameKey & isTrackEligible work consistently', () {
      expect(StudyGroup.normalizeNameKey('  Test / Group  '), 'test-group');
      expect(StudyGroup.normalizeNameKey('Test'), StudyGroup.normalizeNameKey('test'));
      expect(StudyGroup.isTrackEligible(groupTrackTag: '', userTrackTag: 'college'), isTrue);
      expect(StudyGroup.isTrackEligible(groupTrackTag: 'university', userTrackTag: 'college'), isFalse);
      expect(StudyGroup.isTrackEligible(groupTrackTag: 'college', userTrackTag: 'hsc'), isTrue);
    });

    test('MockGroupsRepository rejects duplicate group names & wrong-stream joins', () async {
      final repo = MockGroupsRepository(enableSimulation: false);
      await repo.createGroup(uid: 'u1', displayName: 'Utso', name: 'Unique Circle');
      expect(
        () => repo.createGroup(uid: 'u2', displayName: 'Ayan', name: 'unique   circle'),
        throwsA(isA<StateError>()),
      );
      expect(
        () => repo.joinByInviteCode(
          uid: 'u3',
          displayName: 'HSC Peer',
          rawCode: 'CB7K4M',
          userTrackTag: 'college',
        ),
        throwsA(isA<StateError>()),
      );
    });

    test('deleted/missing groupIds are pruned and do not block creating a new group', () async {
      final db = _PruningFirestore({
        'g_active_1': {
          'name': 'Active 1',
          'ownerUid': 'u1',
          'visibility': 'invite',
          'cap': 30,
          'memberCount': 1,
          'deleted': false,
          'rev': 1,
        },
        'g_active_2': {
          'name': 'Active 2',
          'ownerUid': 'u1',
          'visibility': 'invite',
          'cap': 30,
          'memberCount': 1,
          'deleted': false,
          'rev': 1,
        },
        'g_deleted_1': {
          'name': 'Deleted 1',
          'ownerUid': 'u1',
          'visibility': 'invite',
          'cap': 30,
          'memberCount': 1,
          'deleted': true,
          'rev': 1,
        },
        // g_missing_1 and g_missing_2 are null (missing)
      });
      final repo = GroupsRepository(firestore: db, auth: _FakeAuth(_FakeUser('u1')));

      final staleIds = List<String>.generate(12, (i) => 'g_missing_$i');
      final created = await repo.createGroup(
        uid: 'u1',
        displayName: 'Utso',
        name: 'Fresh Group',
        currentGroupIds: ['g_active_1', 'g_active_2', 'g_deleted_1', ...staleIds],
      );

      expect(created.name, 'Fresh Group');
      expect(db.userSetPayloads, hasLength(1));
      expect(db.batchSetPaths, contains('groups/new_group_1'));
    });

    test('GroupsRemoteConfig defaults to 15 joined groups and 15 simultaneous broadcasts', () {
      expect(GroupsRemoteConfig.instance.maxGroupsPerUser, 15);
      expect(GroupsRemoteConfig.instance.maxActiveBroadcastGroups, 15);
    });

    test('softDeleteGroup performs clean hard-delete of group, subcollections, locks, and owner groupIds', () async {
      final db = _HardDeleteFirestore(
        groupData: {
          'name': 'Hard Delete Group',
          'ownerUid': 'u1',
          'inviteCode': 'HD1234',
          'trackTag': '',
          'visibility': 'invite',
        },
        subcollections: {
          'groups/g_hd/live': ['state'],
          'groups/g_hd/members': ['u1', 'u2'],
          'groups/g_hd/join_requests': ['u3'],
        },
      );
      final repo = GroupsRepository(firestore: db, auth: _FakeAuth(_FakeUser('u1')));

      await repo.softDeleteGroup(gid: 'g_hd');

      expect(db.deletedPaths, containsAll([
        'groups/g_hd/live/state',
        'groups/g_hd/members/u1',
        'groups/g_hd/members/u2',
        'groups/g_hd/join_requests/u3',
        'group_names/hard-delete-group',
        'invites/HD1234',
        'groups/g_hd',
      ]));
      expect(db.batchSetPaths, contains('users/u1'));
    });
  });
}

class _HardDeleteFirestore extends Fake implements FirebaseFirestore {
  _HardDeleteFirestore({
    required this.groupData,
    required this.subcollections,
  });

  final Map<String, dynamic> groupData;
  final Map<String, List<String>> subcollections;
  final List<String> deletedPaths = [];
  final List<String> batchSetPaths = [];

  @override
  CollectionReference<Map<String, dynamic>> collection(String collectionPath) {
    return _HardDeleteCollection(collectionPath, this);
  }

  @override
  WriteBatch batch() => _HardDeleteBatch(this);
}

class _HardDeleteCollection extends Fake implements CollectionReference<Map<String, dynamic>> {
  _HardDeleteCollection(this.path, this.db);
  @override
  final String path;
  final _HardDeleteFirestore db;

  @override
  DocumentReference<Map<String, dynamic>> doc([String? docPath]) {
    final id = docPath ?? 'auto';
    return _HardDeleteDocRef(id, '$path/$id', db);
  }

  @override
  Future<QuerySnapshot<Map<String, dynamic>>> get([GetOptions? options]) async {
    final ids = db.subcollections[path] ?? const <String>[];
    return _HardDeleteQuerySnap(
      ids.map((id) => _HardDeleteQueryDocSnap(id, '$path/$id', db)).toList(),
    );
  }
}

class _HardDeleteDocRef extends Fake implements DocumentReference<Map<String, dynamic>> {
  _HardDeleteDocRef(this.id, this.path, this.db);
  @override
  final String id;
  @override
  final String path;
  final _HardDeleteFirestore db;

  @override
  CollectionReference<Map<String, dynamic>> collection(String collectionPath) {
    return _HardDeleteCollection('$path/$collectionPath', db);
  }

  @override
  Future<DocumentSnapshot<Map<String, dynamic>>> get([GetOptions? options]) async {
    if (path == 'groups/g_hd') {
      return _FakeDocSnap(id, db.groupData);
    }
    return _FakeDocSnap(id, null);
  }
}

class _HardDeleteQuerySnap extends Fake implements QuerySnapshot<Map<String, dynamic>> {
  _HardDeleteQuerySnap(this.docs);
  @override
  final List<QueryDocumentSnapshot<Map<String, dynamic>>> docs;
}

class _HardDeleteQueryDocSnap extends Fake implements QueryDocumentSnapshot<Map<String, dynamic>> {
  _HardDeleteQueryDocSnap(this.id, this.path, this.db);
  @override
  final String id;
  final String path;
  final _HardDeleteFirestore db;

  @override
  DocumentReference<Map<String, dynamic>> get reference => _HardDeleteDocRef(id, path, db);
}

class _HardDeleteBatch extends Fake implements WriteBatch {
  _HardDeleteBatch(this.db);
  final _HardDeleteFirestore db;

  @override
  void delete(DocumentReference<Object?> document) {
    db.deletedPaths.add(document.path);
  }

  @override
  void set<T>(DocumentReference<T> document, T data, [SetOptions? options]) {
    db.batchSetPaths.add(document.path);
  }

  @override
  Future<void> commit() async {}
}
