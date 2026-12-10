// ignore_for_file: subtype_of_sealed_class
import 'package:chondrobindu/groups/models/study_group_models.dart';
import 'package:chondrobindu/groups/repositories/groups_repository.dart';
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
      expect(db.batchSetPaths, hasLength(5));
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

    test('UserProfile.fromMap preserves docId as uid when uid field is missing', () {
      final profile = UserProfile.fromMap({'displayName': 'Utso'}, 'doc_uid_1');
      expect(profile.uid, 'doc_uid_1');
    });
  });
}
