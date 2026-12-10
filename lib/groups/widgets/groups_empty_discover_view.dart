import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/theme/app_colors.dart';
import '../models/study_group_models.dart';

/// Empty state & Public Discover circles matching Stitch `Groups - Empty State & Discover`.
class GroupsEmptyDiscoverView extends StatelessWidget {
  final List<DirectoryGroupItem> directory;
  final VoidCallback onCreateGroup;
  final VoidCallback onJoinWithCode;
  final void Function(DirectoryGroupItem item) onJoinPublic;

  const GroupsEmptyDiscoverView({
    super.key,
    required this.directory,
    required this.onCreateGroup,
    required this.onJoinWithCode,
    required this.onJoinPublic,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: colors.surfaceBorder),
          ),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: colors.primary.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.group_outlined, color: colors.primary, size: 28),
              ),
              const SizedBox(height: 14),
              Text(
                'Study with others',
                style: GoogleFonts.plusJakartaSans(
                  color: colors.textPrimary,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Stay accountable with quiet, real-time focus sessions.',
                textAlign: TextAlign.center,
                style: GoogleFonts.plusJakartaSans(color: colors.textMuted, fontSize: 13),
              ),
              const SizedBox(height: 18),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                alignment: WrapAlignment.center,
                children: [
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: colors.primary,
                      foregroundColor: colors.background,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    onPressed: onCreateGroup,
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('Create a group'),
                  ),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: colors.textPrimary,
                      side: BorderSide(color: colors.surfaceBorder),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    onPressed: onJoinWithCode,
                    icon: const Icon(Icons.key_rounded, size: 16),
                    label: const Text('Join with code'),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (directory.isNotEmpty) ...[
          const SizedBox(height: 20),
          Text(
            'DISCOVER',
            style: GoogleFonts.jetBrainsMono(
              color: colors.textMuted,
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.9,
            ),
          ),
          const SizedBox(height: 10),
          ...directory.map((item) {
            final tag = item.trackTag.isEmpty ? 'OPEN' : item.trackTag.toUpperCase();
            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: colors.surfaceBorder),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                item.name,
                                style: GoogleFonts.plusJakartaSans(
                                  color: colors.textPrimary,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: colors.recessed,
                                borderRadius: BorderRadius.circular(5),
                              ),
                              child: Text(
                                tag,
                                style: GoogleFonts.jetBrainsMono(
                                  color: colors.primary,
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${item.memberCount}/${item.cap} members • Quiet focus active',
                          style: GoogleFonts.plusJakartaSans(
                            color: colors.textMuted,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  OutlinedButton(
                    onPressed: () => onJoinPublic(item),
                    child: const Text('Join'),
                  ),
                ],
              ),
            );
          }),
        ],
      ],
    );
  }
}
