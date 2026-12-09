import 'dart:async';
import 'dart:io' show Platform;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import '../groups/config/groups_remote_config.dart';
import '../groups/services/presence_publisher.dart';
import '../models/session_metadata.dart';
import '../services/auth_service.dart';
import '../services/notification_service.dart';
import '../services/timer_service.dart';
import '../utils/client_identity.dart';
import 'timer_subjects_provider.dart';

export '../models/session_metadata.dart';
export '../services/timer_service.dart';

/// Explicit Timer States for the Finite State Machine (FSM)
enum FocusTimerMode {
  idle,
  focusRunning,
  focusPaused,
  overtimeRunning,   // Active when countdown reaches 00:00:00 and keeps counting UP
  sessionCompleted,  // Journal modal is active
  breakRunning,      // Active rest clock
  breakPaused,
}

enum TimerMode {
  focus,
  breakTime,
  extraTime,
}

enum TimerType {
  target, // Countdown from target duration
  stopwatch, // Open-ended count-up starting from 00:00:00
}

enum TimerStatus {
  initial,
  running,
  paused,
}

class TimerState {
  final TimerMode mode;
  final TimerStatus status;
  final FocusTimerMode focusMode;
  final TimerType timerType;
  final int baseElapsedSeconds;
  final DateTime? startedAt;
  final int targetSeconds;
  final int baseOvertimeSeconds;
  final int breakDurationSeconds;
  final int baseBreakElapsedSeconds;
  final int extraElapsedSeconds;
  final String selectedSubject;
  final String? selectedCourseId;
  final String? selectedTopicId;
  final String? activeSessionId;
  final int baseSubjectElapsedSeconds;
  final SessionMetadata? sessionMetadata;
  final DateTime? lastTickTime;
  final int cycleIndex;

  const TimerState({
    required this.mode,
    required this.status,
    this.focusMode = FocusTimerMode.idle,
    this.timerType = TimerType.target,
    int elapsedSeconds = 0,
    int? baseElapsedSeconds,
    this.startedAt,
    required this.targetSeconds,
    int overtimeSeconds = 0,
    int? baseOvertimeSeconds,
    this.breakDurationSeconds = 300,
    int breakElapsedSeconds = 0,
    int? baseBreakElapsedSeconds,
    this.extraElapsedSeconds = 0,
    this.selectedSubject = 'General Study',
    this.selectedCourseId,
    this.selectedTopicId,
    this.activeSessionId,
    int currentSubjectElapsedSeconds = 0,
    int? baseSubjectElapsedSeconds,
    this.sessionMetadata,
    this.lastTickTime,
    this.cycleIndex = 0,
  })  : baseElapsedSeconds = baseElapsedSeconds ?? elapsedSeconds,
        baseOvertimeSeconds = baseOvertimeSeconds ?? overtimeSeconds,
        baseBreakElapsedSeconds = baseBreakElapsedSeconds ?? breakElapsedSeconds,
        baseSubjectElapsedSeconds = baseSubjectElapsedSeconds ?? currentSubjectElapsedSeconds;

  /// Running wall-clock delta since current uninterrupted run started (UTC-safe)
  int get runningDelta {
    if (status != TimerStatus.running || startedAt == null) return 0;
    final delta = DateTime.now().toUtc().difference(startedAt!.toUtc()).inSeconds;
    return delta > 0 ? delta : 0;
  }

  /// Authoritative single-source-of-truth wall-clock elapsed focus calculation
  int get currentElapsedSeconds {
    if (status != TimerStatus.running || startedAt == null) {
      return baseElapsedSeconds;
    }
    return baseElapsedSeconds + runningDelta;
  }

  /// Elapsed focus seconds for the current session (capped at targetSeconds during target countdown)
  int get elapsedSeconds {
    if (timerType == TimerType.target && currentElapsedSeconds >= targetSeconds) {
      return targetSeconds;
    }
    return currentElapsedSeconds;
  }

  /// Overtime seconds counting UP beyond target focus duration
  int get overtimeSeconds {
    if (timerType == TimerType.target && currentElapsedSeconds > targetSeconds) {
      return currentElapsedSeconds - targetSeconds;
    }
    return baseOvertimeSeconds;
  }

  /// Elapsed break seconds (capped at breakDurationSeconds)
  int get breakElapsedSeconds {
    if (status != TimerStatus.running || startedAt == null) {
      return baseBreakElapsedSeconds.clamp(0, breakDurationSeconds);
    }
    return (baseBreakElapsedSeconds + runningDelta).clamp(0, breakDurationSeconds);
  }

  /// Elapsed seconds dedicated to the currently selected subject
  int get currentSubjectElapsedSeconds {
    if (status != TimerStatus.running || startedAt == null) {
      return baseSubjectElapsedSeconds;
    }
    return baseSubjectElapsedSeconds + runningDelta;
  }

  /// Total logged focus seconds across target and overtime (or elapsed for stopwatch)
  int get totalLoggedSeconds {
    if (timerType == TimerType.target) {
      if (focusMode == FocusTimerMode.overtimeRunning || overtimeSeconds > 0) {
        return targetSeconds + overtimeSeconds;
      }
      return elapsedSeconds;
    }
    return currentElapsedSeconds;
  }

  /// Calculates earned break time: 5:1 focus ratio using canonical calculateBreakMinutes
  int get earnedBreakMinutes => calculateBreakMinutes(totalLoggedSeconds);
  int get earnedBreakSeconds => (totalLoggedSeconds / 5).floor().clamp(60, 7200);

  /// Formatted string for earned break duration (e.g., "5m 00s")
  String get formattedEarnedBreak {
    final mins = earnedBreakSeconds ~/ 60;
    final secs = earnedBreakSeconds % 60;
    return '${mins}m ${secs.toString().padLeft(2, '0')}s';
  }

  /// Helper boolean getters
  bool get isOvertime =>
      focusMode == FocusTimerMode.overtimeRunning ||
      overtimeSeconds > 0 ||
      (timerType == TimerType.target && currentElapsedSeconds > targetSeconds);
  bool get isBreak =>
      mode == TimerMode.breakTime ||
      focusMode == FocusTimerMode.breakRunning ||
      focusMode == FocusTimerMode.breakPaused;
  bool get isBreakRunning => focusMode == FocusTimerMode.breakRunning;
  bool get isBreakPaused => focusMode == FocusTimerMode.breakPaused;
  int get targetMinutes => (targetSeconds / 60).round();

