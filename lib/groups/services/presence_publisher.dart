import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import '../config/groups_remote_config.dart';
import '../models/study_group_models.dart';
import '../repositories/groups_repository.dart';
import '../utils/study_clock.dart';

/// Publishes timer presence transitions (`start`, `stop`, `subject`, `>2m pause`,
/// `35m exp extend`) to Study Groups without per-second writes.
class PresencePublisher {
  PresencePublisher._();
  static final PresencePublisher instance = PresencePublisher._();

  final GroupsRepository _repo = GroupsRepository();
  Timer? _debounceTimer;
  Timer? _longPauseTimer;
  String? _lastStartSessionId;
  PersonalStatsSummary? _cachedSummary;

  FirebaseFirestore? get _db {
    if (Firebase.apps.isEmpty) return null;
    return FirebaseFirestore.instance;
  }

  void _scheduleDebounced(VoidCallback action) {
    _debounceTimer?.cancel();
    _debounceTimer = Timer(
      Duration(seconds: GroupsRemoteConfig.instance.debounceSeconds),
      action,
    );
  }

  /// Computes `exp` timestamp for a focus session.
  DateTime computeExp({required int targetSeconds, required bool isStopwatch}) {
    final now = DateTime.now().toUtc();
    if (isStopwatch) {
      return now.add(Duration(hours: GroupsRemoteConfig.instance.stopwatchExpHours));
    }
    final cappedTarget = targetSeconds.clamp(60, 3 * 3600);
    return now.add(Duration(seconds: cappedTarget + 15 * 60)); // planned + 15m grace
  }

  /// Publishes START presence (idempotent per [sessionId]).
  Future<void> publishStart({
    required String uid,
    required String displayName,
    required String sessionId,
    required List<String> broadcastGroupIds,
    required String subjectLabel,
    required int targetSeconds,
    required bool isStopwatch,
  }) async {
    cancelPendingPause();
    if (!GroupsRemoteConfig.instance.groupsEnabled ||
        GroupsRemoteConfig.instance.isCircuitBreakerTripped ||
        uid.isEmpty ||
        broadcastGroupIds.isEmpty) {
      return;
    }
    if (_lastStartSessionId == sessionId) return;
    _lastStartSessionId = sessionId;

    final db = _db;
    if (db == null) return;

    final summary = _cachedSummary ?? await _repo.getPersonalStatsSummary(uid);
    _cachedSummary = summary;

    final now = DateTime.now();
    final dk = StudyClock.dayKey(now);
    final wk = StudyClock.weekKey(now);
    final mk = StudyClock.monthKey(now);
    final exp = computeExp(targetSeconds: targetSeconds, isStopwatch: isStopwatch);
    final safeName = displayName.trim().isEmpty ? 'Student' : displayName.trim();
    final safeSub = subjectLabel.trim().length > 40
        ? subjectLabel.trim().substring(0, 40)
        : subjectLabel.trim();

    for (final gid in broadcastGroupIds.take(GroupsRemoteConfig.instance.maxActiveBroadcastGroups)) {
      try {
        await db.collection('groups').doc(gid).collection('live').doc('state').update({
          uid: {
            'n': safeName.length > 40 ? safeName.substring(0, 40) : safeName,
            'presence': {
              'run': true,
              'sub': safeSub,
              'sa': FieldValue.serverTimestamp(),
              'exp': Timestamp.fromDate(exp),
            },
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
          },
        });
        GroupsRemoteConfig.instance.recordWrite('presence_start', 1);
      } catch (e) {
        debugPrint('[PRESENCE] start publish error for $gid: $e');
        if (e is FirebaseException && e.code == 'resource-exhausted') {
          GroupsRemoteConfig.instance.tripCircuitBreaker();
          break;
        }
      }
    }
  }

  /// Publishes STOP: clears presence AND updates totals/streak in ONE write per group,
  /// and saves `users/{uid}/stats/summary` as the personal source of truth.
  Future<void> publishStop({
    required String uid,
    required String displayName,
    required List<String> broadcastGroupIds,
    required int rawSessionSeconds,
  }) async {
    _debounceTimer?.cancel();
    _lastStartSessionId = null;

    if (uid.isEmpty || rawSessionSeconds < 60) return;

    final now = DateTime.now();
    final prev = _cachedSummary ?? await _repo.getPersonalStatsSummary(uid);
    final update = StudyClock.computeStopUpdate(
      now: now,
      rawSessionSeconds: rawSessionSeconds,
      prevDaySeconds: prev.d,
      prevDayKey: prev.dk,
      prevWeekSeconds: prev.w,
      prevWeekKey: prev.wk,
      prevMonthSeconds: prev.m,
      prevMonthKey: prev.mk,
      prevStreak: prev.s,
      prevStreakDayKey: prev.ls,
      minStreakSeconds: GroupsRemoteConfig.instance.minStreakMinutes * 60,
    );

    final nextSummary = PersonalStatsSummary(
      d: update.daySeconds,
      dk: update.dayKey,
      w: update.weekSeconds,
      wk: update.weekKey,
      m: update.monthSeconds,
      mk: update.monthKey,
      s: update.streak,
      ls: update.lastStreakDayKey,
    );
    _cachedSummary = nextSummary;
    await _repo.savePersonalStatsSummary(uid, nextSummary);

    if (!GroupsRemoteConfig.instance.groupsEnabled ||
        GroupsRemoteConfig.instance.isCircuitBreakerTripped ||
        broadcastGroupIds.isEmpty) {
      return;
    }

    final db = _db;
    if (db == null) return;
    final safeName = displayName.trim().isEmpty ? 'Student' : displayName.trim();

    for (final gid in broadcastGroupIds.take(GroupsRemoteConfig.instance.maxActiveBroadcastGroups)) {
      try {
        await db.collection('groups').doc(gid).collection('live').doc('state').update({
          uid: {
            'n': safeName.length > 40 ? safeName.substring(0, 40) : safeName,
            'presence': {'run': false, 'sub': '', 'sa': null, 'exp': null},
            'totals': {
              'd': nextSummary.d,
              'dk': nextSummary.dk,
              'w': nextSummary.w,
              'wk': nextSummary.wk,
              'm': nextSummary.m,
              'mk': nextSummary.mk,
            },
            'streak': {'s': nextSummary.s, 'ls': nextSummary.ls},
            'lu': FieldValue.serverTimestamp(),
          },
        });
        GroupsRemoteConfig.instance.recordWrite('presence_stop', 1);
      } catch (e) {
        debugPrint('[PRESENCE] stop publish error for $gid: $e');
        if (e is FirebaseException && e.code == 'resource-exhausted') {
          GroupsRemoteConfig.instance.tripCircuitBreaker();
          break;
        }
      }
    }
  }

