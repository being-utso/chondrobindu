import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/theme/app_colors.dart';
import '../../utils/safe_haptics.dart';
import '../models/study_group_models.dart';

/// Dedicated Admin Tools view (Owner/Admin only) for:
/// 1. Pending Join Requests (Accept / Reject)
/// 2. Edit Group (description, rules, visibility, member cap, rotate invite code)
/// 3. Member Moderation shortcuts (promote/demote admin, remove member)
class GroupsAdminTab extends StatefulWidget {
  final StudyGroup group;
  final List<JoinRequest> joinRequests;
  final List<LiveMemberState> liveMembers;
  final List<GroupMember> membershipList;
  final String currentUid;
  final Future<void> Function(JoinRequest req) onAcceptRequest;
  final Future<void> Function(JoinRequest req) onRejectRequest;
  final Future<void> Function({
    required String description,
    required List<String> rules,
    required GroupVisibility visibility,
    required int cap,
    bool rotateInviteCode,
  }) onSaveGroupSettings;
  final void Function(String uid, GroupRole nextRole) onToggleAdmin;
  final void Function(String uid) onRemoveMember;

  const GroupsAdminTab({
    super.key,
    required this.group,
    required this.joinRequests,
    required this.liveMembers,
    required this.membershipList,
    required this.currentUid,
    required this.onAcceptRequest,
    required this.onRejectRequest,
    required this.onSaveGroupSettings,
    required this.onToggleAdmin,
    required this.onRemoveMember,
  });

  @override
  State<GroupsAdminTab> createState() => _GroupsAdminTabState();
}