  /// Formats time:
  /// 1. Overtime: +MM:SS or +H:MM:SS
  /// 2. Break Mode: MM:SS countdown of break time remaining (e.g., 05:00 -> 00:00)
  /// 3. Extra Time Mode: +MM:SS or +H:MM:SS
  /// 4. Stopwatch Mode: HH:MM:SS or MM:SS (open-ended study count-up)
  /// 5. Target Mode: MM:SS or HH:MM:SS strictly counting DOWN the target focus time.
  String get formattedTime {
    if (isBreak) {
      final remainingBreak = (breakDurationSeconds - breakElapsedSeconds).clamp(0, breakDurationSeconds);
      final minutes = (remainingBreak ~/ 60).toString().padLeft(2, '0');
      final seconds = (remainingBreak % 60).toString().padLeft(2, '0');
      return '$minutes:$seconds';
    }

    if (focusMode == FocusTimerMode.overtimeRunning ||
        overtimeSeconds > 0 ||
        (mode == TimerMode.extraTime && overtimeSeconds > 0)) {
      final displaySecs = overtimeSeconds;
      final hours = displaySecs ~/ 3600;
      final minutes = ((displaySecs % 3600) ~/ 60).toString().padLeft(2, '0');
      final seconds = (displaySecs % 60).toString().padLeft(2, '0');
      final baseTime = hours > 0 ? '$hours:$minutes:$seconds' : '$minutes:$seconds';
      return '+$baseTime';
    }

    if (mode == TimerMode.extraTime) {
      final displaySecs = extraElapsedSeconds;
      final hours = displaySecs ~/ 3600;
      final minutes = ((displaySecs % 3600) ~/ 60).toString().padLeft(2, '0');
      final seconds = (displaySecs % 60).toString().padLeft(2, '0');
      final baseTime = hours > 0 ? '$hours:$minutes:$seconds' : '$minutes:$seconds';
      return '+$baseTime';
    }

    if (timerType == TimerType.stopwatch) {
      final displaySecs = elapsedSeconds;
      final hours = (displaySecs ~/ 3600).toString().padLeft(2, '0');
      final minutes = ((displaySecs % 3600) ~/ 60).toString().padLeft(2, '0');
      final seconds = (displaySecs % 60).toString().padLeft(2, '0');
      return '$hours:$minutes:$seconds';
    }

    // Target Countdown Mode
    final remainingSecs = (targetSeconds - elapsedSeconds).clamp(0, targetSeconds);
    final hours = remainingSecs ~/ 3600;
    final minutes = ((remainingSecs % 3600) ~/ 60).toString().padLeft(2, '0');
    final seconds = (remainingSecs % 60).toString().padLeft(2, '0');
    return hours > 0 ? '$hours:$minutes:$seconds' : '$minutes:$seconds';
  }

  /// Progress ratio from 0.0 to 1.0
  double get progressRatio {
    if (isBreak) {
      if (breakDurationSeconds <= 0) return 0.0;
      return (breakElapsedSeconds / breakDurationSeconds).clamp(0.0, 1.0);
    }
    if (focusMode == FocusTimerMode.overtimeRunning || isOvertime) {
      return 1.0;
    }
    if (mode == TimerMode.extraTime) return 1.0;
    if (timerType == TimerType.stopwatch) {
      if (status == TimerStatus.initial) return 0.0;
      return ((elapsedSeconds % 1800) / 1800.0);
    }
    if (targetSeconds <= 0) return 0.0;
    return (elapsedSeconds / targetSeconds).clamp(0.0, 1.0);
  }

  TimerState copyWith({
    TimerMode? mode,
    TimerStatus? status,
    FocusTimerMode? focusMode,
    TimerType? timerType,
    int? elapsedSeconds,
    int? baseElapsedSeconds,
    DateTime? startedAt,
    bool clearStartedAt = false,
    int? targetSeconds,
    int? overtimeSeconds,
    int? baseOvertimeSeconds,
    int? breakDurationSeconds,
    int? breakElapsedSeconds,
    int? baseBreakElapsedSeconds,
    int? extraElapsedSeconds,
    String? selectedSubject,
    String? selectedCourseId,
    String? selectedTopicId,
    bool clearSelectedTopic = false,
    String? activeSessionId,
    bool clearActiveSessionId = false,
    int? currentSubjectElapsedSeconds,
    int? baseSubjectElapsedSeconds,
    SessionMetadata? sessionMetadata,
    DateTime? lastTickTime,
    int? cycleIndex,
  }) {
    return TimerState(
      mode: mode ?? this.mode,
      status: status ?? this.status,
      focusMode: focusMode ?? this.focusMode,
      timerType: timerType ?? this.timerType,
      baseElapsedSeconds: baseElapsedSeconds ?? elapsedSeconds ?? this.baseElapsedSeconds,
      startedAt: clearStartedAt ? null : (startedAt ?? this.startedAt),
      targetSeconds: targetSeconds ?? this.targetSeconds,
      baseOvertimeSeconds: baseOvertimeSeconds ?? overtimeSeconds ?? this.baseOvertimeSeconds,
      breakDurationSeconds: breakDurationSeconds ?? this.breakDurationSeconds,
      baseBreakElapsedSeconds: baseBreakElapsedSeconds ?? breakElapsedSeconds ?? this.baseBreakElapsedSeconds,
      extraElapsedSeconds: extraElapsedSeconds ?? this.extraElapsedSeconds,
      selectedSubject: selectedSubject ?? this.selectedSubject,
      selectedCourseId: selectedCourseId ?? this.selectedCourseId,
      selectedTopicId: clearSelectedTopic ? null : (selectedTopicId ?? this.selectedTopicId),
      activeSessionId: clearActiveSessionId ? null : (activeSessionId ?? this.activeSessionId),
      baseSubjectElapsedSeconds: baseSubjectElapsedSeconds ?? currentSubjectElapsedSeconds ?? this.baseSubjectElapsedSeconds,
      sessionMetadata: sessionMetadata ?? this.sessionMetadata,
      lastTickTime: lastTickTime ?? this.lastTickTime,
      cycleIndex: cycleIndex ?? this.cycleIndex,
    );
  }
}

final timerProvider = StateNotifierProvider<TimerNotifier, TimerState>((ref) {
  final subjects = ref.watch(timerSubjectsProvider);
  final initialSubj = subjects.isNotEmpty ? subjects.first : 'General Study';
  final notifier = TimerNotifier(initialSubject: initialSubj);

  ref.listen<List<String>>(timerSubjectsProvider, (_, next) {
    notifier.syncSubject(next);
  });

  ref.listen<AsyncValue<User?>>(authStateChangesProvider, (_, next) {
    final user = next.asData?.value;
    notifier.onAuthStateChanged(user);
  });

  return notifier;
});

class TimerNotifier extends StateNotifier<TimerState> with WidgetsBindingObserver {
  final FirebaseFirestore? _customFirestore;
  final FirebaseAuth? _customAuth;
  final NotificationService? _customNotificationService;
  final TimerService _timerService;
  StreamSubscription<ActiveSessionState>? _activeSessionSub;
  StreamSubscription<User?>? _authSub;
  bool _isCompletingSession = false;

  Timer? _overtimeTimer;
  Timer? _abandonedPauseTimer;
  Timer? _expExtensionTimer;
  String? _lastBurnoutAlertDate;
  String _broadcastDisplayName = 'Student';
  List<String> _broadcastGroupIds = const [];

  void setGroupBroadcastContext({
    required String displayName,
    required List<String> groupIds,
  }) {
    _broadcastDisplayName = displayName.trim().isEmpty ? 'Student' : displayName.trim();
    _broadcastGroupIds = groupIds;
  }

