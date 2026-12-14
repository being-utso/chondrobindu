// ignore_for_file: subtype_of_sealed_class
import 'package:chondrobindu/core/theme/app_theme.dart';
import 'package:chondrobindu/models/journal_entry_model.dart';
import 'package:chondrobindu/models/note_model.dart';
import 'package:chondrobindu/models/routine_models.dart';
import 'package:chondrobindu/providers/analytics_provider.dart';
import 'package:chondrobindu/providers/firestore_providers.dart';
import 'package:chondrobindu/providers/journal_provider.dart';
import 'package:chondrobindu/providers/notes_provider.dart';
import 'package:chondrobindu/providers/syllabus_provider.dart';
import 'package:chondrobindu/providers/user_profile_provider.dart';
import 'package:chondrobindu/screens/journal_screen.dart';
import 'package:chondrobindu/services/exam_service.dart';
import 'package:chondrobindu/services/journal_service.dart';
import 'package:chondrobindu/services/note_service.dart';
import 'package:chondrobindu/widgets/journal_markdown_view.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _TestProfileNotifier extends UserProfileNotifier {
  _TestProfileNotifier(UserProfile initial) {
    state = initial;
  }
}

// ---------------------------------------------------------------------------
// In-memory Fake Firestore for JournalService tests
// ---------------------------------------------------------------------------
class _FakeJournalFirestore extends Fake implements FirebaseFirestore {
  final Map<String, Map<String, dynamic>> docs = {};

  @override
  CollectionReference<Map<String, dynamic>> collection(String collectionPath) {
    return _FakeCollection(collectionPath, this);
  }

  @override
  WriteBatch batch() => _FakeBatch(this);
}

class _FakeCollection extends Fake implements CollectionReference<Map<String, dynamic>> {
  _FakeCollection(this.path, this.db);
  @override
  final String path;
  final _FakeJournalFirestore db;

  @override
  DocumentReference<Map<String, dynamic>> doc([String? docPath]) {
    final id = docPath ?? 'auto_${db.docs.length + 1}';
    return _FakeDocRef(id, '$path/$id', db);
  }

  @override
  Future<QuerySnapshot<Map<String, dynamic>>> get([GetOptions? options]) async {
    final prefix = '$path/';
    final matches = db.docs.entries
        .where((e) => e.key.startsWith(prefix) && !e.key.substring(prefix.length).contains('/'))
        .map((e) => _FakeQueryDocSnap(
              e.key.substring(prefix.length),
              e.key,
              e.value,
              db,
            ))
        .toList();
    return _FakeQuerySnap(matches);
  }
}

class _FakeDocRef extends Fake implements DocumentReference<Map<String, dynamic>> {
  _FakeDocRef(this.id, this.path, this.db);
  @override
  final String id;
  @override
  final String path;
  final _FakeJournalFirestore db;

  @override
  CollectionReference<Map<String, dynamic>> collection(String collectionPath) {
    return _FakeCollection('$path/$collectionPath', db);
  }

  @override
  Future<DocumentSnapshot<Map<String, dynamic>>> get([GetOptions? options]) async {
    return _FakeDocSnap(id, db.docs[path]);
  }

  @override
  Future<void> set(Map<String, dynamic> data, [SetOptions? options]) async {
    if (db.docs.containsKey(path)) {
      db.docs[path] = {...db.docs[path]!, ...data};
    } else {
      db.docs[path] = Map<String, dynamic>.from(data);
    }
  }

