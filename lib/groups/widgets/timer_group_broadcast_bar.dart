import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/theme/app_colors.dart';
import '../../providers/timer_provider.dart';
import '../../providers/user_profile_provider.dart';
import '../config/groups_remote_config.dart';
import '../providers/groups_providers.dart';

/// Compact "Broadcast to" group toggle chips shown on [TimerScreen].
/// Keeps [TimerNotifier] synchronized with the user's selected broadcast groups.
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

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.surfaceBorder),
      ),
      child: Wrap(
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
                'Broadcast to:',
                style: GoogleFonts.plusJakartaSans(
                  color: colors.textMuted,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          ...groups.map((g) {
            final isOn = selectedSet == null || selectedSet.contains(g.gid);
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
                final next = Set<String>.from(
                  selectedSet ?? groups.map((e) => e.gid),
                );
                if (val) {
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
    );
  }
}