  String? _lastRemoteStatus;
  String? _lastRemoteMode;
  DateTime? _lastRemoteStartedAt;
  int? _lastRemoteAccumulated;
  int? _lastRemoteTarget;
  String? _lastRemoteCourseId;
  String? _lastRemoteTopicId;
  bool? _lastRemoteIsFinalized;

  FirebaseFirestore? get _firestore {
    if (_customFirestore != null) return _customFirestore;
    try {
      return FirebaseFirestore.instance;
    } catch (_) {
      return null;
    }
  }

  FirebaseAuth? get _auth {
    if (_customAuth != null) return _customAuth;
    try {
      return FirebaseAuth.instance;
    } catch (_) {
      return null;
    }
  }

  NotificationService get _notificationService =>
      _customNotificationService ?? NotificationService();

  TimerNotifier({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
    NotificationService? notificationService,
    TimerService? timerService,
    String? initialSubject,
    String? initialCourseId,
    String? initialTopicId,
  })  : _customFirestore = firestore,
        _customAuth = auth,
        _customNotificationService = notificationService,
        _timerService = timerService ?? TimerService(firestore: firestore, auth: auth),
        super(TimerState(
          mode: TimerMode.focus,
          status: TimerStatus.initial,
          baseElapsedSeconds: 0,
          targetSeconds: 1500, // Default 25 minutes
          breakDurationSeconds: 300,
          baseBreakElapsedSeconds: 0,
          selectedSubject: initialSubject ?? 'General Study',
          selectedCourseId: initialCourseId,
          selectedTopicId: initialTopicId,
          baseSubjectElapsedSeconds: 0,
        )) {
    try {
      WidgetsBinding.instance.addObserver(this);
    } catch (_) {}
    _initActiveSessionSync();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      syncUi();
    }
  }

  /// Web Browser Tab Backgrounding (Page Visibility API) & Lifecycle Resumed:
  /// Cancels zombie tickers, ensures clean ticker instance, and forces authoritative wall-clock sync.
  void syncUi() {
    if (state.status == TimerStatus.running) {
      _startLocalTicker();
      _onTick();
    }
  }

  void _initActiveSessionSync() {
    final auth = _auth;
    if (auth == null) return;
    try {
      _authSub?.cancel();
      _authSub = auth.authStateChanges().listen((user) {
        _activeSessionSub?.cancel();
        if (user != null && user.uid.isNotEmpty) {
          debugPrint('[TIMER_SYNC] authStateChanges emitted uid=${user.uid}');
          _activeSessionSub = _timerService.watchActiveTimer(user.uid).listen(
            _onRemoteActiveSessionUpdate,
            onError: (err) => debugPrint('[TIMER_SYNC_ERROR] Error in active_timer sync: $err'),
          );
        }
      });
      final currentUid = auth.currentUser?.uid;
      if (currentUid != null && currentUid.isNotEmpty) {
        debugPrint('[TIMER_SYNC] Initializing active timer sync for currentUser uid=$currentUid');
        _activeSessionSub?.cancel();
        _activeSessionSub = _timerService.watchActiveTimer(currentUid).listen(
          _onRemoteActiveSessionUpdate,
          onError: (err) => debugPrint('[TIMER_SYNC_ERROR] Error in active_timer sync: $err'),
        );
      }
    } catch (e) {
      debugPrint('[TIMER_SYNC_ERROR] Error initializing active timer sync: $e');
    }
  }

  void onAuthStateChanged(User? user) {
    if (user != null && user.uid.isNotEmpty) {
      debugPrint('[TIMER_SYNC] onAuthStateChanged attached listener for uid=${user.uid}');
      _activeSessionSub?.cancel();
      _activeSessionSub = _timerService.watchActiveTimer(user.uid).listen(
        _onRemoteActiveSessionUpdate,
        onError: (err) => debugPrint('[TIMER_SYNC_ERROR] Error in active_timer sync: $err'),
      );
    } else {
      debugPrint('[TIMER_SYNC] onAuthStateChanged user signed out or null');
      _activeSessionSub?.cancel();
      _activeSessionSub = null;
    }
  }

  void setSelectedCourseAndTopic({String? courseId, String? courseCode, String? topicId, bool clearTopic = false}) {
    state = state.copyWith(
      selectedCourseId: courseId ?? state.selectedCourseId,
      selectedSubject: courseCode ?? state.selectedSubject,
      selectedTopicId: topicId,
      clearSelectedTopic: clearTopic || topicId == null,
    );
  }

  void clearSelectedTopic() {
    state = state.copyWith(clearSelectedTopic: true);
  }

  void _onRemoteActiveSessionUpdate(ActiveTimerState remoteSession) {
    debugPrint('[TIMER_SYNC] _onRemoteActiveSessionUpdate: status=${remoteSession.status}, isRunning=${remoteSession.isRunning}, isPaused=${remoteSession.isPaused}, elapsed=${remoteSession.calculateElapsedSeconds()}');

    // Deduplication check: ignore duplicate identical remote snapshots
    if (_lastRemoteStatus == remoteSession.status &&
        _lastRemoteMode == remoteSession.mode &&
        _lastRemoteStartedAt == remoteSession.startedAt &&
        _lastRemoteAccumulated == remoteSession.accumulatedSeconds &&
        _lastRemoteTarget == remoteSession.targetDurationSeconds &&
        _lastRemoteCourseId == remoteSession.courseId &&
        _lastRemoteTopicId == remoteSession.topicId &&
        _lastRemoteIsFinalized == remoteSession.isFinalized) {
      return;
    }
    _lastRemoteStatus = remoteSession.status;
    _lastRemoteMode = remoteSession.mode;
    _lastRemoteStartedAt = remoteSession.startedAt;
    _lastRemoteAccumulated = remoteSession.accumulatedSeconds;
    _lastRemoteTarget = remoteSession.targetDurationSeconds;
    _lastRemoteCourseId = remoteSession.courseId;
    _lastRemoteTopicId = remoteSession.topicId;
    _lastRemoteIsFinalized = remoteSession.isFinalized;

    if (remoteSession.isRunning) {
      // Authoritative wall-clock UTC anchor & accumulated seconds
      final remoteStartedAt = remoteSession.startedAt ?? DateTime.now().toUtc();
      final remoteAccumulated = remoteSession.accumulatedSeconds;

      final isStopwatch = remoteSession.isStopwatch;
      final isBreak = remoteSession.isBreak;
      final target = remoteSession.targetDurationSeconds > 0
          ? remoteSession.targetDurationSeconds
          : state.targetSeconds;

      // Deterministic total elapsed calculation
      final totalElapsed = remoteSession.calculateElapsedSeconds();

      if (isBreak) {
        final breakDur = remoteSession.targetDurationSeconds > 0
            ? remoteSession.targetDurationSeconds
            : 300;
        state = state.copyWith(
          mode: TimerMode.breakTime,
          status: TimerStatus.running,
          focusMode: FocusTimerMode.breakRunning,
          breakDurationSeconds: breakDur,
          baseBreakElapsedSeconds: remoteAccumulated,
          startedAt: remoteStartedAt,
          activeSessionId: remoteSession.sessionId,
          selectedSubject: remoteSession.courseTitle ?? remoteSession.courseCode ?? state.selectedSubject,
          selectedCourseId: remoteSession.courseId ?? state.selectedCourseId,
          selectedTopicId: remoteSession.topicId ?? state.selectedTopicId,
          cycleIndex: remoteSession.cycleIndex,
        );
      } else if (isStopwatch) {
        state = state.copyWith(
          mode: TimerMode.focus,
          timerType: TimerType.stopwatch,
          status: TimerStatus.running,
          focusMode: FocusTimerMode.focusRunning,
          baseElapsedSeconds: remoteAccumulated,
          startedAt: remoteStartedAt,
          activeSessionId: remoteSession.sessionId,
          selectedSubject: remoteSession.courseTitle ?? remoteSession.courseCode ?? state.selectedSubject,
          selectedCourseId: remoteSession.courseId ?? state.selectedCourseId,
          selectedTopicId: remoteSession.topicId ?? state.selectedTopicId,
          cycleIndex: remoteSession.cycleIndex,
        );
      } else {
        state = state.copyWith(
          mode: TimerMode.focus,
          timerType: TimerType.target,
          status: TimerStatus.running,
          focusMode: (totalElapsed >= target)
              ? FocusTimerMode.overtimeRunning
              : FocusTimerMode.focusRunning,
          targetSeconds: target,
          baseElapsedSeconds: remoteAccumulated,
          startedAt: remoteStartedAt,
          activeSessionId: remoteSession.sessionId,
          selectedSubject: remoteSession.courseTitle ?? remoteSession.courseCode ?? state.selectedSubject,
          selectedCourseId: remoteSession.courseId ?? state.selectedCourseId,
          selectedTopicId: remoteSession.topicId ?? state.selectedTopicId,
          cycleIndex: remoteSession.cycleIndex,
        );
      }

      _enableWakelock();
      _startLocalTicker();
      _onTick();
    } else if (remoteSession.isPaused) {
      _stopLocalTicker();
      _disableWakelock();

      final remoteAccumulated = remoteSession.accumulatedSeconds;
      final isStopwatch = remoteSession.isStopwatch;
      final isBreak = remoteSession.isBreak;
      final target = remoteSession.targetDurationSeconds > 0
          ? remoteSession.targetDurationSeconds
          : state.targetSeconds;

      if (isBreak) {
        state = state.copyWith(
          mode: TimerMode.breakTime,
          status: TimerStatus.paused,
          focusMode: FocusTimerMode.breakPaused,
          baseBreakElapsedSeconds: remoteAccumulated,
          clearStartedAt: true,
          activeSessionId: remoteSession.sessionId,
          selectedSubject: remoteSession.courseTitle ?? remoteSession.courseCode ?? state.selectedSubject,
          selectedCourseId: remoteSession.courseId ?? state.selectedCourseId,
          selectedTopicId: remoteSession.topicId ?? state.selectedTopicId,
          cycleIndex: remoteSession.cycleIndex,
        );
      } else if (isStopwatch) {
        state = state.copyWith(
          mode: TimerMode.focus,
          timerType: TimerType.stopwatch,
          status: TimerStatus.paused,
          focusMode: FocusTimerMode.focusPaused,
          baseElapsedSeconds: remoteAccumulated,
          clearStartedAt: true,
          activeSessionId: remoteSession.sessionId,
          selectedSubject: remoteSession.courseTitle ?? remoteSession.courseCode ?? state.selectedSubject,
          selectedCourseId: remoteSession.courseId ?? state.selectedCourseId,
          selectedTopicId: remoteSession.topicId ?? state.selectedTopicId,
          cycleIndex: remoteSession.cycleIndex,
        );
      } else {
        state = state.copyWith(
          mode: TimerMode.focus,
          timerType: TimerType.target,
          status: TimerStatus.paused,
          focusMode: (remoteAccumulated >= target)
              ? FocusTimerMode.overtimeRunning
              : FocusTimerMode.focusPaused,
          targetSeconds: target,
          baseElapsedSeconds: remoteAccumulated,
          clearStartedAt: true,
          activeSessionId: remoteSession.sessionId,
          selectedSubject: remoteSession.courseTitle ?? remoteSession.courseCode ?? state.selectedSubject,
          selectedCourseId: remoteSession.courseId ?? state.selectedCourseId,
          selectedTopicId: remoteSession.topicId ?? state.selectedTopicId,
          cycleIndex: remoteSession.cycleIndex,
        );
      }
      _notificationService.showTimerNotification(
        timeRemaining: state.formattedTime,
        subject: state.isBreak
            ? 'Break Time ☕'
            : (state.isOvertime ? '${state.selectedSubject} (Overtime)' : state.selectedSubject),
        isRunning: false,
        isBreakMode: state.isBreak,
      );
    } else if (remoteSession.isIdle) {
      if (state.status != TimerStatus.initial) {
        _stopLocalTicker();
        _disableWakelock();
        _notificationService.cancelTimerNotification();
        _notificationService.cancelAbandonedPauseNudge();
        state = TimerState(
          mode: TimerMode.focus,
          focusMode: FocusTimerMode.idle,
          status: TimerStatus.initial,
          timerType: state.timerType,
          elapsedSeconds: 0,
          targetSeconds: state.targetSeconds > 0 ? state.targetSeconds : 1500,
          breakDurationSeconds: calculateBreakMinutes(state.targetSeconds > 0 ? state.targetSeconds : 1500) * 60,
          breakElapsedSeconds: 0,
          overtimeSeconds: 0,
          extraElapsedSeconds: 0,
          selectedSubject: state.selectedSubject,
          selectedCourseId: state.selectedCourseId,
          selectedTopicId: state.selectedTopicId,
          currentSubjectElapsedSeconds: 0,
          cycleIndex: remoteSession.cycleIndex,
        );
      }
    }
  }

  void _scheduleOvertimeTransition() {
    _overtimeTimer?.cancel();
    _overtimeTimer = null;

    if (state.status != TimerStatus.running) return;
    if (state.isBreak || state.timerType != TimerType.target) return;

    final remaining = state.targetSeconds - state.currentElapsedSeconds;
    if (remaining <= 0) {
      if (state.focusMode != FocusTimerMode.overtimeRunning) {
        state = state.copyWith(focusMode: FocusTimerMode.overtimeRunning);
      }
      return;
    }

    _overtimeTimer = Timer(Duration(seconds: remaining), () {
      if (state.status == TimerStatus.running &&
          state.timerType == TimerType.target &&
          !state.isBreak) {
        state = state.copyWith(focusMode: FocusTimerMode.overtimeRunning);
        _notificationService.showTimerNotification(
          timeRemaining: state.formattedTime,
          subject: '${state.selectedSubject} (Overtime)',
          isRunning: true,
          isBreakMode: false,
        );
      }
    });
  }

  void _startLocalTicker() {
    _scheduleOvertimeTransition();
  }

  void _stopLocalTicker() {
    _overtimeTimer?.cancel();
    _overtimeTimer = null;
  }

  /// Sets target duration in minutes and resets timer state to focus countdown
  void setTargetMinutes(int minutes) {
    final seconds = (minutes * 60).clamp(60, 10800);
    final breakDuration = (seconds / 5).floor().clamp(60, 3600);
    state = state.copyWith(
      targetSeconds: seconds,
      breakDurationSeconds: breakDuration,
      mode: TimerMode.focus,
      focusMode: state.status == TimerStatus.initial ? FocusTimerMode.idle : state.focusMode,
      elapsedSeconds: state.status == TimerStatus.initial ? 0 : state.elapsedSeconds,
      overtimeSeconds: 0,
      breakElapsedSeconds: 0,
      extraElapsedSeconds: 0,
    );
  }

  /// Increments target time
  void incrementTargetMinutes([int stepMinutes = 5]) {
    final newTarget = (state.targetSeconds + (stepMinutes * 60)).clamp(300, 10800);
    final breakDuration = (newTarget / 5).floor().clamp(60, 3600);
    state = state.copyWith(
      targetSeconds: newTarget,
      breakDurationSeconds: breakDuration,
      mode: state.status == TimerStatus.initial ? TimerMode.focus : state.mode,
      focusMode: state.status == TimerStatus.initial ? FocusTimerMode.idle : state.focusMode,
      elapsedSeconds: state.status == TimerStatus.initial ? 0 : state.elapsedSeconds,
      overtimeSeconds: 0,
      breakElapsedSeconds: 0,
      extraElapsedSeconds: 0,
    );
  }

  /// Decrements target time
  void decrementTargetMinutes([int stepMinutes = 5]) {
    final newTarget = (state.targetSeconds - (stepMinutes * 60)).clamp(300, 10800);
    final breakDuration = (newTarget / 5).floor().clamp(60, 3600);
    state = state.copyWith(
      targetSeconds: newTarget,
      breakDurationSeconds: breakDuration,
      mode: state.status == TimerStatus.initial ? TimerMode.focus : state.mode,
      focusMode: state.status == TimerStatus.initial ? FocusTimerMode.idle : state.focusMode,
      elapsedSeconds: state.status == TimerStatus.initial ? 0 : state.elapsedSeconds,
      overtimeSeconds: 0,
      breakElapsedSeconds: 0,
      extraElapsedSeconds: 0,
    );
  }

  /// Real-time Subject Switching while timer is running or paused
  Future<void> changeSubject(String newSubject) async {
    if (newSubject == state.selectedSubject) return;

    final prevSubject = state.selectedSubject;
    final prevElapsed = state.currentSubjectElapsedSeconds;

    // Immediately write the elapsed time for the old subject to Firestore
    if (prevElapsed > 0 && state.mode != TimerMode.breakTime) {
      unawaited(_logFocusSegment(prevSubject, prevElapsed));
    }

    // Reset internal elapsed tracker for subject, keep overall clock running
    state = state.copyWith(
      selectedSubject: newSubject,
      currentSubjectElapsedSeconds: 0,
    );

    // Update persistent notification with new subject immediately
    if (state.status == TimerStatus.running || state.status == TimerStatus.paused) {
      _notificationService.showTimerNotification(
        timeRemaining: state.formattedTime,
        subject: state.mode == TimerMode.breakTime ? 'Break Time ☕' : newSubject,
        isRunning: state.status == TimerStatus.running,
        isBreakMode: state.mode == TimerMode.breakTime,
      );
      final uid = _auth?.currentUser?.uid ?? '';
      if (state.status == TimerStatus.running &&
          state.mode != TimerMode.breakTime &&
          uid.isNotEmpty &&
          _broadcastGroupIds.isNotEmpty) {
        PresencePublisher.instance.publishSubjectChange(
          uid: uid,
          broadcastGroupIds: _broadcastGroupIds,
          subjectLabel: newSubject,
        );
      }
    }
  }

  /// Synchronizes current subject with available subjects when timer is idle
  void syncSubject(List<String> availableSubjects) {
    if (state.status == TimerStatus.initial) {
      if (availableSubjects.isEmpty) {
        state = state.copyWith(selectedSubject: 'General Study');
      } else if (!availableSubjects.contains(state.selectedSubject)) {
        state = state.copyWith(selectedSubject: availableSubjects.first);
      }
    }
  }

  /// Task 3: Log focus segment to Firestore & Trigger Rolling Streak Protector
  Future<void> _logFocusSegment(String subject, int durationSeconds) async {
    final firestore = _firestore;
    final auth = _auth;
    if (firestore == null || auth == null) return;

    final uid = auth.currentUser?.uid;
    if (uid == null || durationSeconds <= 0) return;

    int mins = (durationSeconds / 60).round();
    if (mins == 0 && durationSeconds >= 15) mins = 1;

    final now = DateTime.now();
    final startTime = now.subtract(Duration(seconds: durationSeconds));
    final segmentId = 'segment_${now.millisecondsSinceEpoch}_$uid';

    try {
      await firestore
          .collection('users')
          .doc(uid)
          .collection('focus_sessions')
          .doc(segmentId)
          .set({
        'sessionId': segmentId,
        'subject': subject,
        'subjectName': subject,
        'durationSeconds': durationSeconds,
        'durationMinutes': mins,
        'startTime': Timestamp.fromDate(startTime),
        'endTime': Timestamp.fromDate(now),
        'timestamp': Timestamp.fromDate(now),
        'createdAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      debugPrint('Logged focus session ($mins mins, $durationSeconds s) for "$subject"');

      // Task 3: Schedule rolling streak protector for 9:00 PM tomorrow (dead-man's switch)
      unawaited(_notificationService.scheduleStreakProtectorReminder());

      // Task 1 & 2: Burnout Guard Daily Focus Hours Audit & Alert
      unawaited(_checkBurnoutThreshold(uid));
    } catch (e) {
      debugPrint('Error writing focus session to Firestore: $e');
    }
  }

  /// Task 1 & 2: Calculates total focus hours for current calendar day and triggers Burnout Guard alert if >= 12h (720m)
  Future<void> _checkBurnoutThreshold(String uid) async {
    final firestore = _firestore;
    if (firestore == null) return;

    final now = DateTime.now();
    final startOfToday = DateTime(now.year, now.month, now.day, 0, 0, 0);
    final endOfToday = DateTime(now.year, now.month, now.day, 23, 59, 59);

    try {
      final snapshot = await firestore
          .collection('users')
          .doc(uid)
          .collection('focus_sessions')
          .where('timestamp', isGreaterThanOrEqualTo: Timestamp.fromDate(startOfToday))
          .where('timestamp', isLessThanOrEqualTo: Timestamp.fromDate(endOfToday))
          .get();

      int totalMinutesToday = 0;
      for (final doc in snapshot.docs) {
        final data = doc.data();
        totalMinutesToday += (data['durationMinutes'] as num?)?.toInt() ?? 0;
      }

      if (totalMinutesToday >= 720) {
        final todayStr = '${now.year}-${now.month}-${now.day}';
        if (_lastBurnoutAlertDate != todayStr) {
          _lastBurnoutAlertDate = todayStr;
          await _notificationService.showBurnoutGuardNotification();
          debugPrint('Burnout Guard triggered: $totalMinutesToday mins focus today');
        }
      }
    } catch (e) {
      debugPrint('Error checking burnout threshold: $e');
    }
  }

  DateTime? _sessionStartTime;

  /// Toggle start/pause timer
  void toggleStartPause() {
    if (state.status == TimerStatus.running) {
      pauseTimer();
    } else {
      startTimer();
    }
  }

  bool get _canUseWakelock {
    if (kIsWeb) return false;
    try {
      if (Platform.environment.containsKey('FLUTTER_TEST')) return false;
    } catch (_) {
      return false;
    }
    return true;
  }

  void _enableWakelock() {
    if (!_canUseWakelock) return;
    try {
      WakelockPlus.enable().catchError((e) {
        // Silently ignore channel errors when platform channel is not attached
      });
    } catch (_) {}
  }

  void _disableWakelock() {
    if (!_canUseWakelock) return;
    try {
      WakelockPlus.disable().catchError((e) {
        // Silently ignore channel errors when platform channel is not attached
      });
    } catch (_) {}
  }

  /// Starts or resumes the timer with persistent low-priority notification
  void startTimer() {
    if (state.status == TimerStatus.running) return;

    // Cancel abandoned pause background timer and dismiss any pending nudge
    _abandonedPauseTimer?.cancel();
    _abandonedPauseTimer = null;
    _notificationService.cancelAbandonedPauseNudge();

    final isInitial = state.status == TimerStatus.initial;
    final uid = _auth?.currentUser?.uid ?? '';
    final currentSessionId = isInitial
        ? ClientIdentity.newSessionId()
        : (state.activeSessionId ?? ClientIdentity.newSessionId());

    final nowUtc = DateTime.now().toUtc();

    if (isInitial) {
      _sessionStartTime = nowUtc;
      final breakDur = calculateBreakMinutes(state.targetSeconds) * 60;
      state = state.copyWith(
        mode: TimerMode.focus,
        focusMode: FocusTimerMode.focusRunning,
        status: TimerStatus.running,
        baseElapsedSeconds: 0,
        baseBreakElapsedSeconds: 0,
        baseSubjectElapsedSeconds: 0,
        startedAt: nowUtc,
        overtimeSeconds: 0,
        breakDurationSeconds: breakDur,
        breakElapsedSeconds: 0,
        extraElapsedSeconds: 0,
        currentSubjectElapsedSeconds: 0,
        activeSessionId: currentSessionId,
      );
    } else {
      // RESUMING:
      // Crucial: Reset anchor point so past time is only in baseElapsedSeconds!
      _sessionStartTime ??= nowUtc.subtract(Duration(seconds: state.currentElapsedSeconds));
      final newFocusMode = state.isBreak
          ? FocusTimerMode.breakRunning
          : (state.overtimeSeconds > 0
              ? FocusTimerMode.overtimeRunning
              : FocusTimerMode.focusRunning);
      state = state.copyWith(
        status: TimerStatus.running,
        focusMode: newFocusMode,
        startedAt: nowUtc,
        activeSessionId: currentSessionId,
      );
    }

    _enableWakelock();

    // Show persistent notification
    _notificationService.showTimerNotification(
      timeRemaining: state.formattedTime,
      subject: state.isBreak
          ? 'Break Time ☕'
          : (state.isOvertime ? '${state.selectedSubject} (Overtime)' : state.selectedSubject),
      isRunning: true,
      isBreakMode: state.isBreak,
    );

    _startLocalTicker();

    // Cross-Device Sync State Transition to Firestore
    if (uid.isNotEmpty) {
      if (isInitial) {
        unawaited(_timerService.startActiveSession(
          uid: uid,
          sessionId: currentSessionId,
          leadClientId: ClientIdentity.instanceId,
          mode: state.isBreak ? 'break' : (state.timerType == TimerType.stopwatch ? 'stopwatch' : 'countdown'),
          courseId: state.selectedCourseId,
          courseCode: state.selectedSubject,
          courseTitle: state.selectedSubject,
          topicId: state.selectedTopicId,
          targetDurationSeconds: state.isBreak
              ? state.breakDurationSeconds
              : (state.timerType == TimerType.stopwatch ? 0 : state.targetSeconds),
          cycleIndex: state.cycleIndex,
        ));
      } else {
        unawaited(_timerService.resumeActiveSession(
          uid: uid,
          accumulatedSeconds: state.isBreak ? state.breakElapsedSeconds : state.currentElapsedSeconds,
          isBreak: state.isBreak,
        ));
      }

      if (!state.isBreak && _broadcastGroupIds.isNotEmpty) {
        unawaited(PresencePublisher.instance.publishStart(
          uid: uid,
          displayName: _broadcastDisplayName,
          sessionId: currentSessionId,
          broadcastGroupIds: _broadcastGroupIds,
          subjectLabel: state.selectedSubject,
          targetSeconds: state.targetSeconds,
          isStopwatch: state.timerType == TimerType.stopwatch,
        ));
        _expExtensionTimer?.cancel();
        _expExtensionTimer = Timer.periodic(
          Duration(minutes: GroupsRemoteConfig.instance.expExtensionMinutes),
          (_) {
            if (state.status == TimerStatus.running && !state.isBreak) {
              unawaited(PresencePublisher.instance.extendExpIfRunning(
                uid: uid,
                broadcastGroupIds: _broadcastGroupIds,
              ));
            }
          },
        );
      }
    }
  }

  /// Catches up missed time when returning from background or in unit test simulation
  void catchUp(int additionalSeconds) {
    if (state.status != TimerStatus.running || additionalSeconds <= 0) return;

    if (state.isBreak) {
      final curStarted = state.startedAt ?? DateTime.now().toUtc();
      state = state.copyWith(
        startedAt: curStarted.subtract(Duration(seconds: additionalSeconds)),
      );
      _onTick();
      return;
    }

    _sessionStartTime = _sessionStartTime?.subtract(Duration(seconds: additionalSeconds));
    final curStarted = state.startedAt ?? DateTime.now().toUtc();
    state = state.copyWith(
      startedAt: curStarted.subtract(Duration(seconds: additionalSeconds)),
    );

    _onTick();
    _scheduleOvertimeTransition();
  }

  /// Finite State Machine Tick execution:
  /// Uses pure wall-clock truth. Does NOT mutate state every second to prevent root rebuild loops.
  void _onTick() {
    if (state.status != TimerStatus.running) return;

    final currentElapsed = state.currentElapsedSeconds;
    FocusTimerMode currentFocusMode = state.focusMode;

    if (state.isBreak) {
      // Break mode running
    } else if (state.timerType == TimerType.target) {
      if (currentElapsed >= state.targetSeconds) {
        currentFocusMode = FocusTimerMode.overtimeRunning;
      }
    }

    if (currentFocusMode != state.focusMode) {
      state = state.copyWith(focusMode: currentFocusMode);
    }
  }

  /// Skip break and immediately transition to Extra Time countup or idle
  void skipBreak() {
    if (state.isBreak) {
      endBreak();
    }
  }

  /// Sets timer type: Target Mode (Countdown) vs Stopwatch Mode (Count-up)
  void setTimerType(TimerType type) {
    if (state.timerType == type) return;
    if (state.status == TimerStatus.running) return;

    state = state.copyWith(
      timerType: type,
      mode: TimerMode.focus,
      focusMode: FocusTimerMode.idle,
      baseElapsedSeconds: 0,
      clearStartedAt: true,
      overtimeSeconds: 0,
      baseBreakElapsedSeconds: 0,
      extraElapsedSeconds: 0,
      baseSubjectElapsedSeconds: 0,
    );
  }

  /// Pauses the running timer and starts a 15-minute background timer for the "Abandoned Pause" nudge
  void pauseTimer() {
    if (state.status == TimerStatus.running) {
      _stopLocalTicker();

      final currentElapsed = state.currentElapsedSeconds;
      final currentSubjElapsed = state.currentSubjectElapsedSeconds;
      final currentBreakElapsed = state.breakElapsedSeconds;

      final newFocusMode = state.isBreak
          ? FocusTimerMode.breakPaused
          : FocusTimerMode.focusPaused;

      state = state.copyWith(
        status: TimerStatus.paused,
        focusMode: newFocusMode,
        baseElapsedSeconds: currentElapsed,
        baseSubjectElapsedSeconds: currentSubjElapsed,
        baseBreakElapsedSeconds: currentBreakElapsed,
        clearStartedAt: true,
      );

      final pauseUid = _auth?.currentUser?.uid ?? '';
      if (!state.isBreak && pauseUid.isNotEmpty && _broadcastGroupIds.isNotEmpty) {
        PresencePublisher.instance.schedulePauseIfLong(
          uid: pauseUid,
          broadcastGroupIds: _broadcastGroupIds,
        );
      }

      _disableWakelock();

      _notificationService.showTimerNotification(
        timeRemaining: state.formattedTime,
        subject: state.isBreak
            ? 'Break Time ☕'
            : (state.isOvertime ? '${state.selectedSubject} (Overtime)' : state.selectedSubject),
        isRunning: false,
        isBreakMode: state.isBreak,
      );

      // Start 15-minute background timer for "Abandoned Pause" Nudge
      _abandonedPauseTimer?.cancel();
      _abandonedPauseTimer = Timer(const Duration(minutes: 15), () {
        if (state.status == TimerStatus.paused) {
          _notificationService.showAbandonedPauseNudge();
        }
      });

      // Cross-Device Sync State Transition: PAUSE
      final uid = _auth?.currentUser?.uid ?? '';
      if (uid.isNotEmpty) {
        unawaited(_timerService.pauseActiveSession(
          uid: uid,
          currentElapsedSeconds: state.isBreak ? currentBreakElapsed : currentElapsed,
        ));
      }
    }
  }

  /// Prepares session completion:
  /// 1. Pauses timer ticks.
  /// 2. Sets state to FocusTimerMode.sessionCompleted.
  /// 3. Builds immutable SessionMetadata snapshot for course isolation.
  SessionMetadata prepareSessionCompletion() {
    _stopLocalTicker();
    _expExtensionTimer?.cancel();
    _expExtensionTimer = null;
    _abandonedPauseTimer?.cancel();
    _abandonedPauseTimer = null;
    _notificationService.cancelAbandonedPauseNudge();
    _disableWakelock();

    final now = DateTime.now();
    final totalSecs = state.totalLoggedSeconds;
    final currentElapsed = state.currentElapsedSeconds;
    final currentSubjElapsed = state.currentSubjectElapsedSeconds;
    final currentBreakElapsed = state.breakElapsedSeconds;
    final startTime = _sessionStartTime ?? now.subtract(Duration(seconds: totalSecs));

    final metadata = SessionMetadata.fromSubject(
      state.selectedSubject,
      sessionId: state.activeSessionId,
      totalDurationSeconds: totalSecs,
      sessionStartTime: startTime,
      sessionEndTime: now,
      courseId: state.selectedCourseId,
    );

    state = state.copyWith(
      status: TimerStatus.paused,
      focusMode: FocusTimerMode.sessionCompleted,
      sessionMetadata: metadata,
      baseElapsedSeconds: currentElapsed,
      baseSubjectElapsedSeconds: currentSubjElapsed,
      baseBreakElapsedSeconds: currentBreakElapsed,
      clearStartedAt: true,
    );

    return metadata;
  }

  /// Persists session to Firestore users/{uid}/study_sessions and focus_sessions,
  /// updates user aggregate stats, and resets active timer to 'idle'
  Future<bool> completeSession({
    String? courseId,
    String? courseCode,
    String? topicId,
    int? finalElapsedSeconds,
    String? mode,
    DateTime? sessionStartTime,
    DateTime? sessionEndTime,
    bool? isCompletedCycle,
  }) async {
    if (_isCompletingSession) return false;
    _isCompletingSession = true;
    try {
      _stopLocalTicker();
      _expExtensionTimer?.cancel();
      _expExtensionTimer = null;
      _abandonedPauseTimer?.cancel();
      _abandonedPauseTimer = null;
      _notificationService.cancelAbandonedPauseNudge();
      _disableWakelock();

      final uid = _auth?.currentUser?.uid ?? '';
      final elapsed = finalElapsedSeconds ?? state.totalLoggedSeconds;
      final start = sessionStartTime ?? _sessionStartTime ?? DateTime.now().toUtc().subtract(Duration(seconds: elapsed));
      final sessionMode = mode ?? (state.timerType == TimerType.stopwatch ? 'stopwatch' : 'countdown');

      if (uid.isEmpty) return false;

      final isCycleDone = isCompletedCycle ??
          ((state.timerType == TimerType.target)
              ? (elapsed >= state.targetSeconds - 5)
              : (elapsed >= 1500));

      final success = await _timerService.completeSession(
        uid: uid,
        sessionId: state.activeSessionId,
        courseId: courseId ?? state.selectedCourseId,
        courseCode: courseCode ?? state.selectedSubject,
        topicId: topicId ?? state.selectedTopicId,
        finalElapsedSeconds: elapsed,
        mode: sessionMode,
        sessionStartTime: start,
        sessionEndTime: sessionEndTime,
        isCompletedCycle: isCycleDone,
      );

      if (success && uid.isNotEmpty) {
        unawaited(PresencePublisher.instance.publishStop(
          uid: uid,
          displayName: _broadcastDisplayName,
          broadcastGroupIds: _broadcastGroupIds,
          rawSessionSeconds: elapsed,
        ));
      }

      state = state.copyWith(clearActiveSessionId: true);
      return success;
    } finally {
      _isCompletingSession = false;
    }
  }

  /// Automatically launches the earned break clock after session completion:
  /// Dynamically computes break based on ACTUAL elapsed focus time using 5:1 ratio:
  /// e.g. 50 mins stopwatch study -> 10 mins break (NOT 1 min).
  void startBreakAfterSession([int? focusElapsedSeconds]) {
    _abandonedPauseTimer?.cancel();
    _abandonedPauseTimer = null;
    _notificationService.cancelAbandonedPauseNudge();

    final elapsed = focusElapsedSeconds ?? state.totalLoggedSeconds;
    final int earnedBreak;
    if (state.timerType == TimerType.stopwatch) {
      final breakMinutes = calculateBreakMinutes(elapsed);
      earnedBreak = breakMinutes * 60;
    } else {
      earnedBreak = (focusElapsedSeconds != null)
          ? (focusElapsedSeconds / 5).floor().clamp(60, 7200)
          : state.earnedBreakSeconds.clamp(60, 7200);
    }

    final breakNow = DateTime.now().toUtc();
    state = state.copyWith(
      mode: TimerMode.breakTime,
      focusMode: FocusTimerMode.breakRunning,
      status: TimerStatus.running,
      breakDurationSeconds: earnedBreak,
      baseBreakElapsedSeconds: 0,
      startedAt: breakNow,
      overtimeSeconds: 0,
      extraElapsedSeconds: 0,
      currentSubjectElapsedSeconds: 0,
      baseSubjectElapsedSeconds: 0,
    );

    _enableWakelock();
    _notificationService.showBreakAlertNotification();
    _notificationService.showTimerNotification(
      timeRemaining: state.formattedTime,
      subject: 'Break Time ☕',
      isRunning: true,
      isBreakMode: true,
    );

    _startLocalTicker();

    final uid = _auth?.currentUser?.uid ?? '';
    if (uid.isNotEmpty) {
      unawaited(_timerService.startActiveSession(
        uid: uid,
        mode: 'break',
        courseId: state.selectedCourseId,
        courseCode: state.selectedSubject,
        courseTitle: state.selectedSubject,
        topicId: state.selectedTopicId,
        targetDurationSeconds: earnedBreak,
        cycleIndex: state.cycleIndex,
      ));
    }
  }

  /// Finish Session works gracefully in BOTH Running and Paused states
  Future<int> finishSession() async {
    final meta = prepareSessionCompletion();
    await completeSession(
      courseId: meta.courseId,
      courseCode: meta.courseCode,
      finalElapsedSeconds: meta.totalDurationSeconds,
      mode: state.timerType == TimerType.stopwatch ? 'stopwatch' : 'countdown',
      sessionStartTime: meta.sessionStartTime,
    );
    return meta.durationMinutes;
  }

  /// End Break Time and return to initial Focus mode (cancels notification)
  void endBreak() {
    _stopLocalTicker();
    _expExtensionTimer?.cancel();
    _expExtensionTimer = null;
    _abandonedPauseTimer?.cancel();
    _abandonedPauseTimer = null;
    _sessionStartTime = null;
    _notificationService.cancelTimerNotification();
    _notificationService.cancelAbandonedPauseNudge();

    _disableWakelock();

    final uid = _auth?.currentUser?.uid ?? '';
    if (uid.isNotEmpty) {
      unawaited(_timerService.resetActiveSession(uid));
    }

    state = TimerState(
      mode: TimerMode.focus,
      focusMode: FocusTimerMode.idle,
      status: TimerStatus.initial,
      timerType: state.timerType,
      baseElapsedSeconds: 0,
      targetSeconds: state.targetSeconds > 0 ? state.targetSeconds : 1500,
      breakDurationSeconds: calculateBreakMinutes(state.targetSeconds > 0 ? state.targetSeconds : 1500) * 60,
      baseBreakElapsedSeconds: 0,
      selectedSubject: state.selectedSubject,
      selectedCourseId: state.selectedCourseId,
      selectedTopicId: state.selectedTopicId,
      baseSubjectElapsedSeconds: 0,
      cycleIndex: state.cycleIndex,
    );
  }

  /// Discard and cancel the active session without saving or logging any time, resetting to idle
  void discardSession() {
    endSession();
  }

  /// End current session completely without logging extra time (cancels timers and notifications)
  void endSession() {
    _stopLocalTicker();
    _expExtensionTimer?.cancel();
    _expExtensionTimer = null;
    _abandonedPauseTimer?.cancel();
    _abandonedPauseTimer = null;
    _sessionStartTime = null;
    _notificationService.cancelTimerNotification();
    _notificationService.cancelAbandonedPauseNudge();

    _disableWakelock();

    final uid = _auth?.currentUser?.uid ?? '';
    if (uid.isNotEmpty) {
      unawaited(_timerService.resetActiveSession(uid));
    }

    state = TimerState(
      mode: TimerMode.focus,
      focusMode: FocusTimerMode.idle,
      status: TimerStatus.initial,
      timerType: state.timerType,
      baseElapsedSeconds: 0,
      targetSeconds: state.targetSeconds > 0 ? state.targetSeconds : 1500,
      breakDurationSeconds: calculateBreakMinutes(state.targetSeconds > 0 ? state.targetSeconds : 1500) * 60,
      baseBreakElapsedSeconds: 0,
      selectedSubject: state.selectedSubject,
      selectedCourseId: state.selectedCourseId,
      selectedTopicId: state.selectedTopicId,
      baseSubjectElapsedSeconds: 0,
      cycleIndex: state.cycleIndex,
    );
  }

  /// Resets timer to initial focus state (cancels notification)
  void resetTimer() {
    _stopLocalTicker();
    _expExtensionTimer?.cancel();
    _expExtensionTimer = null;
    _abandonedPauseTimer?.cancel();
    _abandonedPauseTimer = null;
    _sessionStartTime = null;
    _notificationService.cancelTimerNotification();
    _notificationService.cancelAbandonedPauseNudge();

    _disableWakelock();

    final uid = _auth?.currentUser?.uid ?? '';
    if (uid.isNotEmpty) {
      unawaited(_timerService.resetActiveSession(uid));
    }

    state = TimerState(
      mode: TimerMode.focus,
      focusMode: FocusTimerMode.idle,
      status: TimerStatus.initial,
      timerType: state.timerType,
      baseElapsedSeconds: 0,
      targetSeconds: state.targetSeconds,
      breakDurationSeconds: calculateBreakMinutes(state.targetSeconds) * 60,
      baseBreakElapsedSeconds: 0,
      selectedSubject: state.selectedSubject,
      selectedCourseId: state.selectedCourseId,
      selectedTopicId: state.selectedTopicId,
      baseSubjectElapsedSeconds: 0,
      cycleIndex: state.cycleIndex,
    );
  }

  @override
  void dispose() {
    try {
      WidgetsBinding.instance.removeObserver(this);
    } catch (_) {}
    _activeSessionSub?.cancel();
    _authSub?.cancel();
    _stopLocalTicker();
    _expExtensionTimer?.cancel();
    _expExtensionTimer = null;
    _abandonedPauseTimer?.cancel();
    _abandonedPauseTimer = null;
    _notificationService.cancelTimerNotification();
    _notificationService.cancelAbandonedPauseNudge();

    _disableWakelock();

    super.dispose();
  }
}
