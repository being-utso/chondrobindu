import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter/foundation.dart';

/// Feature flags, quota tunables, circuit-breaker, and debug read/write telemetry
/// for YPT-style Study Groups on the free Firebase Spark plan.
class GroupsRemoteConfig {
  GroupsRemoteConfig._();
  static final GroupsRemoteConfig instance = GroupsRemoteConfig._();

  /// Remote Config kill-switch (kept false in release until approved,
  /// enabled in debug/test).
  bool groupsEnabled = kDebugMode;

  int maxGroupsPerUser = 15;
  int maxActiveBroadcastGroups = 15;
  int defaultGroupCap = 30;
  int maxGroupCap = 50;
  int minStreakMinutes = 20;
  int expExtensionMinutes = 35;
  int stopwatchExpHours = 3;
  int debounceSeconds = 4;

  /// Fetches and activates Firebase Remote Config tunables safely ($0 Spark plan).
  Future<void> initialize() async {
    if (Firebase.apps.isEmpty) return;
    try {
      final rc = FirebaseRemoteConfig.instance;
      await rc.setConfigSettings(RemoteConfigSettings(
        fetchTimeout: const Duration(seconds: 8),
        minimumFetchInterval: const Duration(hours: 6),
      ));
      await rc.setDefaults({
        'groups_enabled': kDebugMode,
        'groups_max_per_user': 15,
        'groups_max_broadcasts': 15,
        'groups_default_cap': 30,
        'groups_max_cap': 50,
        'groups_min_streak_minutes': 20,
        'groups_exp_extension_minutes': 35,
        'groups_stopwatch_exp_hours': 3,
        'groups_debounce_seconds': 4,
      });
      await rc.fetchAndActivate();
      groupsEnabled = rc.getBool('groups_enabled');
      maxGroupsPerUser = rc.getInt('groups_max_per_user').clamp(1, 20);
      maxActiveBroadcastGroups =
          rc.getInt('groups_max_broadcasts').clamp(1, 20);
      defaultGroupCap = rc.getInt('groups_default_cap').clamp(2, 50);
      maxGroupCap = rc.getInt('groups_max_cap').clamp(2, 50);
      minStreakMinutes = rc.getInt('groups_min_streak_minutes').clamp(5, 120);
      expExtensionMinutes = rc.getInt('groups_exp_extension_minutes').clamp(15, 60);
      stopwatchExpHours = rc.getInt('groups_stopwatch_exp_hours').clamp(1, 4);
      debounceSeconds = rc.getInt('groups_debounce_seconds').clamp(2, 10);
    } catch (e) {
      debugPrint('[GROUPS_RC] Remote Config init fallback to defaults: $e');
    }
  }

  /// Circuit-breaker tripped when Firestore returns `resource-exhausted`.
  bool _circuitBreakerTripped = false;
  bool get isCircuitBreakerTripped => _circuitBreakerTripped;

  final ValueNotifier<int> debugReadCount = ValueNotifier<int>(0);
  final ValueNotifier<int> debugWriteCount = ValueNotifier<int>(0);
  final Map<String, int> _screenReads = <String, int>{};
  final Map<String, int> _screenWrites = <String, int>{};

  void tripCircuitBreaker() {
    _circuitBreakerTripped = true;
    debugPrint('[GROUPS_QUOTA] Circuit breaker tripped (read-only cached mode).');
  }

  void resetCircuitBreaker() {
    _circuitBreakerTripped = false;
  }

  void recordRead(String screen, [int count = 1]) {
    if (!kDebugMode) return;
    debugReadCount.value += count;
    _screenReads[screen] = (_screenReads[screen] ?? 0) + count;
  }

  void recordWrite(String screen, [int count = 1]) {
    if (!kDebugMode) return;
    debugWriteCount.value += count;
    _screenWrites[screen] = (_screenWrites[screen] ?? 0) + count;
  }

  Map<String, int> get readsByScreen => Map.unmodifiable(_screenReads);
  Map<String, int> get writesByScreen => Map.unmodifiable(_screenWrites);
}
