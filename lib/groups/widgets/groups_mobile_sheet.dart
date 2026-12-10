import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/theme/app_colors.dart';
import '../../utils/safe_haptics.dart';
import '../config/groups_remote_config.dart';
import '../providers/groups_providers.dart';
import 'groups_home_screen.dart';

/// Mobile full-screen slide-up Study Groups layer with drag handle and back chevron.
class GroupsMobileSheet extends ConsumerWidget {
  const GroupsMobileSheet({super.key});

  static Future<void> show(BuildContext context) async {
    if (!GroupsRemoteConfig.instance.groupsEnabled) return;
    final container = ProviderScope.containerOf(context, listen: false);
    container.read(groupsPanelOpenProvider.notifier).state = true;
    try {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: Colors.transparent,
        builder: (_) => const GroupsMobileSheet(),
      );
    } finally {
      container.read(groupsPanelOpenProvider.notifier).state = false;
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = AppColors.of(context);
    final height = MediaQuery.of(context).size.height * 0.94;

    return Container(
      height: height,
      decoration: BoxDecoration(
        color: colors.background,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        border: Border.all(color: colors.surfaceBorder, width: 1),
      ),
      child: Column(
        children: [
          const SizedBox(height: 10),
          // Drag handle
          Container(
            width: 38,
            height: 4,
            decoration: BoxDecoration(
              color: colors.surfaceBorder,
              borderRadius: BorderRadius.circular(999),
            ),
          ),
          // Top bar with back chevron
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 16, 4),
            child: Row(
              children: [
                IconButton(
                  icon: Icon(Icons.chevron_left_rounded, color: colors.textPrimary, size: 26),
                  tooltip: 'Back',
                  onPressed: () {
                    SafeHaptics.selectionClick();
                    Navigator.of(context).pop();
                  },
                ),
                Text(
                  'STUDY GROUPS',
                  style: GoogleFonts.jetBrainsMono(
                    color: colors.textMuted,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.0,
                  ),
                ),
              ],
            ),
          ),
          const Expanded(
            child: GroupsHomeScreen(
              embedded: true,
              isTabVisible: true,
            ),
          ),
        ],
      ),
    );
  }
}