  /// Debounced subject change update (3-5s debounce).
  void publishSubjectChange({
    required String uid,
    required List<String> broadcastGroupIds,
    required String subjectLabel,
  }) {
    if (!GroupsRemoteConfig.instance.groupsEnabled ||
        GroupsRemoteConfig.instance.isCircuitBreakerTripped ||
        uid.isEmpty ||
        broadcastGroupIds.isEmpty) {
      return;
    }
    _scheduleDebounced(() async {
      final db = _db;
      if (db == null) return;
      final safeSub = subjectLabel.trim().length > 40
          ? subjectLabel.trim().substring(0, 40)
          : subjectLabel.trim();
      for (final gid in broadcastGroupIds.take(GroupsRemoteConfig.instance.maxActiveBroadcastGroups)) {
        try {
          await db.collection('groups').doc(gid).collection('live').doc('state').update({
            '$uid.presence.sub': safeSub,
            '$uid.lu': FieldValue.serverTimestamp(),
          });
          GroupsRemoteConfig.instance.recordWrite('presence_subject', 1);
        } catch (e) {
          debugPrint('[PRESENCE] subject update error for $gid: $e');
        }
      }
    });
  }

  /// Extends `exp` every ~35 min while foregrounded so active sessions don't ghost-expire.
  Future<void> extendExpIfRunning({
    required String uid,
    required List<String> broadcastGroupIds,
  }) async {
    if (!GroupsRemoteConfig.instance.groupsEnabled ||
        GroupsRemoteConfig.instance.isCircuitBreakerTripped ||
        uid.isEmpty ||
        broadcastGroupIds.isEmpty) {
      return;
    }
    final db = _db;
    if (db == null) return;
    final nextExp = DateTime.now()
        .toUtc()
        .add(Duration(hours: GroupsRemoteConfig.instance.stopwatchExpHours));
    for (final gid in broadcastGroupIds.take(GroupsRemoteConfig.instance.maxActiveBroadcastGroups)) {
      try {
        await db.collection('groups').doc(gid).collection('live').doc('state').update({
          '$uid.presence.exp': Timestamp.fromDate(nextExp),
          '$uid.lu': FieldValue.serverTimestamp(),
        });
        GroupsRemoteConfig.instance.recordWrite('presence_extend', 1);
      } catch (e) {
        debugPrint('[PRESENCE] exp extend error for $gid: $e');
      }
    }
  }

  /// Publishes a pause (`run: false`) ONLY if the pause lasts longer than [delay] (~2 min).
  void schedulePauseIfLong({
    required String uid,
    required List<String> broadcastGroupIds,
    Duration delay = const Duration(minutes: 2),
  }) {
    _longPauseTimer?.cancel();
    if (!GroupsRemoteConfig.instance.groupsEnabled ||
        GroupsRemoteConfig.instance.isCircuitBreakerTripped ||
        uid.isEmpty ||
        broadcastGroupIds.isEmpty) {
      return;
    }
    _longPauseTimer = Timer(delay, () async {
      final db = _db;
      if (db == null) return;
      for (final gid in broadcastGroupIds.take(GroupsRemoteConfig.instance.maxActiveBroadcastGroups)) {
        try {
          await db.collection('groups').doc(gid).collection('live').doc('state').update({
            '$uid.presence.run': false,
            '$uid.lu': FieldValue.serverTimestamp(),
          });
          GroupsRemoteConfig.instance.recordWrite('presence_pause', 1);
        } catch (e) {
          debugPrint('[PRESENCE] pause publish error for $gid: $e');
        }
      }
    });
  }

  void cancelPendingPause() {
    _longPauseTimer?.cancel();
    _longPauseTimer = null;
  }

  /// Computes default credited minutes when resuming after a long background gap.
  static int computeAwayGapDefaultMinutes({
    required Duration gap,
    int capMinutes = 240,
  }) {
    final mins = gap.inMinutes;
    if (mins <= 0) return 0;
    return mins.clamp(0, capMinutes);
  }
}
