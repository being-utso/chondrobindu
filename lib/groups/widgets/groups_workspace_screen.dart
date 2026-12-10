import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/theme/app_colors.dart';
import '../../providers/nav_provider.dart';
import '../../utils/safe_haptics.dart';
import '../../widgets/desktop_nav_bar.dart';
import '../config/groups_remote_config.dart';
import '../providers/groups_providers.dart';
import 'groups_home_screen.dart';

/// Full Study Groups workspace route (`/groups` and `/groups/:gid`).
/// Not in the top nav; the people icon (`GroupsNavButton`) highlights as active here.
/// Collapses to the mobile layout below 900px.
class GroupsWorkspaceScreen extends ConsumerStatefulWidget {
  final String? initialGroupId;
  final String? initialInviteCode;

  const GroupsWorkspaceScreen({
    super.key,
    this.initialGroupId,
    this.initialInviteCode,
  });

  @override
  ConsumerState<GroupsWorkspaceScreen> createState() => _GroupsWorkspaceScreenState();
}

class _GroupsWorkspaceScreenState extends ConsumerState<GroupsWorkspaceScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(groupsWorkspaceActiveProvider.notifier).state = true;
      if (widget.initialGroupId != null && widget.initialGroupId!.isNotEmpty) {
        ref.read(activeGroupIdProvider.notifier).state = widget.initialGroupId;
      }
      if (widget.initialInviteCode != null && widget.initialInviteCode!.isNotEmpty) {
        ref.read(pendingGroupInviteCodeProvider.notifier).state =
            widget.initialInviteCode!.trim().toUpperCase();
      }
    });
  }

  @override
  void dispose() {
    // Clear active workspace state safely if still mounted in container.
    try {
      ref.read(groupsWorkspaceActiveProvider.notifier).state = false;
    } catch (_) {}
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!GroupsRemoteConfig.instance.groupsEnabled) {
      return const SizedBox.shrink();
    }

    final colors = AppColors.of(context);
    final isWide = MediaQuery.of(context).size.width >= 900;

    final PreferredSizeWidget appBar = isWide
        ? DesktopNavBar(
            onDestinationSelected: (idx) {
              ref.read(navigationIndexProvider.notifier).state = idx;
              Navigator.of(context).popUntil((route) => route.isFirst);
            },
          ) as PreferredSizeWidget
        : AppBar(
            backgroundColor: colors.surface,
            elevation: 0,
            leading: IconButton(
              icon: Icon(Icons.chevron_left_rounded, color: colors.textPrimary, size: 26),
              onPressed: () {
                SafeHaptics.selectionClick();
                Navigator.of(context).maybePop();
              },
            ),
            title: Text(
              'Study Groups',
              style: GoogleFonts.plusJakartaSans(
                color: colors.textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(1),
              child: Container(height: 1, color: colors.surfaceBorder),
            ),
          );

    return Scaffold(
      backgroundColor: colors.background,
      appBar: appBar,
      body: const GroupsHomeScreen(
        embedded: true,
        isTabVisible: true,
      ),
    );
  }
}
