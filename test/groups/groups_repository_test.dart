// ignore_for_file: subtype_of_sealed_class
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
  });
}