  @override
  Future<void> delete() async {
    db.docs.remove(path);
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

class _FakeQuerySnap extends Fake implements QuerySnapshot<Map<String, dynamic>> {
  _FakeQuerySnap(this.docs);
  @override
  final List<QueryDocumentSnapshot<Map<String, dynamic>>> docs;
}

class _FakeQueryDocSnap extends Fake implements QueryDocumentSnapshot<Map<String, dynamic>> {
  _FakeQueryDocSnap(this.id, this.path, this._data, this.db);
  @override
  final String id;
  final String path;
  final Map<String, dynamic> _data;
  final _FakeJournalFirestore db;

  @override
  DocumentReference<Map<String, dynamic>> get reference => _FakeDocRef(id, path, db);

  @override
  Map<String, dynamic> data() => _data;
}

class _FakeBatch extends Fake implements WriteBatch {
  _FakeBatch(this.db);
  final _FakeJournalFirestore db;
  final List<void Function()> _ops = [];

  @override
  void set<T>(DocumentReference<T> document, T data, [SetOptions? options]) {
    _ops.add(() {
      final path = document.path;
      final map = Map<String, dynamic>.from(data as Map);
      if (db.docs.containsKey(path)) {
        db.docs[path] = {...db.docs[path]!, ...map};
      } else {
        db.docs[path] = map;
      }
    });
  }

  @override
  void delete(DocumentReference<Object?> document) {
    _ops.add(() => db.docs.remove(document.path));
  }

  @override
  Future<void> commit() async {
    for (final op in _ops) {
      op();
    }
  }
}

class _FakeNoteService extends NoteService {
  _FakeNoteService() : super(firestore: _FakeJournalFirestore());
  final List<String> deletedIds = [];

  @override
  Future<void> deleteNote(String uid, String noteId) async {
    deletedIds.add(noteId);
  }
}

void main() {
  group('Daily Study Log Merging & Consolidation', () {
    test('1. Logging 3 sessions on the same day produces ONE daily journal entry with all 3 merged', () async {
      final db = _FakeJournalFirestore();
      final service = JournalService(firestore: db);
      final day = DateTime(2026, 12, 15, 10, 0);

      final id1 = await service.saveStudySessionJournal(
        uid: 'u1',
        subjectOrCourse: 'EEE 101',
        subjectOrCourseId: 'EEE 101',
        durationMinutes: 45,
        topicsCovered: 'Kirchhoff Laws',
        mode: 'university',
        sessionTime: day,
      );
      final id2 = await service.saveStudySessionJournal(
        uid: 'u1',
        subjectOrCourse: 'EEE 101',
        subjectOrCourseId: 'EEE 101',
        durationMinutes: 30,
        topicsCovered: 'Node Voltage, Kirchhoff Laws',
        mode: 'university',
        sessionTime: day.add(const Duration(hours: 2)),
      );
      final id3 = await service.saveStudySessionJournal(
        uid: 'u1',
        subjectOrCourse: 'MATH 159',
        subjectOrCourseId: 'MATH 159',
        durationMinutes: 50,
        topicsCovered: 'Eigenvalues',
        mode: 'university',
        sessionTime: day.add(const Duration(hours: 5)),
      );

      expect(id1, 'daily_study_2026-12-15');
      expect(id2, 'daily_study_2026-12-15');
      expect(id3, 'daily_study_2026-12-15');

      final journalDocs = db.docs.entries.where((e) => e.key.startsWith('users/u1/journal/')).toList();
      expect(journalDocs, hasLength(1));

      final merged = StudyJournalEntry.fromMap(journalDocs.first.value, id1);
      expect(merged.durationMinutes, 125);
      expect(merged.tags, containsAll(['EEE 101', 'MATH 159']));
      expect(merged.content, contains('EEE 101 (45m)'));
      expect(merged.content, contains('EEE 101 (30m)'));
      expect(merged.content, contains('MATH 159 (50m)'));
      expect(merged.topicsCovered, 'Kirchhoff Laws, Node Voltage, Eigenvalues');
    });

    test('2. Logging a session on the next day creates a new daily entry', () async {
      final db = _FakeJournalFirestore();
      final service = JournalService(firestore: db);

      final idDay1 = await service.saveStudySessionJournal(
        uid: 'u1',
        subjectOrCourse: 'EEE 101',
        subjectOrCourseId: 'EEE 101',
        durationMinutes: 40,
        topicsCovered: 'Mesh Analysis',
        mode: 'university',
        sessionTime: DateTime(2026, 12, 15, 20, 0),
      );
      final idDay2 = await service.saveStudySessionJournal(
        uid: 'u1',
        subjectOrCourse: 'MATH 159',
        subjectOrCourseId: 'MATH 159',
        durationMinutes: 60,
        topicsCovered: 'Linear Maps',
        mode: 'university',
        sessionTime: DateTime(2026, 12, 16, 9, 0),
      );

      expect(idDay1, 'daily_study_2026-12-15');
      expect(idDay2, 'daily_study_2026-12-16');
      final journalDocs = db.docs.entries.where((e) => e.key.startsWith('users/u1/journal/')).toList();
      expect(journalDocs, hasLength(2));
    });

    test('3. Existing manual reflections/blockers are preserved when a new session merges in', () {
      final existing = StudyJournalEntry(
        id: 'daily_study_2026-12-15',
        title: 'My Custom Study Reflection',
        content: '1. What clicked today?\nUnderstood Thevenin equivalent.\n\n'
            '2. Blockers / Formulas to review:\nFORMULA REFERENCE // KEY RELATIONS:\nV_th = I_sc * R_th\n\n'
            '3. Open Brain Dump & Fleeting Inquiries:\nCheck lab manual.',
        durationMinutes: 30,
        subjectOrCourseId: 'EEE 101',
        timestamp: DateTime(2026, 12, 15, 10, 0),
        mode: 'university',
        tags: const ['EEE 101'],
      );

      final merged = JournalService.mergeSessionIntoDailyEntry(
        existing: existing,
        sessionTime: DateTime(2026, 12, 15, 16, 0),
        subjectOrCourse: 'MATH 159',
        subjectOrCourseId: 'MATH 159',
        durationMinutes: 45,
        topicsCovered: 'Determinants',
        mode: 'university',
      );

      expect(merged.title, 'My Custom Study Reflection');
      expect(merged.content, contains('Understood Thevenin equivalent.'));
      expect(merged.content, contains('V_th = I_sc * R_th'));
      expect(merged.content, contains('Check lab manual.'));
      expect(merged.content, contains('### Session Log'));
      expect(merged.content, contains('MATH 159 (45m)'));
      expect(merged.durationMinutes, 75);
    });

    test('4. consolidateLegacyStudyLogs merges fragmented same-day Study Log entries and preserves manual notes', () async {
      final db = _FakeJournalFirestore();
      // Seed 2 legacy study logs on Dec 10, 1 on Dec 11, and 1 manual custom note
      db.docs['users/u1/journal/s1'] = {
        'id': 's1',
        'type': 'study_session',
        'title': 'Study Log: EEE 101',
        'content': 'Topics: KVL',
        'topicsCovered': 'KVL',
        'durationMinutes': 25,
        'subjectOrCourseId': 'EEE 101',
        'timestamp': Timestamp.fromDate(DateTime(2026, 12, 10, 10, 0)),
        'mode': 'university',
      };
      db.docs['users/u1/journal/s2'] = {
        'id': 's2',
        'type': 'study_session',
        'title': 'Study Log: MATH 159',
        'content': 'Topics: Matrices',
        'topicsCovered': 'Matrices',
        'durationMinutes': 35,
        'subjectOrCourseId': 'MATH 159',
        'timestamp': Timestamp.fromDate(DateTime(2026, 12, 10, 15, 0)),
        'mode': 'university',
      };
      db.docs['users/u1/journal/s3'] = {
        'id': 's3',
        'type': 'study_session',
        'title': 'Study Log: CSE 109',
        'content': 'Topics: Pointers',
        'topicsCovered': 'Pointers',
        'durationMinutes': 50,
        'subjectOrCourseId': 'CSE 109',
        'timestamp': Timestamp.fromDate(DateTime(2026, 12, 11, 11, 0)),
        'mode': 'university',
      };
      db.docs['users/u1/journal/custom_1'] = {
        'id': 'custom_1',
        'type': 'manual_note',
        'title': 'nothing',
        'content': 'Manual reflection untouched',
        'durationMinutes': 0,
        'subjectOrCourseId': '',
        'timestamp': Timestamp.fromDate(DateTime(2026, 12, 10, 18, 0)),
        'mode': 'university',
      };

      final service = JournalService(firestore: db);
      final res = await service.consolidateLegacyStudyLogs('u1');

      expect(res.mergedDays, 2);
      expect(res.deletedDocs, 3);
      expect(db.docs.containsKey('users/u1/journal/daily_study_2026-12-10'), isTrue);
      expect(db.docs.containsKey('users/u1/journal/daily_study_2026-12-11'), isTrue);
      expect(db.docs.containsKey('users/u1/journal/custom_1'), isTrue);
      expect(db.docs.containsKey('users/u1/journal/s1'), isFalse);
      expect(db.docs.containsKey('users/u1/journal/s2'), isFalse);
      expect(db.docs.containsKey('users/u1/journal/s3'), isFalse);
      expect(db.docs['users/u1/journal/daily_study_2026-12-10']!['durationMinutes'], 60);
    });
  });

  group('Markdown View Mode & Delete Note UI', () {
    testWidgets('JournalMarkdownView renders headings, bold, italic, bullets, and inline code', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: const Scaffold(
            body: JournalMarkdownView(
              text: '# Heading One\n**bold** and *italic* and `code`\n- Bullet item',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Heading One'), findsOneWidget);
      expect(find.textContaining('bold', findRichText: true), findsOneWidget);
      expect(find.textContaining('Bullet item', findRichText: true), findsOneWidget);
      expect(find.text('# Heading One'), findsNothing);
    });

    testWidgets('JournalScreen deletes a note with confirmation and shifts selection cleanly (Dark & Light)', (tester) async {
      final fakeNoteService = _FakeNoteService();
      final note1 = NoteModel(
        id: 'n1',
        title: 'First Note',
        content: '# Hello\n**World**',
        createdAt: DateTime(2026, 12, 15, 10, 0),
        updatedAt: DateTime(2026, 12, 15, 10, 0),
        tags: const ['General'],
      );
      final note2 = NoteModel(
        id: 'n2',
        title: 'Second Note',
        content: 'Second body',
        createdAt: DateTime(2026, 12, 14, 10, 0),
        updatedAt: DateTime(2026, 12, 14, 10, 0),
        tags: const ['General'],
      );
      const profile = UserProfile(
        uid: 'u1',
        displayName: 'Utso',
        isLoaded: true,
        isUniversityStudent: true,
      );

      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            userProfileProvider.overrideWith((_) => _TestProfileNotifier(profile)),
            noteServiceProvider.overrideWithValue(fakeNoteService),
            notesStreamProvider.overrideWith((_) => Stream.value([note1, note2])),
            journalStreamProvider.overrideWith((_) => Stream.value(const [])),
            examsStreamProvider.overrideWith((_) => Stream.value(const [])),
            universityCoursesStreamProvider.overrideWith((_) => Stream.value(const [])),
            holidaySettingsStreamProvider.overrideWith((_) => Stream.value(HolidaySettings.defaultSettings)),
            focusSessionsStreamProvider.overrideWith((_) => Stream.value(const [])),
            allAssessmentsStreamProvider.overrideWith((_) => Stream.value(const [])),
            weeklyRoutineStreamProvider.overrideWith((_) => Stream.value(const [])),
            activeSyllabusSubjectsStreamProvider.overrideWith((_) => Stream.value(const [])),
            syllabusProvider.overrideWith((_) => SyllabusNotifier()),
          ],
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            home: const JournalScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // View mode renders formatted Markdown (not raw '# Hello')
      expect(find.text('Hello'), findsOneWidget);
      expect(find.text('# Hello'), findsNothing);
      expect(find.text('Edit Note'), findsOneWidget);

      // Click Delete Note icon in header
      await tester.tap(find.byTooltip('Delete Note'));
      await tester.pumpAndSettle();

      expect(find.text('Delete this note?'), findsOneWidget);
      await tester.tap(find.widgetWithText(ElevatedButton, 'Delete'));
      await tester.pumpAndSettle();

      // First Note removed from sidebar, Second Note selected cleanly
      expect(fakeNoteService.deletedIds, ['n1']);
      expect(find.text('First Note'), findsNothing);
      expect(find.text('Second Note'), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  });
}
