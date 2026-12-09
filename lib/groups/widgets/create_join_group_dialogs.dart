import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/theme/app_colors.dart';
import '../../providers/user_profile_provider.dart';
import '../models/study_group_models.dart';
import '../providers/groups_providers.dart';

class CreateGroupDialog extends ConsumerStatefulWidget {
  const CreateGroupDialog({super.key});

  static Future<StudyGroup?> show(BuildContext context) {
    return showDialog<StudyGroup>(
      context: context,
      builder: (_) => const CreateGroupDialog(),
    );
  }

  @override
  ConsumerState<CreateGroupDialog> createState() => _CreateGroupDialogState();
}

class _CreateGroupDialogState extends ConsumerState<CreateGroupDialog> {
  final _nameCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  GroupVisibility _visibility = GroupVisibility.invite;
  int _cap = 30;
  String _trackTag = '';
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Please enter a group name.');
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final profile = ref.read(userProfileProvider);
      final group = await ref.read(groupsRepositoryProvider).createGroup(
            uid: profile.uid,
            displayName: profile.displayName,
            name: name,
            description: _descCtrl.text.trim(),
            visibility: _visibility,
            cap: _cap,
            trackTag: _trackTag,
            currentGroupIds: profile.groupIds,
          );
      ref.invalidate(myGroupsProvider);
      if (mounted) Navigator.pop(context, group);
    } catch (e) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _error = e.toString().replaceFirst('Bad state: ', '');
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return AlertDialog(
      backgroundColor: colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: colors.surfaceBorder),
      ),
      title: Text(
        'Create Study Group',
        style: GoogleFonts.plusJakartaSans(
          color: colors.textPrimary,
          fontSize: 17,
          fontWeight: FontWeight.w700,
        ),
      ),
      content: SizedBox(
        width: 400,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _nameCtrl,
                maxLength: 60,
                style: GoogleFonts.plusJakartaSans(color: colors.textPrimary),
                decoration: InputDecoration(
                  labelText: 'Group Name',
                  hintText: 'e.g. BUET EEE 23 Focus Room',
                  filled: true,
                  fillColor: colors.recessed,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _descCtrl,
                maxLength: 300,
                maxLines: 2,
                style: GoogleFonts.plusJakartaSans(color: colors.textPrimary, fontSize: 13),
                decoration: InputDecoration(
                  labelText: 'Description / Rules (optional)',
                  filled: true,
                  fillColor: colors.recessed,
                ),
              ),
              const SizedBox(height: 10),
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
                        DropdownMenuItem(
                          value: GroupVisibility.invite,
                          child: Text('Invite Only'),
                        ),
                        DropdownMenuItem(
                          value: GroupVisibility.public,
                          child: Text('Public'),
                        ),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _visibility = v);
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButtonFormField<int>(
                      initialValue: _cap,
                      dropdownColor: colors.surface,
                      decoration: InputDecoration(
                        labelText: 'Member Cap',
                        filled: true,
                        fillColor: colors.recessed,
                      ),
                      items: const [
                        DropdownMenuItem(value: 15, child: Text('15')),
                        DropdownMenuItem(value: 30, child: Text('30 (Default)')),
                        DropdownMenuItem(value: 50, child: Text('50 (Max)')),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _cap = v);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _trackTag,
                dropdownColor: colors.surface,
                decoration: InputDecoration(
                  labelText: 'Track Tag (optional)',
                  filled: true,
                  fillColor: colors.recessed,
                ),
                items: const [
                  DropdownMenuItem(value: '', child: Text('All Tracks')),
                  DropdownMenuItem(value: 'university', child: Text('University')),
                  DropdownMenuItem(value: 'college', child: Text('College / HSC')),
                  DropdownMenuItem(value: 'admission', child: Text('Admission')),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _trackTag = v);
                },
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(
                  _error!,
                  style: GoogleFonts.plusJakartaSans(color: AppColors.error, fontSize: 12),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.pop(context),
          child: Text('Cancel', style: GoogleFonts.plusJakartaSans(color: colors.textMuted)),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: colors.primary,
            foregroundColor: colors.background,
          ),
          onPressed: _submitting ? null : _submit,
          child: Text(_submitting ? 'Creating...' : 'Create Group'),
        ),
      ],
    );
  }
}

class JoinGroupByCodeDialog extends ConsumerStatefulWidget {
  const JoinGroupByCodeDialog({super.key});

  static Future<StudyGroup?> show(BuildContext context) {
    return showDialog<StudyGroup>(
      context: context,
      builder: (_) => const JoinGroupByCodeDialog(),
    );
  }

  @override
  ConsumerState<JoinGroupByCodeDialog> createState() => _JoinGroupByCodeDialogState();
}

class _JoinGroupByCodeDialogState extends ConsumerState<JoinGroupByCodeDialog> {
  final _codeCtrl = TextEditingController();
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _codeCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final code = _codeCtrl.text.trim().toUpperCase();
    if (code.length < 4) {
      setState(() => _error = 'Enter a valid invite code.');
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final profile = ref.read(userProfileProvider);
      final stats = await ref.read(personalStatsSummaryProvider.future);
      final group = await ref.read(groupsRepositoryProvider).joinByInviteCode(
            uid: profile.uid,
            displayName: profile.displayName,
            rawCode: code,
            currentGroupIds: profile.groupIds,
            statsSummary: stats,
          );
      ref.invalidate(myGroupsProvider);
      if (mounted) Navigator.pop(context, group);
    } catch (e) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _error = e.toString().replaceFirst('Bad state: ', '');
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return AlertDialog(
      backgroundColor: colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: colors.surfaceBorder),
      ),
      title: Text(
        'Join with Invite Code',
        style: GoogleFonts.plusJakartaSans(
          color: colors.textPrimary,
          fontSize: 17,
          fontWeight: FontWeight.w700,
        ),
      ),
      content: SizedBox(
        width: 340,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _codeCtrl,
              textCapitalization: TextCapitalization.characters,
              style: GoogleFonts.jetBrainsMono(
                color: colors.textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.5,
              ),
              decoration: InputDecoration(
                hintText: 'e.g. A7K9P2',
                filled: true,
                fillColor: colors.recessed,
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: GoogleFonts.plusJakartaSans(color: AppColors.error, fontSize: 12),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.pop(context),
          child: Text('Cancel', style: GoogleFonts.plusJakartaSans(color: colors.textMuted)),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: colors.secondary,
            foregroundColor: Colors.white,
          ),
          onPressed: _submitting ? null : _submit,
          child: Text(_submitting ? 'Joining...' : 'Join Group'),
        ),
      ],
    );
  }
}
