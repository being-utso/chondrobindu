import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/theme/app_colors.dart';
import '../../utils/safe_haptics.dart';
import '../models/study_group_models.dart';

/// Empty state hero AND dedicated Discover & Search view for Public + Invite-Only groups.
class GroupsEmptyDiscoverView extends StatefulWidget {
  final List<DirectoryGroupItem> directory;
  final String userTrackTag;
  final Set<String> joinedGroupIds;
  final Set<String> requestedGroupIds;
  final bool showHero;
  final VoidCallback onCreateGroup;
  final VoidCallback onJoinWithCode;
  final void Function(DirectoryGroupItem item) onJoinPublic;
  final void Function(DirectoryGroupItem item)? onRequestToJoin;
  final void Function(DirectoryGroupItem item)? onCancelRequest;

  const GroupsEmptyDiscoverView({
    super.key,
    required this.directory,
    this.userTrackTag = '',
    this.joinedGroupIds = const {},
    this.requestedGroupIds = const {},
    this.showHero = true,
    required this.onCreateGroup,
    required this.onJoinWithCode,
    required this.onJoinPublic,
    this.onRequestToJoin,
    this.onCancelRequest,
  });

  @override
  State<GroupsEmptyDiscoverView> createState() => _GroupsEmptyDiscoverViewState();
}

class _GroupsEmptyDiscoverViewState extends State<GroupsEmptyDiscoverView> {
  String _searchQuery = '';
  String _trackFilter = 'all'; // 'all', 'university', 'college', 'admission'

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final q = _searchQuery.trim().toLowerCase();

    final filtered = widget.directory.where((item) {
      if (_trackFilter != 'all' && StudyGroup.normalizeTrackTag(item.trackTag) != _trackFilter) {
        return false;
      }
      if (q.isEmpty) return true;
      return item.name.toLowerCase().contains(q) || item.description.toLowerCase().contains(q);
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.showHero) ...[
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
                      onPressed: widget.onCreateGroup,
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: const Text('Create a group'),
                    ),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: colors.textPrimary,
                        side: BorderSide(color: colors.surfaceBorder),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      onPressed: widget.onJoinWithCode,
                      icon: const Icon(Icons.key_rounded, size: 16),
                      label: const Text('Join with code'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
        ],

        // Discover & Search Header
        Row(
          children: [
            Expanded(
              child: Text(
                widget.showHero ? 'DISCOVER' : 'DISCOVER STUDY GROUPS',
                style: GoogleFonts.jetBrainsMono(
                  color: colors.textMuted,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.9,
                ),
              ),
            ),
            if (!widget.showHero)
              TextButton.icon(
                onPressed: widget.onJoinWithCode,
                icon: Icon(Icons.key_rounded, size: 15, color: colors.primary),
                label: Text(
                  'Join with code',
                  style: GoogleFonts.plusJakartaSans(
                    color: colors.primary,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),

        // Search input + Stream filter pills
        Container(
          height: 40,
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
                  onChanged: (v) => setState(() => _searchQuery = v),
                  style: GoogleFonts.plusJakartaSans(color: colors.textPrimary, fontSize: 13),
                  decoration: InputDecoration(
                    hintText: 'Search groups by name...',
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
        const SizedBox(height: 10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _filterPill(colors, 'all', 'All Tracks'),
              _filterPill(colors, 'university', 'University'),
              _filterPill(colors, 'college', 'College / HSC'),
              _filterPill(colors, 'admission', 'Admission'),
            ],
          ),
        ),
        const SizedBox(height: 12),

        if (filtered.isEmpty)
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: colors.surfaceBorder),
            ),
            child: Column(
              children: [
                Icon(Icons.explore_off_outlined, color: colors.textMuted, size: 28),
                const SizedBox(height: 8),
                Text(
                  'No matching study groups found.',
                  style: GoogleFonts.plusJakartaSans(color: colors.textMuted, fontSize: 13),
                ),
              ],
            ),
          )
        else
          ...filtered.map((item) => _buildDirectoryCard(colors, item)),
      ],
    );
  }

  Widget _filterPill(ChondrobinduThemeColors colors, String value, String label) {
    final active = _trackFilter == value;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: () {
          SafeHaptics.selectionClick();
          setState(() => _trackFilter = value);
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: active ? colors.primary : colors.recessed,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: active ? colors.primary : colors.surfaceBorder),
          ),
          child: Text(
            label,
            style: GoogleFonts.plusJakartaSans(
              color: active ? colors.background : colors.textMuted,
              fontSize: 11.5,
              fontWeight: active ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDirectoryCard(ChondrobinduThemeColors colors, DirectoryGroupItem item) {
    final trackNormalized = StudyGroup.normalizeTrackTag(item.trackTag);
    final trackLabel = trackNormalized.isEmpty
        ? 'ALL TRACKS'
        : '${StudyGroup.trackDisplayLabel(trackNormalized).toUpperCase()} ONLY';
    final isPublic = item.visibility == GroupVisibility.public;
    final isJoined = widget.joinedGroupIds.contains(item.gid);
    final isRequested = widget.requestedGroupIds.contains(item.gid);
    final isEligible = widget.userTrackTag.isEmpty ||
        StudyGroup.isTrackEligible(
          groupTrackTag: item.trackTag,
          userTrackTag: widget.userTrackTag,
        );

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.surfaceBorder),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      item.name,
                      style: GoogleFonts.plusJakartaSans(
                        color: colors.textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: isPublic
                            ? colors.success.withValues(alpha: 0.14)
                            : colors.secondary.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Text(
                        isPublic ? 'PUBLIC' : 'INVITE ONLY',
                        style: GoogleFonts.jetBrainsMono(
                          color: isPublic ? colors.success : colors.secondary,
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: colors.recessed,
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (!isEligible) ...[
                            Icon(Icons.lock_outline_rounded, size: 10, color: colors.textMuted),
                            const SizedBox(width: 3),
                          ],
                          Text(
                            trackLabel,
                            style: GoogleFonts.jetBrainsMono(
                              color: isEligible ? colors.primary : colors.textMuted,
                              fontSize: 9.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (item.description.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    item.description,
                    style: GoogleFonts.plusJakartaSans(color: colors.textMuted, fontSize: 12),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
                const SizedBox(height: 4),
                Text(
                  '${item.memberCount}/${item.cap} members',
                  style: GoogleFonts.jetBrainsMono(color: colors.textMuted, fontSize: 11),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          if (isJoined)
            const OutlinedButton(
              onPressed: null,
              child: Text('Joined'),
            )
          else if (!isEligible)
            OutlinedButton.icon(
              onPressed: null,
              icon: const Icon(Icons.lock_outline_rounded, size: 14),
              label: const Text('Locked'),
            )
          else if (isPublic)
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: colors.primary,
                foregroundColor: colors.background,
              ),
              onPressed: () => widget.onJoinPublic(item),
              child: const Text('Join'),
            )
          else if (isRequested)
            OutlinedButton(
              onPressed: widget.onCancelRequest != null ? () => widget.onCancelRequest!(item) : null,
              child: const Text('Requested'),
            )
          else
            OutlinedButton(
              onPressed: widget.onRequestToJoin != null
                  ? () => widget.onRequestToJoin!(item)
                  : () => widget.onJoinPublic(item),
              child: const Text('Request to Join'),
            ),
        ],
      ),
    );
  }
}
