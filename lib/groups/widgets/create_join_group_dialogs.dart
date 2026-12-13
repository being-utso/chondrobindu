import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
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
      final resolvedUid = profile.uid.isNotEmpty
          ? profile.uid
          : (Firebase.apps.isNotEmpty ? (FirebaseAuth.instance.currentUser?.uid ?? '') : '');
      final group = await ref.read(groupsRepositoryProvider).createGroup(
            uid: resolvedUid,
            displayName: profile.displayName,
            name: name,
            description: _descCtrl.text.trim(),
            visibility: _visibility,
            cap: _cap,
            trackTag: _trackTag,
            currentGroupIds: profile.groupIds,
          );
      applyOptimisticGroupAdded(ref, group);
      ref.read(userProfileProvider.notifier).addGroupId(group.gid);
      ref.read(activeGroupIdProvider.notifier).state = group.gid;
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
                      isExpanded: true,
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
                      isExpanded: true,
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
  final String? initialCode;

  const JoinGroupByCodeDialog({super.key, this.initialCode});

  static Future<StudyGroup?> show(BuildContext context, {String? initialCode}) {
    return showDialog<StudyGroup>(
      context: context,
      builder: (_) => JoinGroupByCodeDialog(initialCode: initialCode),
    );
  }

  @override
  ConsumerState<JoinGroupByCodeDialog> createState() => _JoinGroupByCodeDialogState();
}

class _JoinGroupByCodeDialogState extends ConsumerState<JoinGroupByCodeDialog> {
  late final TextEditingController _codeCtrl;
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _codeCtrl = TextEditingController(text: widget.initialCode?.trim().toUpperCase() ?? '');
  }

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
      final resolvedUid = profile.uid.isNotEmpty
          ? profile.uid
          : (Firebase.apps.isNotEmpty ? (FirebaseAuth.instance.currentUser?.uid ?? '') : '');
      final stats = await ref.read(personalStatsSummaryProvider.future);
      final group = await ref.read(groupsRepositoryProvider).joinByInviteCode(
            uid: resolvedUid,
            displayName: profile.displayName,
            rawCode: code,
            userTrackTag: profile.streamTrackTag,
            currentGroupIds: profile.groupIds,
            statsSummary: stats,
          );
      applyOptimisticGroupAdded(ref, group);
      ref.read(userProfileProvider.notifier).addGroupId(group.gid);
      ref.read(activeGroupIdProvider.notifier).state = group.gid;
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

/// Dialog browsing public directory shard docs (`directory/groups_{track}_0`).
class DiscoverPublicGroupsDialog extends ConsumerStatefulWidget {
  const DiscoverPublicGroupsDialog({super.key});

  static Future<StudyGroup?> show(BuildContext context) {
    return showDialog<StudyGroup>(
      context: context,
      builder: (_) => const DiscoverPublicGroupsDialog(),
    );
  }

  @override
  ConsumerState<DiscoverPublicGroupsDialog> createState() =>
      _DiscoverPublicGroupsDialogState();
}

class _DiscoverPublicGroupsDialogState
    extends ConsumerState<DiscoverPublicGroupsDialog> {
  late Future<List<DirectoryGroupItem>> _future;
  bool _joining = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final profile = ref.read(userProfileProvider);
    final track = profile.isUniversityStudent ? 'university' : 'college';
    _future = ref.read(groupsRepositoryProvider).browsePublicDirectory(trackTag: track);
  }

  Future<void> _join(DirectoryGroupItem item) async {
    setState(() {
      _joining = true;
      _error = null;
    });
    try {
      final profile = ref.read(userProfileProvider);
      final resolvedUid = profile.uid.isNotEmpty
          ? profile.uid
          : (Firebase.apps.isNotEmpty ? (FirebaseAuth.instance.currentUser?.uid ?? '') : '');
      final stats = await ref.read(personalStatsSummaryProvider.future);
      final group = await ref.read(groupsRepositoryProvider).joinByGroupId(
            uid: resolvedUid,
            displayName: profile.displayName,
            gid: item.gid,
            userTrackTag: profile.streamTrackTag,
            currentGroupIds: profile.groupIds,
            statsSummary: stats,
          );
      applyOptimisticGroupAdded(ref, group);
      ref.read(userProfileProvider.notifier).addGroupId(group.gid);
      ref.read(activeGroupIdProvider.notifier).state = group.gid;
      if (mounted) Navigator.pop(context, group);
    } catch (e) {
      if (mounted) {
        setState(() {
          _joining = false;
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
        'Discover Public Study Rooms',
        style: GoogleFonts.plusJakartaSans(
          color: colors.textPrimary,
          fontSize: 16.5,
          fontWeight: FontWeight.w700,
        ),
      ),
      content: SizedBox(
        width: 440,
        height: 320,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(_error!, style: const TextStyle(color: AppColors.error, fontSize: 12)),
              ),
            Expanded(
              child: FutureBuilder<List<DirectoryGroupItem>>(
                future: _future,
                builder: (context, snap) {
                  if (snap.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final items = snap.data ?? const [];
                  if (items.isEmpty) {
                    return Center(
                      child: Text(
                        'No public study rooms listed yet.\nCreate one and set visibility to Public!',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.plusJakartaSans(color: colors.textMuted, fontSize: 13),
                      ),
                    );
                  }
                  return ListView.separated(
                    itemCount: items.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, idx) {
                      final item = items[idx];
                      return Container(
                        padding: const EdgeInsets.all(12),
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
                                    item.name,
                                    style: GoogleFonts.plusJakartaSans(
                                      color: colors.textPrimary,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13.5,
                                    ),
                                  ),
                                  if (item.description.isNotEmpty) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      item.description,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: GoogleFonts.plusJakartaSans(
                                        color: colors.textMuted,
                                        fontSize: 11.5,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: colors.primary,
                                foregroundColor: colors.background,
                              ),
                              onPressed: _joining ? null : () => _join(item),
                              child: const Text('Join'),
                            ),
                          ],
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text('Close', style: GoogleFonts.plusJakartaSans(color: colors.textMuted)),
        ),
      ],
    );
  }
}
