import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/theme/app_colors.dart';
import '../config/groups_remote_config.dart';

/// Offline status banner matching Stitch `workspace_members_dark` ("Showing saved data (offline)").
class GroupsOfflineBanner extends StatelessWidget {
  final String syncedLabel;

  const GroupsOfflineBanner({
    super.key,
    this.syncedLabel = 'Synced 14m ago',
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: colors.recessed,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colors.surfaceBorder, width: 1),
      ),
      child: Row(
        children: [
          Icon(Icons.cloud_off_rounded, size: 16, color: colors.textMuted),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Showing saved data (offline)',
              style: GoogleFonts.plusJakartaSans(
                color: colors.textPrimary,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Text(
            syncedLabel,
            style: GoogleFonts.jetBrainsMono(
              color: colors.textMuted,
              fontSize: 11,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

/// Circuit-breaker banner shown when Firestore returns `resource-exhausted`.
class GroupsLimitedBanner extends StatelessWidget {
  const GroupsLimitedBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: colors.secondary.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colors.secondary.withValues(alpha: 0.45), width: 1),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.warning_amber_rounded, size: 18, color: colors.secondary),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Groups temporarily limited',
                  style: GoogleFonts.plusJakartaSans(
                    color: colors.textPrimary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Showing cached data. Your focus timer continues normally.',
                  style: GoogleFonts.plusJakartaSans(
                    color: colors.textMuted,
                    fontSize: 11.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Bounded Stitch-styled loading skeletons for Study Groups cards.
class GroupsLoadingSkeleton extends StatelessWidget {
  final int count;

  const GroupsLoadingSkeleton({
    super.key,
    this.count = 4,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Column(
      children: List.generate(count, (i) {
        return Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: colors.surfaceBorder, width: 1),
          ),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: colors.recessed,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      height: 12,
                      width: 120 + (i % 2) * 30,
                      decoration: BoxDecoration(
                        color: colors.recessed,
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      height: 10,
                      width: 80,
                      decoration: BoxDecoration(
                        color: colors.recessed,
                        borderRadius: BorderRadius.circular(5),
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                height: 18,
                width: 68,
                decoration: BoxDecoration(
                  color: colors.recessed,
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
            ],
          ),
        );
      }),
    );
  }
}

/// Compact 3-pane desktop cold-load skeleton matching [GroupsWorkspaceScreen].
class GroupsWorkspaceSkeleton extends StatelessWidget {
  const GroupsWorkspaceSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);

    Widget box({double? width, required double height, double radius = 10}) =>
        Container(
          width: width,
          height: height,
          decoration: BoxDecoration(
            color: colors.recessed,
            borderRadius: BorderRadius.circular(radius),
          ),
        );

    Widget card({required Widget child}) => Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: colors.surfaceBorder, width: 1),
          ),
          child: child,
        );

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Left rail skeleton (256px)
        SizedBox(
          width: 256,
          child: card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                box(width: 96, height: 12, radius: 6),
                const SizedBox(height: 14),
                ...List.generate(
                  4,
                  (i) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Row(
                      children: [
                        box(width: 30, height: 30, radius: 15),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              box(width: 110 + (i % 2) * 24, height: 11, radius: 5),
                              const SizedBox(height: 6),
                              box(width: 72, height: 9, radius: 4),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                box(height: 36, radius: 10),
              ],
            ),
          ),
        ),
        const SizedBox(width: 20),

        // Center pane skeleton
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              card(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        box(width: 180, height: 16, radius: 6),
                        const Spacer(),
                        box(width: 84, height: 24, radius: 8),
                      ],
                    ),
                    const SizedBox(height: 10),
                    box(width: 260, height: 11, radius: 5),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        box(width: 82, height: 32, radius: 8),
                        const SizedBox(width: 8),
                        box(width: 100, height: 32, radius: 8),
                        const SizedBox(width: 8),
                        box(width: 82, height: 32, radius: 8),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              const GroupsLoadingSkeleton(count: 3),
            ],
          ),
        ),
        const SizedBox(width: 20),

        // Right rail skeleton (300px)
        SizedBox(
          width: 300,
          child: Column(
            children: [
              card(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    box(width: 120, height: 12, radius: 6),
                    const SizedBox(height: 14),
                    box(height: 54, radius: 10),
                    const SizedBox(height: 10),
                    box(height: 54, radius: 10),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              card(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    box(width: 96, height: 12, radius: 6),
                    const SizedBox(height: 12),
                    box(height: 40, radius: 10),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Debug-only Spark quota telemetry pill showing live read/write counts.
class GroupsDebugQuotaPill extends StatelessWidget {
  const GroupsDebugQuotaPill({super.key});

  @override
  Widget build(BuildContext context) {
    if (!kDebugMode) return const SizedBox.shrink();
    final colors = AppColors.of(context);
    return ValueListenableBuilder<int>(
      valueListenable: GroupsRemoteConfig.instance.debugReadCount,
      builder: (_, reads, __) {
        return ValueListenableBuilder<int>(
          valueListenable: GroupsRemoteConfig.instance.debugWriteCount,
          builder: (_, writes, __) {
            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: colors.recessed,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: colors.surfaceBorder),
              ),
              child: Text(
                'SPARK R:$reads W:$writes',
                style: GoogleFonts.jetBrainsMono(
                  color: colors.textMuted,
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                ),
              ),
            );
          },
        );
      },
    );
  }
}
