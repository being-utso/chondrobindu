import 'package:flutter/foundation.dart';

/// Feature flags, quota tunables, circuit-breaker, and debug read/write telemetry
/// for YPT-style Study Groups on the free Firebase Spark plan.
class GroupsRemoteConfig {
  GroupsRemoteConfig._();
  static final GroupsRemoteConfig instance = GroupsRemoteConfig._();

  /// Remote Config kill-switch (kept false until approved for production release,
  /// can be overridden in debug/test).
  bool groupsEnabled = kDebugMode;

  int maxGroupsPerUser = 5;
  int defaultGroupCap = 30;
  int maxGroupCap = 50;
  int minStreakMinutes = 20;
  int expExtensionMinutes = 35;
  int stopwatchExpHours = 3;
  int debounceSeconds = 4;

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
