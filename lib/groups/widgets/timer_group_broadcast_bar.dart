import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/theme/app_colors.dart';
import '../../providers/timer_provider.dart';
import '../../providers/user_profile_provider.dart';
import '../config/groups_remote_config.dart';
import '../models/study_group_models.dart';
import '../providers/groups_providers.dart';

/// Compact "Broadcast to" group toggle chips + cached live avatar strip on [TimerScreen].
/// Keeps [TimerNotifier] synchronized with selected broadcast groups (zero live listeners).
class TimerGroupBroadcastBar extends ConsumerWidget {
  const TimerGroupBroadcastBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!GroupsRemoteConfig.instance.groupsEnabled) {
      return const SizedBox.shrink();
    }

    final profile = ref.watch(userProfileProvider);
    final groupsAsync = ref.watch(myGroupsProvider);
    final activeIds = ref.watch(activeBroadcastGroupIdsProvider);
    final liveCached = ref.watch(cachedTopGroupLiveMembersProvider).valueOrNull ?? const <LiveMemberState>[];

    // Keep TimerNotifier synced with displayName and selected broadcast groups.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(timerProvider.notifier).setGroupBroadcastContext(
            displayName: profile.displayName,
            groupIds: activeIds,
          );
    });

    final groups = groupsAsync.valueOrNull ?? const [];
    if (groups.isEmpty) return const SizedBox.shrink();

    final colors = AppColors.of(context);
    final selectedSet = ref.watch(broadcastGroupIdsProvider);
    final maxBroadcasts = GroupsRemoteConfig.instance.maxActiveBroadcastGroups;
    final effectiveSelected = selectedSet ??
        groups.take(maxBroadcasts).map((e) => e.gid).toSet();
    final now = DateTime.now();
    final livePeers = liveCached
        .where((m) => m.uid != profile.uid && m.isCurrentlyLive(now))
        .toList();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.surfaceBorder),
      ),
      child: SizedBox(
        width: double.infinity,
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: 10,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.sensors_rounded, size: 15, color: colors.secondary),
                    const SizedBox(width: 6),
                    Text(
                      groups.length > maxBroadcasts
                          ? 'Broadcast to (${activeIds.length}/$maxBroadcasts):'
                          : 'Broadcast to:',
                      style: GoogleFonts.plusJakartaSans(
                        color: colors.textMuted,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                ...groups.map((g) {
                  final isOn = effectiveSelected.contains(g.gid);
                  return FilterChip(
                    label: Text(
                      g.name,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: isOn ? colors.primary : colors.textMuted,
                      ),
                    ),
                    selected: isOn,
                    visualDensity: VisualDensity.compact,
                    selectedColor: colors.primary.withValues(alpha: 0.16),
                    backgroundColor: colors.recessed,
                    checkmarkColor: colors.primary,
                    side: BorderSide(
                      color: isOn ? colors.primary.withValues(alpha: 0.5) : colors.surfaceBorder,
                    ),
                    onSelected: (val) {
                      final next = Set<String>.from(effectiveSelected);
                      if (val) {
                        if (next.length >= maxBroadcasts) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'You can broadcast to at most $maxBroadcasts groups at once.',
                              ),
                              duration: const Duration(seconds: 2),
                            ),
                          );
                          return;
                        }
                        next.add(g.gid);
                      } else {
                        next.remove(g.gid);
                      }
                      ref.read(broadcastGroupIdsProvider.notifier).state = next;
                    },
                  );
                }),
              ],
            ),
            if (livePeers.isNotEmpty)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ...livePeers.take(3).map((m) => Padding(
                        padding: const EdgeInsets.only(right: 4),
                        child: CircleAvatar(
                          radius: 11,
                          backgroundColor: const Color(0xFF4ADE80).withValues(alpha: 0.2),
                          child: Text(
                            m.n.isNotEmpty ? m.n[0].toUpperCase() : 'S',
                            style: GoogleFonts.plusJakartaSans(
                              color: const Color(0xFF4ADE80),
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      )),
                  Text(
                    '${livePeers.length} live',
                    style: GoogleFonts.jetBrainsMono(
                      color: const Color(0xFF4ADE80),
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
