// ignore_for_file: avoid_print

/// Capacity simulation estimating daily Firestore reads & writes on the free
/// Firebase Spark plan (50,000 reads/day, 20,000 writes/day).
///
/// Run with: `dart run test/groups/spark_capacity_sim.dart`
class SparkCapacityModel {
  static ({int readsPerUser, int writesPerUser, int totalReads, int totalWrites}) simulate({
    required int dau,
    int avgGroupsPerUser = 2,
    int sessionsPerDay = 3,
    int groupOpensPerDay = 2,
    int directoryBrowsesPerDay = 1,
  }) {
    // Reads per active user/day:
    // - Open app: getMyGroups (avgGroupsPerUser) + stats/summary (1)
    // - Open Groups detail: 1 live/state listener attach + 1 members get per open
    // - Public directory browse: 1-2 shard reads
    final readsPerUser =
        avgGroupsPerUser + 1 + (groupOpensPerDay * 2) + directoryBrowsesPerDay;

    // Writes per active user/day:
    // - Each session: start (1) + stop (1) per broadcast group + 1 personal stats/summary
    //   (no per-second heartbeats, 0 writes for live ticking)
    final writesPerUser = sessionsPerDay * ((2 * avgGroupsPerUser) + 1);

    return (
      readsPerUser: readsPerUser,
      writesPerUser: writesPerUser,
      totalReads: dau * readsPerUser,
      totalWrites: dau * writesPerUser,
    );
  }
}

void main() {
  print('=== Chondrobindu Study Groups Spark Capacity Simulation ===');
  print('Spark daily limits: 50,000 reads | 20,000 writes\n');

  for (final dau in [100, 300, 500, 1000, 1500]) {
    final res = SparkCapacityModel.simulate(dau: dau);
    final readPct = (res.totalReads / 50000 * 100).toStringAsFixed(1);
    final writePct = (res.totalWrites / 20000 * 100).toStringAsFixed(1);
    print(
      'DAU=$dau | Reads: ${res.totalReads} ($readPct% of 50k) | '
      'Writes: ${res.totalWrites} ($writePct% of 20k) '
      '[${res.readsPerUser}R / ${res.writesPerUser}W per user]',
    );
  }
}