class _GroupsAdminTabState extends State<GroupsAdminTab> {
  late TextEditingController _descCtrl;
  late TextEditingController _rulesCtrl;
  late GroupVisibility _visibility;
  late int _cap;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _initFields();
  }

  @override
  void didUpdateWidget(covariant GroupsAdminTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.group.gid != widget.group.gid) {
      _initFields();
    }
  }

  void _initFields() {
    _descCtrl = TextEditingController(text: widget.group.description);
    _rulesCtrl = TextEditingController(text: widget.group.effectiveRules.join('\n'));
    _visibility = widget.group.visibility;
    _cap = widget.group.cap;
  }

  @override
  void dispose() {
    _descCtrl.dispose();
    _rulesCtrl.dispose();
    super.dispose();
  }

  Future<void> _save({bool rotateCode = false}) async {
    setState(() => _saving = true);
    try {
      final rules = _rulesCtrl.text
          .split('\n')
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .take(5)
          .toList();
      await widget.onSaveGroupSettings(
        description: _descCtrl.text.trim(),
        rules: rules,
        visibility: _visibility,
        cap: _cap,
        rotateInviteCode: rotateCode,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(rotateCode ? 'Invite code rotated' : 'Group settings updated')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final isOwner = widget.group.ownerUid == widget.currentUid;
    final metaByUid = {for (final m in widget.membershipList) m.uid: m};
    final moderatable = widget.liveMembers.where((m) => m.uid != widget.group.ownerUid).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. PENDING JOIN REQUESTS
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
                children: [
                  Text(
                    'PENDING JOIN REQUESTS',
                    style: GoogleFonts.jetBrainsMono(
                      color: colors.textMuted,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: widget.joinRequests.isNotEmpty
                          ? colors.secondary.withValues(alpha: 0.16)
                          : colors.recessed,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '${widget.joinRequests.length}',
                      style: GoogleFonts.jetBrainsMono(
                        color: widget.joinRequests.isNotEmpty ? colors.secondary : colors.textMuted,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (widget.joinRequests.isEmpty)
                Text(
                  'No pending join requests.',
                  style: GoogleFonts.plusJakartaSans(color: colors.textMuted, fontSize: 12.5),
                )
              else
                ...widget.joinRequests.map((req) {
                  return Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: colors.recessed,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: colors.surfaceBorder),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                req.displayName,
                                style: GoogleFonts.plusJakartaSans(
                                  color: colors.textPrimary,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                StudyGroup.trackDisplayLabel(req.trackTag),
                                style: GoogleFonts.jetBrainsMono(color: colors.primary, fontSize: 10.5),
                              ),
                            ],
                          ),
                        ),
                        OutlinedButton(
                          onPressed: () => widget.onRejectRequest(req),
                          child: const Text('Reject'),
                        ),
                        const SizedBox(width: 8),
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: colors.primary,
                            foregroundColor: colors.background,
                          ),
                          onPressed: () => widget.onAcceptRequest(req),
                          child: const Text('Accept'),
                        ),
                      ],
                    ),
                  );
                }),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 2. EDIT GROUP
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
                'EDIT GROUP',
                style: GoogleFonts.jetBrainsMono(
                  color: colors.textMuted,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.8,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _descCtrl,
                maxLines: 2,
                style: GoogleFonts.plusJakartaSans(color: colors.textPrimary, fontSize: 13),
                decoration: InputDecoration(
                  labelText: 'Description',
                  filled: true,
                  fillColor: colors.recessed,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _rulesCtrl,
                maxLines: 3,
                style: GoogleFonts.plusJakartaSans(color: colors.textPrimary, fontSize: 12.5),
                decoration: InputDecoration(
                  labelText: 'Group Rules (one per line)',
                  filled: true,
                  fillColor: colors.recessed,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<GroupVisibility>(
                      initialValue: _visibility,
                      dropdownColor: colors.surface,
                      decoration: InputDecoration(
                        labelText: 'Visibility',
                        filled: true,
                        fillColor: colors.recessed,
                      ),
                      items: const [
                        DropdownMenuItem(value: GroupVisibility.public, child: Text('Public')),
                        DropdownMenuItem(value: GroupVisibility.invite, child: Text('Invite Only')),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _visibility = v);
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButtonFormField<int>(
                      initialValue: [15, 30, 50].contains(_cap) ? _cap : 30,
                      dropdownColor: colors.surface,
                      decoration: InputDecoration(
                        labelText: 'Member Cap',
                        filled: true,
                        fillColor: colors.recessed,
                      ),
                      items: const [
                        DropdownMenuItem(value: 15, child: Text('15')),
                        DropdownMenuItem(value: 30, child: Text('30')),
                        DropdownMenuItem(value: 50, child: Text('50')),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _cap = v);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                children: [
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: colors.primary,
                      foregroundColor: colors.background,
                    ),
                    onPressed: _saving ? null : () => _save(),
                    icon: const Icon(Icons.save_outlined, size: 16),
                    label: Text(_saving ? 'Saving...' : 'Save Changes'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _saving ? null : () => _save(rotateCode: true),
                    icon: const Icon(Icons.refresh_rounded, size: 16),
                    label: const Text('Rotate Invite Code'),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 3. MEMBER MODERATION SHORTCUTS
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
                'MEMBER MODERATION',
                style: GoogleFonts.jetBrainsMono(
                  color: colors.textMuted,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.8,
                ),
              ),
              const SizedBox(height: 10),
              if (moderatable.isEmpty)
                Text(
                  'No other members to moderate.',
                  style: GoogleFonts.plusJakartaSans(color: colors.textMuted, fontSize: 12.5),
                )
              else
                ...moderatable.map((m) {
                  final role = metaByUid[m.uid]?.role ??
                      (widget.group.admins.contains(m.uid) ? GroupRole.admin : GroupRole.member);
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            m.n,
                            style: GoogleFonts.plusJakartaSans(
                              color: colors.textPrimary,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (isOwner)
                          TextButton(
                            onPressed: () {
                              SafeHaptics.selectionClick();
                              widget.onToggleAdmin(
                                m.uid,
                                role == GroupRole.admin ? GroupRole.member : GroupRole.admin,
                              );
                            },
                            child: Text(role == GroupRole.admin ? 'Demote' : 'Make Admin'),
                          ),
                        TextButton(
                          onPressed: () {
                            SafeHaptics.selectionClick();
                            widget.onRemoveMember(m.uid);
                          },
                          child: const Text('Remove', style: TextStyle(color: Colors.redAccent)),
                        ),
                      ],
                    ),
                  );
                }),
            ],
          ),
        ),
      ],
    );
  }
}
