import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import '../models/journal_entry_model.dart';

/// Service managing study session journal entries stored in `users/{uid}/journal/`
class JournalService {
  final FirebaseFirestore _firestore;

  JournalService({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> _userJournalRef(String uid) {
    return _firestore.collection('users').doc(uid).collection('journal');
  }

  /// Deterministic document ID for a day's auto-generated study log.
  static String dailyLogIdForDate(DateTime date) {
    return 'daily_study_${DateFormat('yyyy-MM-dd').format(date)}';
  }

  /// Default title for a daily study log.
  static String defaultDailyTitle(DateTime date) {
    return 'Daily Study Log — ${DateFormat('MMM d, yyyy').format(date)}';
  }

  /// Pure helper that merges a single study session into an existing daily entry
  /// without overwriting user-written reflection/blocker/brain-dump sections.
  static StudyJournalEntry mergeSessionIntoDailyEntry({
    StudyJournalEntry? existing,
    required DateTime sessionTime,
    required String subjectOrCourse,
    required String subjectOrCourseId,
    required int durationMinutes,
    required String topicsCovered,
    String? reflections,
    required String mode,
  }) {
    final dailyId = dailyLogIdForDate(sessionTime);
    final defaultTitle = defaultDailyTitle(sessionTime);

    // Keep user-customized title if it isn't an auto-generated title
    final existingTitle = existing?.title.trim() ?? '';
    final isCustomTitle = existingTitle.isNotEmpty &&
        !existingTitle.startsWith('Daily Study Log') &&
        !existingTitle.startsWith('Study Log:');
    final title = isCustomTitle ? existingTitle : defaultTitle;

    // Deduplicated union of course/subject tags
    final tagSet = <String>{
      if (existing != null) ...existing.tags,
      if (existing != null && existing.subjectOrCourseId.trim().isNotEmpty)
        existing.subjectOrCourseId.trim(),
      if (subjectOrCourseId.trim().isNotEmpty) subjectOrCourseId.trim(),
      if (subjectOrCourse.trim().isNotEmpty) subjectOrCourse.trim(),
    };

    // Deduplicated topics
    final topicList = <String>[];
    final seenTopics = <String>{};
    void addTopics(String? raw) {
      if (raw == null || raw.trim().isEmpty) return;
      for (final part in raw.split(',')) {
        final t = part.trim();
        if (t.isEmpty) continue;
        final lower = t.toLowerCase();
        if (seenTopics.add(lower)) {
          topicList.add(t);
        }
      }
    }

    addTopics(existing?.topicsCovered);
    addTopics(topicsCovered);
    if (topicList.length > 1) {
      topicList.removeWhere((t) => t.toLowerCase() == 'general study');
    }
    final mergedTopics = topicList.join(', ');

    // Build session bullet line
    final timeStr = DateFormat('hh:mm a').format(sessionTime);
    final courseLabel =
        subjectOrCourse.trim().isNotEmpty ? subjectOrCourse.trim() : 'Study Session';
    final cleanTopics = topicsCovered
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toSet()
        .join(', ');
    final bullet = StringBuffer(
      '• $timeStr · $courseLabel (${durationMinutes}m)',
    );
    if (cleanTopics.isNotEmpty) {
      bullet.write(' — Topics: $cleanTopics');
    }
    if (reflections != null && reflections.trim().isNotEmpty) {
      bullet.write('\n  Note: ${reflections.trim()}');
    }
    final newBullet = bullet.toString();

    // Merge content while preserving any user-written reflections / sections
    final existingContent = existing?.content ?? '';
    final mergedContent = _mergeSessionBulletIntoContent(
      existingContent: existingContent,
      newBullet: newBullet,
    );

    // Combined reflections
    final mergedReflections = _mergeReflections(
      existing?.reflections,
      reflections,
    );

    final primarySubjectId = (existing?.subjectOrCourseId.trim().isNotEmpty == true)
        ? existing!.subjectOrCourseId
        : subjectOrCourseId;

    return StudyJournalEntry(
      id: dailyId,
      type: 'study_session',
      title: title,
      content: mergedContent,
      topicsCovered: mergedTopics.isNotEmpty ? mergedTopics : null,
      reflections: mergedReflections,
      durationMinutes: (existing?.durationMinutes ?? 0) + durationMinutes,
      subjectOrCourseId: primarySubjectId,
      timestamp: sessionTime,
      mode: mode,
      tags: tagSet.toList(),
    );
  }

  static String _mergeSessionBulletIntoContent({
    required String existingContent,
    required String newBullet,
  }) {
    final trimmed = existingContent.trim();
    if (trimmed.isEmpty) {
      return '### Session Log\n$newBullet';
    }

    if (trimmed.contains('### Session Log')) {
      final lines = existingContent.split('\n');
      final out = <String>[];
      bool inserted = false;
      bool inSessionLog = false;

      for (int i = 0; i < lines.length; i++) {
        final line = lines[i];
        if (line.trim() == '### Session Log') {
          inSessionLog = true;
          out.add(line);
          continue;
        }
        if (inSessionLog && _isStructuredSectionHeader(line)) {
          if (!inserted) {
            out.add(newBullet);
            out.add('');
            inserted = true;
          }
          inSessionLog = false;
        }
        out.add(line);
      }

      if (!inserted) {
        if (out.isNotEmpty && out.last.trim().isNotEmpty) {
          // Append directly under existing bullets
        }
        out.add(newBullet);
      }
      return out.join('\n').trim();
    }

    // Legacy single-session content ("Topics: ...\nNotes: ...") or user-written sections:
    // Preserve existing content untouched and append ### Session Log cleanly.
    return '$trimmed\n\n### Session Log\n$newBullet';
  }

  static bool _isStructuredSectionHeader(String line) {
    final t = line.trim();
    return t.startsWith('1. What clicked today?') ||
        t.startsWith('2. Blockers') ||
        t.startsWith('3. Open Brain Dump') ||
        t.startsWith('TOMORROW\'S TACTICAL PRIORITIES');
  }

  static String? _mergeReflections(String? existing, String? incoming) {
    final a = existing?.trim() ?? '';
    final b = incoming?.trim() ?? '';
    if (a.isEmpty && b.isEmpty) return null;
    if (a.isEmpty) return b;
    if (b.isEmpty || a.contains(b)) return a;
    return '$a\n$b';
  }

  /// Saves/merges a completed study session into ONE daily journal entry
  /// (`daily_study_YYYY-MM-DD`) in `users/{uid}/journal/` and `users/{uid}/notes/`.
  Future<String> saveStudySessionJournal({
    required String uid,
    String? entryId,
    required String subjectOrCourse,
    required String subjectOrCourseId,
    required int durationMinutes,
    required String topicsCovered,
    String? reflections,
    required String mode,
    DateTime? sessionTime,
  }) async {
    if (uid.isEmpty) return '';

    final now = sessionTime ?? DateTime.now();
    final dailyId = (entryId != null && entryId.startsWith('daily_study_'))
        ? entryId
        : dailyLogIdForDate(now);
    final docRef = _userJournalRef(uid).doc(dailyId);

    // Single deterministic point-get (0 queries) so existing user edits are preserved
    StudyJournalEntry? existing;
    try {
      final snap = await docRef.get();
      if (snap.exists && snap.data() != null) {
        existing = StudyJournalEntry.fromMap(snap.data()!, snap.id);
      }
    } catch (e) {
      debugPrint('Error reading existing daily journal entry: $e');
    }

    final merged = mergeSessionIntoDailyEntry(
      existing: existing,
      sessionTime: now,
      subjectOrCourse: subjectOrCourse,
      subjectOrCourseId: subjectOrCourseId,
      durationMinutes: durationMinutes,
      topicsCovered: topicsCovered,
      reflections: reflections,
      mode: mode,
    );

    await docRef.set(merged.toMap(), SetOptions(merge: true));

    // Also sync to notes collection with 'Study Session' tag
    try {
      final noteRef =
          _firestore.collection('users').doc(uid).collection('notes').doc(dailyId);
      await noteRef.set({
        'id': dailyId,
        'title': merged.title,
        'content': merged.content,
        'createdAt': Timestamp.fromDate(existing?.timestamp ?? now),
        'updatedAt': Timestamp.fromDate(now),
        'isPinned': false,
        'tags': {
          'Study Session',
          if (mode == 'university') 'University' else 'Admission',
          ...merged.tags,
        }.toList(),
        'type': 'study_session',
        'durationMinutes': merged.durationMinutes,
        'subjectOrCourseId': merged.subjectOrCourseId,
      }, SetOptions(merge: true));
    } catch (e) {
      debugPrint('Error syncing journal note: $e');
    }

    return dailyId;
  }

  /// Consolidates legacy per-session `Study Log:` entries into one
  /// `daily_study_YYYY-MM-DD` entry per calendar day and batch-deletes duplicates.
  Future<({int mergedDays, int deletedDocs})> consolidateLegacyStudyLogs(
      String uid) async {
    if (uid.isEmpty) return (mergedDays: 0, deletedDocs: 0);

    final snap = await _userJournalRef(uid).get();
    final entries = snap.docs
        .map((d) => StudyJournalEntry.fromMap(d.data(), d.id))
        .toList();

    // Group only auto-generated study logs; leave manual custom notes untouched
    final byDay = <String, List<StudyJournalEntry>>{};
    for (final entry in entries) {
      final isLegacyStudyLog = entry.isStudySession ||
          entry.title.startsWith('Study Log:') ||
          entry.id.startsWith('daily_study_');
      if (!isLegacyStudyLog) continue;
      final dayKey = DateFormat('yyyy-MM-dd').format(entry.timestamp);
      byDay.putIfAbsent(dayKey, () => []).add(entry);
    }

    int mergedDays = 0;
    final idsToDelete = <String>[];
    final writes = <({String dailyId, StudyJournalEntry merged})>[];

    for (final group in byDay.entries) {
      final dayEntries = group.value
        ..sort((a, b) => a.timestamp.compareTo(b.timestamp));
      final dailyId = 'daily_study_${group.key}';

      // Skip days that already have only a single consolidated daily_study_ doc
      if (dayEntries.length == 1 && dayEntries.first.id == dailyId) {
        continue;
      }

      StudyJournalEntry? acc;
      // If an existing daily_study_ doc already exists, seed with any user-written
      // sections from it, otherwise build from scratch across all legacy docs.
      final existingDaily =
          dayEntries.where((e) => e.id == dailyId).firstOrNull;
      final legacyDocs = dayEntries.where((e) => e.id != dailyId).toList();

      if (existingDaily != null) {
        acc = existingDaily;
      }

      for (final leg in legacyDocs) {
        final courseName = leg.title.startsWith('Study Log:')
            ? leg.title.replaceFirst('Study Log:', '').trim()
            : (leg.subjectOrCourseId.isNotEmpty
                ? leg.subjectOrCourseId
                : 'Study Session');
        acc = mergeSessionIntoDailyEntry(
          existing: acc,
          sessionTime: leg.timestamp,
          subjectOrCourse: courseName,
          subjectOrCourseId: leg.subjectOrCourseId,
          durationMinutes: leg.durationMinutes,
          topicsCovered: leg.topicsCovered ?? '',
          reflections: leg.reflections,
          mode: leg.mode,
        );
        idsToDelete.add(leg.id);
      }

      if (acc != null) {
        writes.add((dailyId: dailyId, merged: acc));
        mergedDays++;
      }
    }

    if (writes.isEmpty && idsToDelete.isEmpty) {
      return (mergedDays: 0, deletedDocs: 0);
    }

    // Commit writes and deletes in chunks of <= 400 ops
    const chunkSize = 400;
    final ops = <void Function(WriteBatch)>[];
    for (final w in writes) {
      ops.add((b) {
        b.set(
          _userJournalRef(uid).doc(w.dailyId),
          w.merged.toMap(),
          SetOptions(merge: true),
        );
        b.set(
          _firestore.collection('users').doc(uid).collection('notes').doc(w.dailyId),
          {
            'id': w.dailyId,
            'title': w.merged.title,
            'content': w.merged.content,
            'createdAt': Timestamp.fromDate(w.merged.timestamp),
            'updatedAt': Timestamp.fromDate(w.merged.timestamp),
            'isPinned': false,
            'tags': {
              'Study Session',
              if (w.merged.mode == 'university') 'University' else 'Admission',
              ...w.merged.tags,
            }.toList(),
            'type': 'study_session',
            'durationMinutes': w.merged.durationMinutes,
            'subjectOrCourseId': w.merged.subjectOrCourseId,
          },
          SetOptions(merge: true),
        );
      });
    }
    for (final oldId in idsToDelete) {
      ops.add((b) {
        b.delete(_userJournalRef(uid).doc(oldId));
        b.delete(_firestore.collection('users').doc(uid).collection('notes').doc(oldId));
      });
    }

    for (int i = 0; i < ops.length; i += chunkSize ~/ 2) {
      final end = (i + chunkSize ~/ 2 < ops.length) ? i + chunkSize ~/ 2 : ops.length;
      final batch = _firestore.batch();
      for (final op in ops.sublist(i, end)) {
        op(batch);
      }
      await batch.commit();
    }

    return (mergedDays: mergedDays, deletedDocs: idsToDelete.length);
  }

  /// Real-time stream of journal entries from `users/{uid}/journal`
  Stream<List<StudyJournalEntry>> getJournalStream(String uid) {
    if (uid.isEmpty) return Stream.value([]);
    return _userJournalRef(uid)
        .orderBy('timestamp', descending: true)
        .snapshots()
        .map((snap) => snap.docs
            .map((doc) => StudyJournalEntry.fromMap(doc.data(), doc.id))
            .toList());
  }

  /// Delete a journal entry from both `journal` and `notes`
  Future<void> deleteJournalEntry(String uid, String entryId) async {
    if (uid.isEmpty || entryId.isEmpty) return;
    try {
      await _userJournalRef(uid).doc(entryId).delete();
      await _firestore
          .collection('users')
          .doc(uid)
          .collection('notes')
          .doc(entryId)
          .delete();
    } catch (e) {
      debugPrint('Error deleting journal entry: $e');
    }
  }
}
