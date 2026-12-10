import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/theme/app_colors.dart';
import '../models/study_group_models.dart';
import '../utils/study_clock.dart';

/// Live members tab matching Stitch `Groups - Live View` (Mobile & Desktop).
/// Computes `now - sa` locally every 1 second with zero Firestore writes.
class GroupsLiveTab extends StatefulWidget {
  final List<LiveMemberState> members;
  final String currentUid;
  final Set<String> blockedUids;
  final Map<String, GroupMember> membershipByUid;

  const GroupsLiveTab({
    super.key,
    required this.members,
    required this.currentUid,
    this.blockedUids = const {},
    this.membershipByUid = const {},
  });

  @override
  State<GroupsLiveTab> createState() => _GroupsLiveTabState();
}

class _GroupsLiveTabState extends State<GroupsLiveTab> {
  Timer? _ticker;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(() => _now = DateTime.now());
      }
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final visible = widget.members.where((m) => !widget.blockedUids.contains(m.uid)).toList();

    final hiddenMembers = <LiveMemberState>[];
    final liveMembers = <LiveMemberState>[];
    final idleMembers = <LiveMemberState>[];

    for (final m in visible) {
      final meta = widget.membershipByUid[m.uid];
      if (meta != null && !meta.shareLive && m.uid != widget.currentUid) {
        hiddenMembers.add(m);
      } else if (m.isCurrentlyLive(_now)) {
        liveMembers.add(m);
      } else {
        idleMembers.add(m);
      }
    }

    if (visible.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 40),
          child: Text(
            'No members in this group yet.',
            style: GoogleFonts.plusJakartaSans(color: colors.textMuted, fontSize: 13),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // STUDYING NOW section header
        Row(
          children: [
            Text(
              'STUDYING NOW',
              style: GoogleFonts.jetBrainsMono(
                color: colors.textMuted,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.9,
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: colors.secondary.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: colors.secondary.withValues(alpha: 0.35)),
              ),
              child: Text(
                '${liveMembers.length} active',
                style: GoogleFonts.jetBrainsMono(
                  color: colors.secondary,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (liveMembers.isEmpty)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: colors.surfaceBorder),
            ),
            child: Text(
              'No one is studying right now. Start the timer to go live.',
              style: GoogleFonts.plusJakartaSans(color: colors.textMuted, fontSize: 12.5),
            ),
          )
        else
          ...liveMembers.map((m) => _buildLiveMemberCard(colors, m)),

        if (idleMembers.isNotEmpty || hiddenMembers.isNotEmpty) ...[
          const SizedBox(height: 18),
          Row(
            children: [
              Text(
                'IDLE',
                style: GoogleFonts.jetBrainsMono(
                  color: colors.textMuted,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.9,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${idleMembers.length + hiddenMembers.length} offline',
                style: GoogleFonts.jetBrainsMono(
                  color: colors.textMuted,
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ...idleMembers.map((m) => _buildIdleMemberCard(colors, m)),
          ...hiddenMembers.map((m) => _buildHiddenMemberCard(colors, m)),
        ],
      ],
    );
  }

  Widget _buildLiveMemberCard(ChondrobinduThemeColors colors, LiveMemberState m) {
    final isMe = m.uid == widget.currentUid;
    final meta = widget.membershipByUid[m.uid];
    final showSubject = (meta?.shareSubject ?? true) && m.presence.sub.isNotEmpty;
    final elapsed = m.liveElapsedSeconds(_now);
    final initials = m.n.isNotEmpty ? m.n[0].toUpperCase() : '?';

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isMe ? colors.secondary.withValues(alpha: 0.55) : colors.surfaceBorder,
          width: 1,
        ),
      ),
      child: Row(
        children: [
          Stack(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: colors.secondary.withValues(alpha: 0.14),
                  border: Border.all(color: colors.secondary, width: 1.5),
                ),
                alignment: Alignment.center,
                child: Text(
                  initials,
                  style: GoogleFonts.plusJakartaSans(
                    color: colors.secondary,
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                ),
              ),
              Positioned(
                right: 0,
                bottom: 0,
                child: AnimatedOpacity(
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 650),
                  opacity: MediaQuery.disableAnimationsOf(context)
                      ? 1.0
                      : (_now.second.isEven ? 1.0 : 0.45),
                  child: Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: colors.secondary,
                      shape: BoxShape.circle,
                      border: Border.all(color: colors.surface, width: 1.5),
                    ),
                  ),
                ),
              ),
            ],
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
                    fontWeight: FontWeight.w700,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 3),
                if (showSubject)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: colors.recessed,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: colors.surfaceBorder, width: 0.8),
                    ),
                    child: Text(
                      m.presence.sub,
                      style: GoogleFonts.jetBrainsMono(
                        color: colors.primary,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  )
                else
                  Text(
                    'Focusing',
                    style: GoogleFonts.plusJakartaSans(color: colors.textMuted, fontSize: 11.5),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: colors.secondary.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  'LIVE',
                  style: GoogleFonts.jetBrainsMono(
                    color: colors.secondary,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                StudyClock.formatHms(elapsed),
                style: GoogleFonts.jetBrainsMono(
                  color: colors.textPrimary,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildIdleMemberCard(ChondrobinduThemeColors colors, LiveMemberState m) {
    final isMe = m.uid == widget.currentUid;
    final initials = m.n.isNotEmpty ? m.n[0].toUpperCase() : '?';
    final ago = m.lu != null ? _formatAgo(_now.difference(m.lu!)) : 'Offline';

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.surfaceBorder, width: 1),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 17,
            backgroundColor: colors.recessed,
            child: Text(
              initials,
              style: GoogleFonts.plusJakartaSans(
                color: colors.textMuted,
                fontWeight: FontWeight.w600,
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
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  ago,
                  style: GoogleFonts.plusJakartaSans(color: colors.textMuted, fontSize: 11.5),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: colors.recessed,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              'IDLE',
              style: GoogleFonts.jetBrainsMono(
                color: colors.textMuted,
                fontSize: 10,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHiddenMemberCard(ChondrobinduThemeColors colors, LiveMemberState m) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.surfaceBorder, width: 1),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 17,
            backgroundColor: colors.recessed,
            child: Icon(Icons.lock_outline_rounded, size: 15, color: colors.textMuted),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  m.n,
                  style: GoogleFonts.plusJakartaSans(
                    color: colors.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  'Hidden status',
                  style: GoogleFonts.plusJakartaSans(color: colors.textMuted, fontSize: 11.5),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _formatAgo(Duration d) {
    if (d.inMinutes < 2) return 'Just now';
    if (d.inMinutes < 60) return 'Last studied ${d.inMinutes}m ago';
    if (d.inHours < 24) return 'Last studied ${d.inHours}h ago';
    return 'Last studied ${d.inDays}d ago';
  }
}
