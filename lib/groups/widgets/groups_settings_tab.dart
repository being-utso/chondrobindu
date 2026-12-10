import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/theme/app_colors.dart';
import '../../utils/safe_haptics.dart';
import '../models/study_group_models.dart';

/// Group Settings & Privacy tab matching Stitch `Groups - Settings & Privacy`.
/// On desktop (`showInviteAndRules: false`), avoids duplicating `Invite Code` and
/// `Group Rules` that already appear in the right sidebar.
class GroupsSettingsTab extends StatelessWidget {
  final StudyGroup group;
  final GroupMember? myMembership;
  final String currentUid;
  final String courseWord;
  final bool showInviteAndRules;
  final void Function({bool? shareLive, bool? shareSubject, bool? shareStreak}) onUpdatePrivacy;
  final VoidCallback onLeaveGroup;
  final VoidCallback? onDeleteGroup;

  const GroupsSettingsTab({
    super.key,
    required this.group,
    required this.myMembership,
    required this.currentUid,
    required this.courseWord,
    this.showInviteAndRules = true,
    required this.onUpdatePrivacy,
    required this.onLeaveGroup,
    this.onDeleteGroup,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final shareLive = myMembership?.shareLive ?? true;
    final shareSubject = myMembership?.shareSubject ?? true;
    final shareStreak = myMembership?.shareStreak ?? true;
    final isOwner = group.ownerUid == currentUid;
    final rules = group.effectiveRules;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // PRIVACY IN THIS GROUP
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: colors.surfaceBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      'PRIVACY IN THIS GROUP',
                      style: GoogleFonts.jetBrainsMono(
                        color: colors.textMuted,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: colors.success.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      'Active',
                      style: GoogleFonts.jetBrainsMono(
                        color: colors.success,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _privacyToggle(
                colors: colors,
                title: 'Share my live status',
                subtitle: 'Show when you are currently in a focus session.',
                value: shareLive,
                onChanged: (v) => onUpdatePrivacy(shareLive: v),
              ),
              Divider(color: colors.surfaceBorder, height: 18),
              _privacyToggle(
                colors: colors,
                title: 'Show my ${courseWord.toLowerCase()}',
                subtitle: 'Display your active ${courseWord.toLowerCase()} label to peers.',
                value: shareSubject,
                onChanged: (v) => onUpdatePrivacy(shareSubject: v),
              ),
              Divider(color: colors.surfaceBorder, height: 18),
              _privacyToggle(
                colors: colors,
                title: 'Show my streak',
                subtitle: 'Include your consecutive daily study count on the leaderboard.',
                value: shareStreak,
                onChanged: (v) => onUpdatePrivacy(shareStreak: v),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Icon(Icons.lock_outline_rounded, size: 13, color: colors.textMuted),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Only members of this group can see this.',
                      style: GoogleFonts.plusJakartaSans(color: colors.textMuted, fontSize: 11.5),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),

        if (showInviteAndRules) ...[
          const SizedBox(height: 14),
          // INVITE CODE
          Container(
            padding: const EdgeInsets.all(16),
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
                      Text(
                        'INVITE CODE',
                        style: GoogleFonts.jetBrainsMono(
                          color: colors.textMuted,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.8,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        group.inviteCode,
                        style: GoogleFonts.jetBrainsMono(
                          color: colors.primary,
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.5,
                        ),
                      ),
                    ],
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: () {
                    SafeHaptics.selectionClick();
                    Clipboard.setData(ClipboardData(text: group.inviteCode));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Invite code copied')),
                    );
                  },
                  icon: const Icon(Icons.content_copy_rounded, size: 15),
                  label: const Text('Copy'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          // GROUP RULES (quiet accountability, no chat)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: colors.surfaceBorder),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'GROUP RULES',
                  style: GoogleFonts.jetBrainsMono(
                    color: colors.textMuted,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                  ),
                ),
                const SizedBox(height: 10),
                ...List.generate(rules.length, (i) {
                  final numStr = (i + 1).toString().padLeft(2, '0');
                  return Padding(
                    padding: EdgeInsets.only(bottom: i < rules.length - 1 ? 6 : 0),
                    child: _ruleRow(colors, numStr, rules[i]),
                  );
                }),
              ],
            ),
          ),
        ],

        const SizedBox(height: 14),

        // LEAVE / DELETE
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.redAccent.withValues(alpha: 0.35)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isOwner ? 'Delete group' : 'Leave group',
                      style: GoogleFonts.plusJakartaSans(
                        color: colors.textPrimary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      isOwner
                          ? 'Archive ${group.name} for all members.'
                          : 'Remove yourself from ${group.name}. You can rejoin with an invite code.',
                      style: GoogleFonts.plusJakartaSans(color: colors.textMuted, fontSize: 11.5),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.redAccent,
                  side: BorderSide(color: Colors.redAccent.withValues(alpha: 0.6)),
                ),
                onPressed: isOwner ? (onDeleteGroup ?? onLeaveGroup) : onLeaveGroup,
                child: Text(isOwner ? 'Delete' : 'Leave'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _privacyToggle({
    required ChondrobinduThemeColors colors,
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: GoogleFonts.plusJakartaSans(
                  color: colors.textPrimary,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: GoogleFonts.plusJakartaSans(color: colors.textMuted, fontSize: 11.5),
              ),
            ],
          ),
        ),
        Switch.adaptive(
          value: value,
          activeTrackColor: colors.primary,
          onChanged: (v) {
            SafeHaptics.selectionClick();
            onChanged(v);
          },
        ),
      ],
    );
  }

  Widget _ruleRow(ChondrobinduThemeColors colors, String num, String text) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          num,
          style: GoogleFonts.jetBrainsMono(
            color: colors.secondary,
            fontSize: 11,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: GoogleFonts.plusJakartaSans(color: colors.textMuted, fontSize: 12),
          ),
        ),
      ],
    );
  }
}
