import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/theme/app_colors.dart';
import '../../utils/safe_haptics.dart';
import '../config/groups_remote_config.dart';
import '../providers/groups_providers.dart';
import 'groups_home_screen.dart';

/// Desktop (~400px) right-side slide-over Study Groups panel with an "Open full view" action.
class GroupsSlideOverPanel extends ConsumerWidget {
  const GroupsSlideOverPanel({super.key});

  static Future<void> show(BuildContext context) async {
    if (!GroupsRemoteConfig.instance.groupsEnabled) return;
    final container = ProviderScope.containerOf(context, listen: false);
    if (container.read(groupsPanelOpenProvider)) return;
    container.read(groupsPanelOpenProvider.notifier).state = true;
    try {
      await showGeneralDialog<void>(
        context: context,
        barrierDismissible: true,
        barrierLabel: 'Close Study Groups',
        barrierColor: Colors.black.withValues(alpha: 0.45),
        transitionDuration: const Duration(milliseconds: 220),
        pageBuilder: (dialogCtx, anim, secondaryAnim) => const Align(
          alignment: Alignment.centerRight,
          child: GroupsSlideOverPanel(),
        ),
        transitionBuilder: (dialogCtx, anim, secondaryAnim, child) {
          final offset = Tween<Offset>(
            begin: const Offset(1, 0),
            end: Offset.zero,
          ).animate(CurvedAnimation(parent: anim, curve: Curves.easeOutCubic));
          return SlideTransition(position: offset, child: child);
        },
      );
    } finally {
      container.read(groupsPanelOpenProvider.notifier).state = false;
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = AppColors.of(context);
    final panelWidth = MediaQuery.of(context).size.width.clamp(340.0, 408.0);

    return Material(
      color: Colors.transparent,
      child: Container(
        width: panelWidth,
        height: double.infinity,
        decoration: BoxDecoration(
          color: colors.background,
          border: Border(left: BorderSide(color: colors.surfaceBorder, width: 1)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.35),
              blurRadius: 28,
              offset: const Offset(-6, 0),
            ),
          ],
        ),
        child: SafeArea(
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.fromLTRB(16, 12, 10, 12),
                decoration: BoxDecoration(
                  color: colors.surface,
                  border: Border(bottom: BorderSide(color: colors.surfaceBorder, width: 1)),
                ),
                child: Row(
                  children: [
                    Icon(Icons.groups_rounded, color: colors.secondary, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'STUDY GROUPS',
                        style: GoogleFonts.jetBrainsMono(
                          color: colors.textPrimary,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () {
                        SafeHaptics.selectionClick();
                        Navigator.of(context).pop();
                        Navigator.of(context).pushNamed('/groups');
                      },
                      icon: Icon(Icons.open_in_new_rounded, size: 14, color: colors.primary),
                      label: Text(
                        'Open full view',
                        style: GoogleFonts.plusJakartaSans(
                          color: colors.primary,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: Icon(Icons.close_rounded, color: colors.textMuted, size: 20),
                      tooltip: 'Close',
                      onPressed: () => Navigator.of(context).pop(),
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
        ),
      ),
    );
  }
}
