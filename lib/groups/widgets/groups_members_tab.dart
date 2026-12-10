import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/theme/app_colors.dart';
import '../models/study_group_models.dart';
import '../utils/study_clock.dart';

/// Group Members & About tab matching Stitch `Groups - Full Workspace Members`.
/// Privacy-safe: displays display name, role badge, and weekly study time (no student IDs).
class GroupsMembersTab extends StatefulWidget {
  final StudyGroup group;
  final List<LiveMemberState> liveMembers;
  final List<GroupMember> membershipList;
  final String currentUid;
  final Set<String> blockedUids;
  final void Function(String targetUid, GroupRole nextRole)? onToggleAdmin;
  final void Function(String targetUid)? onRemoveMember;
  final void Function(String targetUid)? onBlockMember;
  final VoidCallback? onReportGroup;

  const GroupsMembersTab({
    super.key,
    required this.group,
    required this.liveMembers,
    required this.membershipList,
    required this.currentUid,
    this.blockedUids = const {},
    this.onToggleAdmin,
    this.onRemoveMember,
    this.onBlockMember,
    this.onReportGroup,
  });

  @override
  State<GroupsMembersTab> createState() => _GroupsMembersTabState();
}

class _GroupsMembersTabState extends State<GroupsMembersTab> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final now = DateTime.now();
    final isOwner = widget.group.ownerUid == widget.currentUid;
    final isAdmin = isOwner || widget.group.admins.contains(widget.currentUid);

    final metaByUid = {for (final m in widget.membershipList) m.uid: m};
    final filtered = widget.liveMembers.where((m) {
      if (widget.blockedUids.contains(m.uid)) return false;
      if (_query.trim().isEmpty) return true;
      return m.n.toLowerCase().contains(_query.trim().toLowerCase());
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Search box
        Container(
          height: 38,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: colors.recessed,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: colors.surfaceBorder),
          ),
          child: Row(
            children: [
              Icon(Icons.search_rounded, size: 17, color: colors.textMuted),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  onChanged: (v) => setState(() => _query = v),
                  style: GoogleFonts.plusJakartaSans(color: colors.textPrimary, fontSize: 13),
                  decoration: InputDecoration(
                    hintText: 'Search members...',
                    hintStyle: GoogleFonts.plusJakartaSans(color: colors.textMuted, fontSize: 12.5),
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (filtered.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 28),
            child: Center(
              child: Text(
                'No matching members.',
                style: GoogleFonts.plusJakartaSans(color: colors.textMuted, fontSize: 13),
              ),
            ),
          )
        else
          ...filtered.map((m) {
            final meta = metaByUid[m.uid];
            final role = meta?.role ??
                (m.uid == widget.group.ownerUid
                    ? GroupRole.owner
                    : (widget.group.admins.contains(m.uid) ? GroupRole.admin : GroupRole.member));
            final isMe = m.uid == widget.currentUid;
            final weekSec = m.effectiveWeekSeconds(now);
            final initials = m.n.isNotEmpty ? m.n[0].toUpperCase() : '?';

            return Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: colors.surfaceBorder),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 17,
                    backgroundColor: colors.primary.withValues(alpha: 0.14),
                    child: Text(
                      initials,
                      style: GoogleFonts.plusJakartaSans(
                        color: colors.primary,
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isMe ? '${m.n} (You)' : m.n,
                          style: GoogleFonts.plusJakartaSans(
                            color: colors.textPrimary,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          '${StudyClock.formatCompact(weekSec)} this week',
                          style: GoogleFonts.jetBrainsMono(
                            color: colors.textMuted,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                  _roleBadge(colors, role),
                  if (!isMe)
                    PopupMenuButton<String>(
                      icon: Icon(Icons.more_horiz_rounded, color: colors.textMuted, size: 18),
                      color: colors.surface,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                        side: BorderSide(color: colors.surfaceBorder),
                      ),
                      onSelected: (action) {
                        if (action == 'toggle_admin') {
                          widget.onToggleAdmin?.call(
                            m.uid,
                            role == GroupRole.admin ? GroupRole.member : GroupRole.admin,
                          );
                        } else if (action == 'remove') {
                          widget.onRemoveMember?.call(m.uid);
                        } else if (action == 'block') {
                          widget.onBlockMember?.call(m.uid);
                        } else if (action == 'report') {
                          widget.onReportGroup?.call();
                        }
                      },
                      itemBuilder: (_) => [
                        if (isOwner && role != GroupRole.owner)
                          PopupMenuItem(
                            value: 'toggle_admin',
                            child: Text(
                              role == GroupRole.admin ? 'Remove admin' : 'Make admin',
                              style: GoogleFonts.plusJakartaSans(color: colors.textPrimary, fontSize: 13),
                            ),
                          ),
                        if (isAdmin && role != GroupRole.owner)
                          PopupMenuItem(
                            value: 'remove',
                            child: Text(
                              'Remove',
                              style: GoogleFonts.plusJakartaSans(color: Colors.redAccent, fontSize: 13),
                            ),
                          ),
                        PopupMenuItem(
                          value: 'report',
                          child: Text(
                            'Report',
                            style: GoogleFonts.plusJakartaSans(color: colors.textPrimary, fontSize: 13),
                          ),
                        ),
                        PopupMenuItem(
                          value: 'block',
                          child: Text(
                            'Block',
                            style: GoogleFonts.plusJakartaSans(color: colors.textMuted, fontSize: 13),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            );
          }),
      ],
    );
  }

  Widget _roleBadge(ChondrobinduThemeColors colors, GroupRole role) {
    final label = role == GroupRole.owner ? 'Owner' : (role == GroupRole.admin ? 'Admin' : 'Member');
    final highlight = role != GroupRole.member;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: highlight ? colors.primary.withValues(alpha: 0.14) : colors.recessed,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: highlight ? colors.primary.withValues(alpha: 0.35) : colors.surfaceBorder,
          width: 0.8,
        ),
      ),
      child: Text(
        label,
        style: GoogleFonts.jetBrainsMono(
          color: highlight ? colors.primary : colors.textMuted,
          fontSize: 10.5,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
