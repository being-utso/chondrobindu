import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../utils/safe_haptics.dart';
import '../config/groups_remote_config.dart';
import '../providers/groups_providers.dart';
import 'groups_mobile_sheet.dart';
import 'groups_slide_over_panel.dart';

/// Opens the appropriate Study Groups entry surface for the current viewport:
/// - `< 900px`: full-screen slide-up mobile layer
/// - `>= 900px`: ~400px right-side desktop slide-over panel
Future<void> openStudyGroupsEntry(
  BuildContext context,
  WidgetRef ref, {
  String? inviteCode,
}) async {
  if (!GroupsRemoteConfig.instance.groupsEnabled) return;
  if (inviteCode != null && inviteCode.trim().isNotEmpty) {
    ref.read(pendingGroupInviteCodeProvider.notifier).state = inviteCode.trim().toUpperCase();
  }
  final width = MediaQuery.of(context).size.width;
  if (width < 900) {
    await GroupsMobileSheet.show(context);
  } else {
    await GroupsSlideOverPanel.show(context);
  }
}

/// Top-bar Study Groups people icon button with a luminous rust live indicator dot.
/// Uses cached/last-known peer state (`cachedTopGroupLiveMembersProvider`) with zero
/// background Firestore listeners, and hides completely when `groupsEnabled` is false.
class GroupsNavButton extends ConsumerWidget {
  final bool isMobile;

  const GroupsNavButton({
    super.key,
    this.isMobile = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!GroupsRemoteConfig.instance.groupsEnabled) {
      return const SizedBox.shrink();
    }

    final colors = AppColors.of(context);
    final isPanelOpen = ref.watch(groupsPanelOpenProvider);
    final isWorkspaceActive = ref.watch(groupsWorkspaceActiveProvider);
    final isActive = isPanelOpen || isWorkspaceActive;

    final liveMembers = ref.watch(cachedTopGroupLiveMembersProvider).valueOrNull ?? const [];
    final now = DateTime.now();
    final hasLivePeers = liveMembers.any((m) => m.isCurrentlyLive(now));

    return Tooltip(
      message: 'Study Groups (G)',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () {
            SafeHaptics.selectionClick();
            openStudyGroupsEntry(context, ref);
          },
          child: Container(
            width: isMobile ? 44 : 36,
            height: isMobile ? 44 : 36,
            decoration: BoxDecoration(
              color: isActive ? colors.primary.withValues(alpha: 0.14) : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
              border: isActive
                  ? Border.all(color: colors.primary.withValues(alpha: 0.35), width: 1)
                  : null,
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Icon(
                  isActive ? Icons.group_rounded : Icons.group_outlined,
                  color: isActive ? colors.primary : colors.textMuted,
                  size: isMobile ? 22 : 20,
                ),
                if (hasLivePeers)
                  Positioned(
                    top: isMobile ? 9 : 6,
                    right: isMobile ? 9 : 6,
                    child: Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: colors.secondary,
                        shape: BoxShape.circle,
                        border: Border.all(color: colors.surface, width: 1.5),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
