import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/constants/app_constants.dart';
import '../core/constants/group_constants.dart';
import '../core/theme/app_colors.dart';
import '../providers/analytics_provider.dart';
import '../providers/firestore_providers.dart';
import '../providers/nav_provider.dart';
import '../providers/performance_provider.dart';
import '../providers/syllabus_provider.dart';
import '../providers/theme_provider.dart';
import '../providers/user_profile_provider.dart';
import '../providers/user_provider.dart';
import '../services/archive_service.dart';
import '../services/auth_service.dart';
import '../services/journal_service.dart';
import '../services/pdf_report_service.dart';
import '../services/syllabus_factory.dart';
import '../services/timer_service.dart';
import '../services/soundscape_service.dart';
import '../services/tour_service.dart';
import 'admission_archive_screen.dart';
import 'archived_terms_screen.dart';
import 'auth_screen.dart';
import 'help_screen.dart';
import '../widgets/app_loading_screen.dart';
import '../widgets/app_preloader.dart';
import '../widgets/compact_loading_dialog.dart';
import 'package:chondrobindu/utils/safe_haptics.dart';

/// 3 Core Academic Pathways supported by Chondrobindu
enum AcademicTrack {
  university('University', Icons.account_balance_rounded),
  college('College / HSC', Icons.school_rounded),
  admission('Admission Prep', Icons.stars_rounded);

  final String label;
  final IconData icon;
  const AcademicTrack(this.label, this.icon);
}

/// Comprehensive Profile Screen for Chondrobindu engineering prep app.
class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  bool _isUploadingImage = false;

  // Text Controllers initialized with userProfileProvider data
  late final TextEditingController _fullNameController;
  late final TextEditingController _nicknameController;
  late final TextEditingController _usernameController;
  late final TextEditingController _emailController;
  late final TextEditingController _phoneController;
  late final TextEditingController _collegeController;
  late final TextEditingController _districtController;

  // Academic Track Selection
  AcademicTrack _selectedTrack = AcademicTrack.university;
  late final TextEditingController _universityController;
  late final TextEditingController _majorController;
  late final TextEditingController _targetCgpaController;
  DateTime? _termStartDate;
  String _degreeLevel = 'Undergraduate';
  String _selectedLevel = '1';
  String _selectedTerm = '1';
  double _dailyFocusGoal = 1.0;

  // Ambient Audio & Soundscape State
  String _selectedSoundscape = 'Rainfall';
  double _ambientVolume = 0.65;
  bool _isPreviewPlaying = false;

  // Dropdown Selections
  String _hscBatch = '2025';
  String _hscGroup = 'Science';
  String _primaryTarget = 'Engineering (BUET, CKRUET)';
  String? _secondaryTarget = 'None'; // Default initialized to 'None'

  // Options Lists
  final List<String> _batchOptions = ['2024', '2025', '2026', '2027', '2028', '2029'];
  List<String> get _groupOptions => GroupConstants.hscGroups;
  List<String> get _allTargetOptions => GroupConstants.getTargetsForGroup(_hscGroup);

  // Tap gesture recognizer for developer website link
  late final TapGestureRecognizer _developerTapRecognizer;

  User? get _currentUser {
    try {
      return FirebaseAuth.instance.currentUser;
    } catch (_) {
      return null;
    }
  }

  @override
  void initState() {
    super.initState();
    _developerTapRecognizer = TapGestureRecognizer()
      ..onTap = () {
        _safeLaunchUrl(context, 'https://being-utso.github.io/');
      };

    final profile = ref.read(userProfileProvider);
    final currentUser = _currentUser;
    final initialName = profile.fullName.isNotEmpty
        ? profile.fullName
        : (currentUser?.displayName ?? '');
    final initialEmail = profile.email.isNotEmpty
        ? profile.email
        : (currentUser?.email ?? '');

    _fullNameController = TextEditingController(text: initialName);
    _nicknameController = TextEditingController(
      text: profile.nickname.isNotEmpty
          ? profile.nickname
          : (initialName.isNotEmpty ? initialName.split(' ').first : ''),
    );
    _usernameController = TextEditingController(text: profile.username);
    _emailController = TextEditingController(text: initialEmail);
    _phoneController = TextEditingController(text: profile.phone);
    _collegeController = TextEditingController(text: profile.college);
    _districtController = TextEditingController(text: profile.district);

    if (profile.isUniversityStudent) {
      _selectedTrack = AcademicTrack.university;
    } else if (profile.primaryTarget == 'HSC Candidate / Board Exam') {
      _selectedTrack = AcademicTrack.college;
    } else {
      _selectedTrack = AcademicTrack.admission;
    }

    _universityController = TextEditingController(text: profile.universityName ?? '');
    _majorController = TextEditingController(text: profile.major ?? '');
    _targetCgpaController = TextEditingController(
      text: profile.targetGpa > 0 ? profile.targetGpa.toStringAsFixed(2) : '3.75',
    );
    _termStartDate = profile.termStartDate;
    _degreeLevel = (profile.degreeLevel == 'Postgraduate') ? 'Postgraduate' : 'Undergraduate';
    _selectedLevel = (profile.level != null && ['1', '2', '3', '4'].contains(profile.level))
        ? profile.level!
        : '1';
    _selectedTerm = (profile.term != null && ['1', '2'].contains(profile.term))
        ? profile.term!
        : '1';
    _dailyFocusGoal = profile.dailyFocusGoalHours > 0 ? profile.dailyFocusGoalHours : 1.0;

    _ambientVolume = SoundscapeService.instance.volume;
    final currentSoundTrack = SoundscapeService.toLabel(SoundscapeService.instance.currentTrack);
    _selectedSoundscape = currentSoundTrack != 'None' ? currentSoundTrack : 'Rainfall';
    _isPreviewPlaying = SoundscapeService.instance.isPlaying;

    _hscBatch = _batchOptions.contains(profile.hscBatch) ? profile.hscBatch : '2025';
    _hscGroup = _groupOptions.contains(profile.hscGroup) ? profile.hscGroup : 'Science';

    final target = profile.primaryTarget;
    if (_allTargetOptions.contains(target)) {
      _primaryTarget = target;
    } else {
      _primaryTarget = _allTargetOptions.firstWhere(
        (opt) => opt.toLowerCase().contains(target.toLowerCase()),
        orElse: () => _allTargetOptions.first,
      );
    }
    _secondaryTarget = profile.secondaryTarget;
  }

  @override
  void dispose() {
    _developerTapRecognizer.dispose();
    _fullNameController.dispose();
    _nicknameController.dispose();
    _usernameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _collegeController.dispose();
    _districtController.dispose();
    _universityController.dispose();
    _majorController.dispose();
    _targetCgpaController.dispose();
    super.dispose();
  }

  Future<void> _safeLaunchUrl(BuildContext context, String urlString) async {
    try {
      final uri = Uri.parse(urlString);
      if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
        if (!await launchUrl(uri, mode: LaunchMode.platformDefault)) {
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                backgroundColor: const Color(0xFFEF4444),
                behavior: SnackBarBehavior.floating,
                content: Text('Could not open link: $urlString'),
              ),
            );
          }
        }
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: const Color(0xFFEF4444),
            behavior: SnackBarBehavior.floating,
            content: Text('Error launching URL: $e'),
          ),
        );
      }
    }
  }

  void _onPrimaryTargetChanged(String? newTarget) {
    if (newTarget == null) return;
    setState(() {
      _primaryTarget = newTarget;
      // CRITICAL LOGIC: If secondary target matches new primary target, reset to 'None'
      if (_secondaryTarget != 'None' && _secondaryTarget == _primaryTarget) {
        _secondaryTarget = 'None';
      }
    });
  }

  Widget _buildAcademicTrackSelector(ChondrobinduThemeColors colors) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.surfaceBorder, width: 1.0),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.school_rounded, color: colors.primary, size: 20),
              const SizedBox(width: 8),
              Text(
                'Academic Track',
                style: GoogleFonts.plusJakartaSans(
                  color: colors.textPrimary,
                  fontSize: 14.5,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Select your primary academic pathway to personalize routines, metrics, and syllabus.',
            style: GoogleFonts.plusJakartaSans(
              color: colors.textMuted,
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, constraints) {
              final isNarrow = constraints.maxWidth < 520;
              final items = AcademicTrack.values.map((track) {
                final isSelected = _selectedTrack == track;
                final itemWidget = InkWell(
                  onTap: () {
                    SafeHaptics.selectionClick();
                    setState(() {
                      _selectedTrack = track;
                      if (track == AcademicTrack.college) {
                        _primaryTarget = 'HSC Candidate / Board Exam';
                      } else if (track == AcademicTrack.admission) {
                        if (_primaryTarget == 'HSC Candidate / Board Exam' || _primaryTarget == 'University Studies') {
                          _primaryTarget = 'Engineering (BUET, CKRUET)';
                        }
                      }
                    });
                  },
                  borderRadius: BorderRadius.circular(10),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                    decoration: BoxDecoration(
                      color: isSelected ? colors.primary.withValues(alpha: 0.15) : colors.recessed,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: isSelected ? colors.primary : colors.surfaceBorder,
                        width: isSelected ? 1.5 : 1.0,
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          track.icon,
                          size: 15,
                          color: isSelected ? colors.primary : colors.textMuted,
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            track.label,
                            overflow: TextOverflow.ellipsis,
                            maxLines: 1,
                            style: GoogleFonts.plusJakartaSans(
                              color: isSelected ? colors.textPrimary : colors.textMuted,
                              fontSize: 12.0,
                              fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );

                if (isNarrow) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8.0),
                    child: itemWidget,
                  );
                } else {
                  return Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4.0),
                      child: itemWidget,
                    ),
                  );
                }
              }).toList();

              return isNarrow
                  ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: items)
                  : Row(children: items);
            },
          ),
        ],
      ),
    );
  }

  Widget _buildAmbientAudioPreferencesCard(ChondrobinduThemeColors colors) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.surfaceBorder, width: 1.0),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Icon(Icons.graphic_eq_rounded, color: colors.secondary, size: 20),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'Ambient Audio & Soundscapes',
                        overflow: TextOverflow.ellipsis,
                        maxLines: 1,
                        style: GoogleFonts.plusJakartaSans(
                          color: colors.textPrimary,
                          fontSize: 14.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: _isPreviewPlaying ? 'Stop Audio' : 'Preview Soundscape',
                icon: Icon(
                  _isPreviewPlaying ? Icons.stop_circle_rounded : Icons.play_circle_fill_rounded,
                  color: _isPreviewPlaying ? const Color(0xFFEF4444) : colors.secondary,
                  size: 24,
                ),
                onPressed: () async {
                  SafeHaptics.selectionClick();
                  if (_isPreviewPlaying) {
                    await SoundscapeService.instance.stop();
                    setState(() => _isPreviewPlaying = false);
                  } else {
                    final track = SoundscapeService.fromLabel(_selectedSoundscape);
                    if (track != SoundscapeTrack.none) {
                      await SoundscapeService.instance.play(track);
                      setState(() => _isPreviewPlaying = true);
                    }
                  }
                },
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Background acoustic masking for focus timer sessions and deep work.',
            style: GoogleFonts.plusJakartaSans(
              color: colors.textMuted,
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: ['Rainfall', 'Heavy Rain', 'Brown Noise', 'Cafe Ambiance', 'Forest Birds', 'None'].map((label) {
              final isSelected = _selectedSoundscape == label;
              return InkWell(
                onTap: () async {
                  SafeHaptics.selectionClick();
                  setState(() => _selectedSoundscape = label);
                  if (_isPreviewPlaying) {
                    final track = SoundscapeService.fromLabel(label);
                    if (track == SoundscapeTrack.none) {
                      await SoundscapeService.instance.stop();
                      setState(() => _isPreviewPlaying = false);
                    } else {
                      await SoundscapeService.instance.play(track);
                    }
                  }
                },
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: isSelected ? colors.secondary : colors.recessed,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: isSelected ? colors.secondary : colors.surfaceBorder,
                    ),
                  ),
                  child: Text(
                    label,
                    style: GoogleFonts.plusJakartaSans(
                      color: isSelected ? const Color(0xFF171C24) : colors.textPrimary,
                      fontSize: 12,
                      fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Icon(Icons.volume_down_rounded, color: colors.textMuted, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    activeTrackColor: colors.secondary,
                    inactiveTrackColor: colors.surfaceBorder,
                    thumbColor: colors.secondary,
                    overlayColor: colors.secondary.withValues(alpha: 0.2),
                    trackHeight: 3.5,
                  ),
                  child: Slider(
                    value: _ambientVolume,
                    min: 0.0,
                    max: 1.0,
                    onChanged: (val) {
                      setState(() => _ambientVolume = val);
                      SoundscapeService.instance.setVolume(val);
                    },
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${(_ambientVolume * 100).round()}%',
                style: GoogleFonts.jetBrainsMono(
                  color: colors.textPrimary,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _pickTermStartDate(BuildContext context) async {
    SafeHaptics.lightImpact();
    final colors = AppColors.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final initial = _termStartDate ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
      builder: (ctx, child) {
        return Theme(
          data: Theme.of(ctx).copyWith(
            colorScheme: isDark
                ? ColorScheme.dark(
                    primary: colors.primary,
                    onPrimary: colors.background,
                    surface: colors.surface,
                    onSurface: colors.textPrimary,
                  )
                : ColorScheme.light(
                    primary: colors.primary,
                    onPrimary: Colors.white,
                    surface: colors.surface,
                    onSurface: colors.textPrimary,
                  ),
          ),
          child: child!,
        );
      },
    );
    if (picked != null) {
      setState(() => _termStartDate = picked);
    }
  }

  bool _isSavingProfile = false;

 Future<void> _saveProfile() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSavingProfile = true);

    try {
      final UserProfile previousProfile = ref.read(userProfileProvider);
      final Map<String, dynamic> previousSnapshot = previousProfile.toMap();

      final isUni = _selectedTrack == AcademicTrack.university;
      final double parsedTargetCgpa = (double.tryParse(_targetCgpaController.text.trim()) ?? 3.75).clamp(0.0, 4.0);
      final String primaryTargetToSave = isUni
          ? 'University Studies'
          : (_selectedTrack == AcademicTrack.college ? 'HSC Candidate / Board Exam' : _primaryTarget);

      final uid = _currentUser?.uid;
      
      // 1. WRITE SYLLABUS TO FIRESTORE FIRST (Only for non-university college/admission candidates)
      if (uid != null && !isUni) {
        final newSyllabus = SyllabusFactory.generateInitialSyllabus(primaryTargetToSave, _hscGroup);
        final firestore = FirebaseFirestore.instance;
        final subjectsData = newSyllabus.map((s) => s.toMap()).toList();
        
        await firestore
            .collection('users')
            .doc(uid)
            .collection('syllabus_state')
            .doc('active_syllabus')
            .set({
          'target': primaryTargetToSave,
          'subjects': subjectsData,
          'updatedAt': FieldValue.serverTimestamp(),
        });

        ref.invalidate(syllabusProvider);
        ref.read(admissionTargetProvider.notifier).state = primaryTargetToSave;
        ref.read(syllabusProvider.notifier).setSubjects(newSyllabus);
      }

      // 2. NOW UPDATE PROFILE
      await ref.read(userProfileProvider.notifier).updateProfile(
        fullName: _fullNameController.text.trim(),
        nickname: _nicknameController.text.trim(),
        username: _usernameController.text.trim(),
        email: _emailController.text.trim(),
        phone: _phoneController.text.trim(),
        college: isUni
            ? (_universityController.text.trim().isNotEmpty ? _universityController.text.trim() : 'University')
            : _collegeController.text.trim(),
        district: _districtController.text.trim(),
        hscBatch: isUni ? 'Varsity' : _hscBatch,
        hscGroup: isUni ? 'Science' : _hscGroup,
        primaryTarget: primaryTargetToSave,
        secondaryTarget: isUni ? 'None' : (_secondaryTarget ?? 'None'),
        isUniversityStudent: isUni,
        institutionType: isUni ? InstitutionType.university : InstitutionType.college,
        universityName: isUni ? _universityController.text.trim() : null,
        degreeLevel: isUni ? _degreeLevel : 'Undergraduate',
        major: isUni ? _majorController.text.trim() : null,
        level: isUni ? _selectedLevel : null,
        term: isUni ? _selectedTerm : null,
        targetGpa: isUni ? parsedTargetCgpa : 5.00,
        termStartDate: isUni ? _termStartDate : null,
        clearTermStartDate: !isUni || _termStartDate == null,
        dailyFocusGoalHours: _dailyFocusGoal,
      );

      // 3. UPDATE FOCUS GOAL & PROVIDERS
      await ref.read(userProfileProvider.notifier).updateDailyFocusGoal(_dailyFocusGoal);

      if (mounted) {
        final colors = AppColors.of(context);
        final messenger = ScaffoldMessenger.of(context);
        messenger.hideCurrentSnackBar();
        messenger.showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 5),
            backgroundColor: colors.surface,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: colors.surfaceBorder, width: 1),
            ),
            content: Row(
              children: [
                Icon(Icons.check_circle_rounded, color: colors.primary, size: 18),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Changes saved',
                    style: GoogleFonts.plusJakartaSans(
                      color: colors.textPrimary,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            action: SnackBarAction(
              label: 'UNDO',
              textColor: colors.secondary,
              onPressed: () => _revertProfileSnapshot(previousProfile, previousSnapshot),
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(backgroundColor: const Color(0xFFEF4444), content: Text('Failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isSavingProfile = false);
    }
  }

  Future<void> _revertProfileSnapshot(
    UserProfile previousProfile,
    Map<String, dynamic> previousSnapshot,
  ) async {
    try {
      // 1. Restore local UI controllers and track state immediately
      if (mounted) {
        setState(() {
          _fullNameController.text = previousProfile.fullName;
          _nicknameController.text = previousProfile.nickname;
          _usernameController.text = previousProfile.username;
          _emailController.text = previousProfile.email;
          _phoneController.text = previousProfile.phone;
          _collegeController.text = previousProfile.college;
          _districtController.text = previousProfile.district;
          _universityController.text = previousProfile.universityName ?? '';
          _majorController.text = previousProfile.major ?? '';
          _degreeLevel = (previousProfile.degreeLevel == 'Postgraduate') ? 'Postgraduate' : 'Undergraduate';
          _selectedLevel = (previousProfile.level != null && ['1', '2', '3', '4'].contains(previousProfile.level))
              ? previousProfile.level!
              : '1';
          _selectedTerm = (previousProfile.term != null && ['1', '2'].contains(previousProfile.term))
              ? previousProfile.term!
              : '1';
          _targetCgpaController.text = previousProfile.targetGpa > 0
              ? previousProfile.targetGpa.toStringAsFixed(2)
              : '3.75';
          _termStartDate = previousProfile.termStartDate;
          _dailyFocusGoal = previousProfile.dailyFocusGoalHours > 0 ? previousProfile.dailyFocusGoalHours : 1.0;

          if (previousProfile.isUniversityStudent) {
            _selectedTrack = AcademicTrack.university;
          } else if (previousProfile.primaryTarget == 'HSC Candidate / Board Exam') {
            _selectedTrack = AcademicTrack.college;
          } else {
            _selectedTrack = AcademicTrack.admission;
          }
          _hscBatch = _batchOptions.contains(previousProfile.hscBatch) ? previousProfile.hscBatch : '2025';
          _hscGroup = _groupOptions.contains(previousProfile.hscGroup) ? previousProfile.hscGroup : 'Science';
          _primaryTarget = previousProfile.primaryTarget;
          _secondaryTarget = previousProfile.secondaryTarget;
        });
      }

      // 2. Write previous snapshot back to Firestore users/{uid} & Riverpod state
      final uid = _currentUser?.uid;
      if (uid != null && uid.isNotEmpty) {
        await FirebaseFirestore.instance
            .collection('users')
            .doc(uid)
            .set(previousSnapshot, SetOptions(merge: true));
      }
      await ref.read(userProfileProvider.notifier).saveProfile(previousProfile, uid: uid);

      if (mounted) {
        final colors = AppColors.of(context);
        final messenger = ScaffoldMessenger.of(context);
        messenger.hideCurrentSnackBar();
        messenger.showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 3),
            backgroundColor: colors.surface,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: colors.surfaceBorder, width: 1),
            ),
            content: Text(
              'Changes reverted',
              style: GoogleFonts.plusJakartaSans(
                color: colors.textPrimary,
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(backgroundColor: const Color(0xFFEF4444), content: Text('Revert failed: $e')),
        );
      }
    }
  }
 
 
  Future<void> _pickAndUploadProfileImage() async {
    final picker = ImagePicker();
    try {
      final pickedFile = await picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 800,
        maxHeight: 800,
        imageQuality: 85,
      );

      if (pickedFile == null) return;

      setState(() => _isUploadingImage = true);

      final bytes = await pickedFile.readAsBytes();
      final ext = pickedFile.name.split('.').last.toLowerCase();
      final validExt = (ext == 'png' || ext == 'webp') ? ext : 'jpg';

      await ref.read(userProfileProvider.notifier).uploadProfileImageBytes(bytes, validExt);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: const Color(0xFF10B981),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            content: const Text(
              'Profile picture updated successfully!',
              style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: const Color(0xFFEF4444),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            content: Text(
              'Failed to upload image: $e',
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
            ),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isUploadingImage = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(userProfileProvider);

    if (!profile.isLoaded) {
      return const AppLoadingScreen(message: 'Loading profile settings...');
    }

    final colors = AppColors.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final themeMode = ref.watch(themeModeProvider);
    final totalFocusMinutes = ref.watch(totalFocusMinutesProvider);
    final currentStreak = ref.watch(currentStreakProvider);
    final completedExams = ref.watch(totalCompletedExamsCountProvider);
    final attendanceAsync = ref.watch(attendanceRecordsStreamProvider);

    final currentUser = _currentUser;
    final displayPhotoUrl = (profile.profileImageUrl != null && profile.profileImageUrl!.isNotEmpty)
        ? profile.profileImageUrl
        : currentUser?.photoURL;
    final bool hasProfileImage = displayPhotoUrl != null && displayPhotoUrl.isNotEmpty;

    final String resolvedName = _fullNameController.text.trim().isNotEmpty
        ? _fullNameController.text.trim()
        : (profile.fullName.isNotEmpty
            ? profile.fullName
            : (profile.displayName.isNotEmpty ? profile.displayName : 'Scholar'));
    final String resolvedEmail = _emailController.text.trim().isNotEmpty
        ? _emailController.text.trim()
        : (profile.email.isNotEmpty ? profile.email : (currentUser?.email ?? 'Not linked'));

    String attendanceStatText = '—';
    final attendanceRecords = attendanceAsync.valueOrNull;
    if (attendanceRecords != null && attendanceRecords.isNotEmpty) {
      final presentCount = attendanceRecords.where((r) => r.status.name.toLowerCase() == 'present').length;
      final pct = (presentCount / attendanceRecords.length) * 100.0;
      attendanceStatText = '${pct.toStringAsFixed(1)}%';
    }

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        backgroundColor: colors.surface,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_new_rounded, color: colors.textPrimary, size: 19),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'Profile & Preferences',
          style: GoogleFonts.plusJakartaSans(
            color: colors.textPrimary,
            fontSize: 17,
            fontWeight: FontWeight.w700,
          ),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: colors.surfaceBorder),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: TextButton.icon(
              onPressed: _isSavingProfile ? null : _saveProfile,
              style: TextButton.styleFrom(
                backgroundColor: colors.primary.withValues(alpha: 0.14),
                foregroundColor: colors.primary,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                  side: BorderSide(color: colors.primary.withValues(alpha: 0.35)),
                ),
              ),
              icon: _isSavingProfile
                  ? AppPreloader(size: 14, strokeWidth: 2, color: colors.primary)
                  : Icon(Icons.save_rounded, size: 16, color: colors.primary),
              label: Text(
                _isSavingProfile ? 'Saving...' : 'Save Changes',
                style: GoogleFonts.plusJakartaSans(
                  color: colors.primary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isDesktop = constraints.maxWidth >= 900;
            final horizontalPad = isDesktop ? 32.0 : 16.0;
            final verticalPad = isDesktop ? 28.0 : 16.0;

            return SingleChildScrollView(
              padding: EdgeInsets.symmetric(horizontal: horizontalPad, vertical: verticalPad),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1320),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (isDesktop)
                        _buildDesktopHeaderBanner(colors, isDark)
                      else
                        _buildMobileHeaderBanner(colors, isDark),
                      SizedBox(height: isDesktop ? 24 : 16),
                      if (isDesktop)
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              flex: 4,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  _buildIdentityHeroCard(
                                    colors: colors,
                                    isDark: isDark,
                                    resolvedName: resolvedName,
                                    resolvedEmail: resolvedEmail,
                                    displayPhotoUrl: displayPhotoUrl,
                                    hasProfileImage: hasProfileImage,
                                    totalFocusMinutes: totalFocusMinutes,
                                    attendanceStatText: attendanceStatText,
                                    currentStreak: currentStreak,
                                    completedExams: completedExams,
                                  ),
                                  const SizedBox(height: 20),
                                  _buildAcademicPassportCard(
                                    colors: colors,
                                    isDark: isDark,
                                    profile: profile,
                                  ),
                                  const SizedBox(height: 16),
                                  _buildSecuritySealNoteCard(colors, isDark),
                                ],
                              ),
                            ),
                            const SizedBox(width: 24),
                            Expanded(
                              flex: 8,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  _buildAppearanceThemeCard(colors, isDark, themeMode),
                                  const SizedBox(height: 20),
                                  _buildAcademicCalibrationsCard(colors, isDark, profile),
                                  const SizedBox(height: 20),
                                  _buildFocusAndSoundscapeCard(colors, isDark),
                                  const SizedBox(height: 20),
                                  _buildAccountSyncSecurityCard(colors, isDark, profile),
                                ],
                              ),
                            ),
                          ],
                        )
                      else
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _buildIdentityHeroCard(
                              colors: colors,
                              isDark: isDark,
                              resolvedName: resolvedName,
                              resolvedEmail: resolvedEmail,
                              displayPhotoUrl: displayPhotoUrl,
                              hasProfileImage: hasProfileImage,
                              totalFocusMinutes: totalFocusMinutes,
                              attendanceStatText: attendanceStatText,
                              currentStreak: currentStreak,
                              completedExams: completedExams,
                            ),
                            const SizedBox(height: 16),
                            _buildAcademicPassportCard(
                              colors: colors,
                              isDark: isDark,
                              profile: profile,
                            ),
                            const SizedBox(height: 20),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'SCHOLAR PREFERENCES',
                                  style: GoogleFonts.jetBrainsMono(
                                    color: colors.textMuted,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 1.0,
                                  ),
                                ),
                                Text(
                                  _selectedTrack == AcademicTrack.university
                                      ? 'L$_selectedLevel • T$_selectedTerm'
                                      : 'HSC $_hscBatch',
                                  style: GoogleFonts.jetBrainsMono(
                                    color: colors.textMuted,
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            _buildAppearanceThemeCard(colors, isDark, themeMode),
                            const SizedBox(height: 16),
                            _buildAcademicCalibrationsCard(colors, isDark, profile),
                            const SizedBox(height: 16),
                            _buildFocusAndSoundscapeCard(colors, isDark),
                            const SizedBox(height: 16),
                            _buildAccountSyncSecurityCard(colors, isDark, profile),
                            const SizedBox(height: 16),
                            _buildSecuritySealNoteCard(colors, isDark),
                          ],
                        ),
                      const SizedBox(height: 40),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildDesktopHeaderBanner(ChondrobinduThemeColors colors, bool isDark) {
    final emerald = isDark ? const Color(0xFF4ADE80) : const Color(0xFF3B7A57);
    final termBadge = _selectedTrack == AcademicTrack.university
        ? 'L$_selectedLevel • T$_selectedTerm'
        : (_selectedTrack == AcademicTrack.college ? 'HSC $_hscBatch' : 'ADMISSION $_hscBatch');

    return Container(
      padding: const EdgeInsets.only(bottom: 18),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: colors.surfaceBorder, width: 1)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    Text(
                      'CHON-SETTINGS // ATELIER PREFERENCES & SCHOLAR IDENTITY',
                      style: GoogleFonts.jetBrainsMono(
                        color: colors.textMuted,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.7,
                      ),
                    ),
                    Text(
                      '•',
                      style: GoogleFonts.jetBrainsMono(
                        color: colors.textMuted.withValues(alpha: 0.5),
                        fontSize: 11,
                      ),
                    ),
                    Text(
                      termBadge,
                      style: GoogleFonts.jetBrainsMono(
                        color: colors.primary,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'Profile & Preferences',
                  style: GoogleFonts.plusJakartaSans(
                    color: colors.textPrimary,
                    fontSize: 30,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.6,
                    height: 1.15,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Manage scholar credentials, term calibrations, focus rhythms, and workspace aesthetics tailored for deep inquiries.',
                  style: GoogleFonts.plusJakartaSans(
                    color: colors.textMuted,
                    fontSize: 14,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 16),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: colors.surfaceBorder, width: 1),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(color: emerald, shape: BoxShape.circle),
                ),
                const SizedBox(width: 8),
                Text(
                  'Cloud Synced — Active',
                  style: GoogleFonts.jetBrainsMono(
                    color: colors.textPrimary,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 6),
                Icon(Icons.verified_rounded, color: emerald, size: 15),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMobileHeaderBanner(ChondrobinduThemeColors colors, bool isDark) {
    final emerald = isDark ? const Color(0xFF4ADE80) : const Color(0xFF3B7A57);
    final termBadge = _selectedTrack == AcademicTrack.university
        ? 'L$_selectedLevel T$_selectedTerm • SCHOLAR PASSPORT'
        : 'HSC $_hscBatch • SCHOLAR PASSPORT';

    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                termBadge,
                style: GoogleFonts.jetBrainsMono(
                  color: colors.textMuted,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.6,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Academic Profile',
                style: GoogleFonts.plusJakartaSans(
                  color: colors.textPrimary,
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.4,
                ),
              ),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: colors.surfaceBorder, width: 1),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(color: emerald, shape: BoxShape.circle),
              ),
              const SizedBox(width: 6),
              Text(
                'Cloud Synced',
                style: GoogleFonts.jetBrainsMono(
                  color: colors.textPrimary,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildIdentityHeroCard({
    required ChondrobinduThemeColors colors,
    required bool isDark,
    required String resolvedName,
    required String resolvedEmail,
    required String? displayPhotoUrl,
    required bool hasProfileImage,
    required int totalFocusMinutes,
    required String attendanceStatText,
    required int currentStreak,
    required int completedExams,
  }) {
    final innerBg = isDark ? const Color(0xFF171C24) : colors.recessed;
    final emerald = isDark ? const Color(0xFF4ADE80) : const Color(0xFF3B7A57);
    final isUni = _selectedTrack == AcademicTrack.university;

    final String focusHoursText = totalFocusMinutes >= 60
        ? '${(totalFocusMinutes / 60).toStringAsFixed(1)}h'
        : '${totalFocusMinutes}m';

    final String bioLine;
    if (isUni) {
      final dept = _majorController.text.trim();
      final uni = _universityController.text.trim();
      final programLabel = dept.isNotEmpty ? '$dept $_degreeLevel' : _degreeLevel;
      if (uni.isNotEmpty) {
        bioLine = '$programLabel • $uni (Level $_selectedLevel - Term $_selectedTerm)';
      } else {
        bioLine = '$programLabel • Level $_selectedLevel - Term $_selectedTerm';
      }
    } else {
      final col = _collegeController.text.trim();
      bioLine = col.isNotEmpty
          ? '$_hscGroup Candidate • $col (HSC $_hscBatch)'
          : '$_hscGroup Candidate (HSC $_hscBatch)';
    }

    return Container(
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.surfaceBorder, width: 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 76,
            child: Container(
              decoration: BoxDecoration(
                color: innerBg,
                border: Border(bottom: BorderSide(color: colors.surfaceBorder, width: 1)),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 28, 20, 20),
            child: Column(
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      width: 92,
                      height: 92,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: colors.surface,
                        border: Border.all(color: colors.surfaceBorder, width: 2.5),
                      ),
                      child: ClipOval(
                        child: _isUploadingImage
                            ? Center(child: AppPreloader(size: 28, color: colors.primary))
                            : hasProfileImage
                                ? Image.network(
                                    displayPhotoUrl!,
                                    fit: BoxFit.cover,
                                    errorBuilder: (ctx, err, st) => Center(
                                      child: Text(
                                        resolvedName.isNotEmpty ? resolvedName[0].toUpperCase() : 'S',
                                        style: GoogleFonts.plusJakartaSans(
                                          color: colors.primary,
                                          fontSize: 32,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  )
                                : Center(
                                    child: Text(
                                      resolvedName.isNotEmpty ? resolvedName[0].toUpperCase() : 'S',
                                      style: GoogleFonts.plusJakartaSans(
                                        color: colors.primary,
                                        fontSize: 32,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                      ),
                    ),
                    Positioned(
                      bottom: 0,
                      right: 0,
                      child: InkWell(
                        onTap: _isUploadingImage ? null : _pickAndUploadProfileImage,
                        borderRadius: BorderRadius.circular(16),
                        child: Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            color: colors.primary,
                            shape: BoxShape.circle,
                            border: Border.all(color: colors.surface, width: 2),
                          ),
                          child: Icon(
                            Icons.photo_camera_rounded,
                            size: 15,
                            color: isDark ? const Color(0xFF171C24) : const Color(0xFFF7F5F0),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  resolvedName,
                  textAlign: TextAlign.center,
                  style: GoogleFonts.plusJakartaSans(
                    color: colors.textPrimary,
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: innerBg,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: colors.surfaceBorder, width: 1),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          resolvedEmail,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.jetBrainsMono(
                            color: colors.textPrimary,
                            fontSize: 11,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Icon(Icons.check_circle_rounded, color: emerald, size: 13),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  bioLine,
                  textAlign: TextAlign.center,
                  style: GoogleFonts.plusJakartaSans(
                    color: colors.textMuted,
                    fontSize: 12.5,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 18),
                Container(
                  padding: const EdgeInsets.only(top: 16),
                  decoration: BoxDecoration(
                    border: Border(top: BorderSide(color: colors.surfaceBorder, width: 1)),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: _buildHeroStatCell(
                          value: focusHoursText,
                          label: 'Focus Logged',
                          valueColor: colors.textPrimary,
                          colors: colors,
                        ),
                      ),
                      Container(width: 1, height: 28, color: colors.surfaceBorder),
                      Expanded(
                        child: isUni
                            ? _buildHeroStatCell(
                                value: attendanceStatText,
                                label: 'Attendance',
                                valueColor: colors.textPrimary,
                                colors: colors,
                              )
                            : _buildHeroStatCell(
                                value: '${currentStreak}d',
                                label: 'Study Streak',
                                valueColor: colors.textPrimary,
                                colors: colors,
                              ),
                      ),
                      Container(width: 1, height: 28, color: colors.surfaceBorder),
                      Expanded(
                        child: isUni
                            ? _buildHeroStatCell(
                                value: _targetCgpaController.text.trim().isNotEmpty
                                    ? _targetCgpaController.text.trim()
                                    : '3.75',
                                label: 'Target CGPA',
                                valueColor: colors.secondary,
                                colors: colors,
                              )
                            : _buildHeroStatCell(
                                value: '$completedExams',
                                label: 'Exams Logged',
                                valueColor: colors.secondary,
                                colors: colors,
                              ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeroStatCell({
    required String value,
    required String label,
    required Color valueColor,
    required ChondrobinduThemeColors colors,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: GoogleFonts.jetBrainsMono(
            color: valueColor,
            fontSize: 17,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: GoogleFonts.jetBrainsMono(
            color: colors.textMuted,
            fontSize: 10.5,
          ),
        ),
      ],
    );
  }

  Widget _buildAcademicPassportCard({
    required ChondrobinduThemeColors colors,
    required bool isDark,
    required UserProfile profile,
  }) {
    final innerBg = isDark ? const Color(0xFF171C24) : colors.recessed;
    final isUni = _selectedTrack == AcademicTrack.university;
    final trackBadge = isUni
        ? 'UNIVERSITY TRACK'
        : (_selectedTrack == AcademicTrack.college ? 'COLLEGE / HSC' : 'ADMISSION PREP');

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.surfaceBorder, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.badge_outlined, size: 18, color: colors.primary),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'ACADEMIC PASSPORT',
                        overflow: TextOverflow.ellipsis,
                        maxLines: 1,
                        style: GoogleFonts.jetBrainsMono(
                          color: colors.textPrimary,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(
                  color: innerBg,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: colors.surfaceBorder, width: 1),
                ),
                child: Text(
                  trackBadge,
                  style: GoogleFonts.jetBrainsMono(
                    color: colors.primary,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.4,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: innerBg,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: colors.surfaceBorder, width: 1),
            ),
            child: isUni
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildPassportCell(
                        label: 'INSTITUTION',
                        value: _universityController.text.trim().isNotEmpty
                            ? _universityController.text.trim()
                            : 'Not configured',
                        colors: colors,
                      ),
                      const SizedBox(height: 10),
                      Divider(color: colors.surfaceBorder, height: 1),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: _buildPassportCell(
                              label: 'DEPARTMENT / MAJOR',
                              value: _majorController.text.trim().isNotEmpty
                                  ? _majorController.text.trim()
                                  : 'Not set',
                              colors: colors,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _buildPassportCell(
                              label: 'CURRENT TERM',
                              value: 'L$_selectedLevel • T$_selectedTerm',
                              colors: colors,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Divider(color: colors.surfaceBorder, height: 1),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: _buildPassportCell(
                              label: 'USERNAME',
                              value: _usernameController.text.trim().isNotEmpty
                                  ? '@${_usernameController.text.trim()}'
                                  : '@scholar',
                              colors: colors,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _buildPassportCell(
                              label: 'TERM START',
                              value: _termStartDate != null
                                  ? DateFormat('dd MMM yyyy').format(_termStartDate!)
                                  : 'Not set',
                              colors: colors,
                            ),
                          ),
                        ],
                      ),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildPassportCell(
                        label: 'COLLEGE / INSTITUTION',
                        value: _collegeController.text.trim().isNotEmpty
                            ? _collegeController.text.trim()
                            : 'Not configured',
                        colors: colors,
                      ),
                      const SizedBox(height: 10),
                      Divider(color: colors.surfaceBorder, height: 1),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: _buildPassportCell(
                              label: 'HSC BATCH',
                              value: 'Batch $_hscBatch',
                              colors: colors,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _buildPassportCell(
                              label: 'HSC GROUP',
                              value: _hscGroup,
                              colors: colors,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Divider(color: colors.surfaceBorder, height: 1),
                      const SizedBox(height: 10),
                      if (_selectedTrack == AcademicTrack.admission)
                        _buildPassportCell(
                          label: 'PRIMARY ADMISSION TARGET',
                          value: _primaryTarget,
                          colors: colors,
                        )
                      else
                        _buildPassportCell(
                          label: 'HOME DISTRICT',
                          value: _districtController.text.trim().isNotEmpty
                              ? _districtController.text.trim()
                              : 'Not set',
                          colors: colors,
                        ),
                    ],
                  ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 40,
            child: ElevatedButton.icon(
              onPressed: () => _showEditProfileDialog(context, profile, colors),
              style: ElevatedButton.styleFrom(
                backgroundColor: isDark ? const Color(0xFF2E3846) : colors.primary,
                foregroundColor: isDark ? colors.textPrimary : const Color(0xFFF7F5F0),
                elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              icon: Icon(
                Icons.edit_note_rounded,
                size: 18,
                color: isDark ? colors.primary : const Color(0xFFF7F5F0),
              ),
              label: Text(
                'Edit Academic Profile',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 40,
            child: OutlinedButton.icon(
              onPressed: () => _exportPdfReport(context, ref),
              style: OutlinedButton.styleFrom(
                backgroundColor: innerBg,
                foregroundColor: colors.textMuted,
                side: BorderSide(color: colors.surfaceBorder, width: 1),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              icon: Icon(Icons.download_rounded, size: 17, color: colors.primary),
              label: Text(
                'Export Progress Report (.PDF)',
                style: GoogleFonts.plusJakartaSans(
                  color: colors.textPrimary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
          if (isUni) ...[
            const SizedBox(height: 8),
            SizedBox(
              height: 40,
              child: OutlinedButton.icon(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const ArchivedTermsScreen()),
                ),
                style: OutlinedButton.styleFrom(
                  backgroundColor: innerBg,
                  foregroundColor: colors.textPrimary,
                  side: BorderSide(color: colors.surfaceBorder, width: 1),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                icon: Icon(Icons.inventory_2_outlined, size: 17, color: colors.secondary),
                label: Text(
                  'Archived Semesters',
                  style: GoogleFonts.plusJakartaSans(
                    color: colors.textPrimary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
          ] else if (_selectedTrack == AcademicTrack.admission) ...[
            const SizedBox(height: 8),
            SizedBox(
              height: 40,
              child: OutlinedButton.icon(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const AdmissionArchiveScreen()),
                ),
                style: OutlinedButton.styleFrom(
                  backgroundColor: innerBg,
                  foregroundColor: colors.textPrimary,
                  side: BorderSide(color: colors.surfaceBorder, width: 1),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                icon: Icon(Icons.archive_outlined, size: 17, color: colors.secondary),
                label: Text(
                  'Admission Archive',
                  style: GoogleFonts.plusJakartaSans(
                    color: colors.textPrimary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPassportCell({
    required String label,
    required String value,
    required ChondrobinduThemeColors colors,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: GoogleFonts.jetBrainsMono(
            color: colors.textMuted,
            fontSize: 9.5,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.7,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          value,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: GoogleFonts.jetBrainsMono(
            color: colors.textPrimary,
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }

  Widget _buildSecuritySealNoteCard(ChondrobinduThemeColors colors, bool isDark) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.surfaceBorder, width: 1),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: colors.secondary.withValues(alpha: 0.16),
              shape: BoxShape.circle,
              border: Border.all(color: colors.secondary.withValues(alpha: 0.35)),
            ),
            child: Icon(Icons.verified_user_outlined, color: colors.secondary, size: 19),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Credentials and academic telemetry are synchronized securely with Firebase Cloud Firestore.',
              style: GoogleFonts.plusJakartaSans(
                color: colors.textMuted,
                fontSize: 12,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAppearanceThemeCard(
    ChondrobinduThemeColors colors,
    bool isDark,
    ThemeMode activeMode,
  ) {
    final innerBg = isDark ? const Color(0xFF171C24) : colors.recessed;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.surfaceBorder, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.palette_outlined, color: colors.primary, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Appearance & Visual Theme',
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                  style: GoogleFonts.plusJakartaSans(
                    color: colors.textPrimary,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Select your preferred visual atmosphere. Custom formulated for low eye-strain studying during extended focus sessions.',
            style: GoogleFonts.plusJakartaSans(
              color: colors.textMuted,
              fontSize: 12.5,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, constraints) {
              final isCompact = constraints.maxWidth < 480;
              final tiles = [
                _buildThemeOptionCard(
                  title: 'Lime Wash',
                  subtitle: 'Light • Natural plaster & indigo ink',
                  icon: Icons.wb_sunny_rounded,
                  iconColor: const Color(0xFFC88256),
                  isSelected: activeMode == ThemeMode.light,
                  colors: colors,
                  innerBg: innerBg,
                  previewBuilder: () => Container(
                    height: 54,
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEDEAE0),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: const Color(0xFFDCD7C8)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Container(
                          height: 7,
                          width: 44,
                          decoration: BoxDecoration(
                            color: const Color(0xFF2F4A6D),
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                        Row(
                          children: [
                            Container(
                              width: 10,
                              height: 10,
                              decoration: const BoxDecoration(
                                color: Color(0xFFA5673F),
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              height: 5,
                              width: 52,
                              decoration: BoxDecoration(
                                color: const Color(0xFF1F2A3A).withValues(alpha: 0.35),
                                borderRadius: BorderRadius.circular(4),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  onTap: () {
                    SafeHaptics.selectionClick();
                    ref.read(themeModeProvider.notifier).setThemeMode(ThemeMode.light);
                  },
                ),
                _buildThemeOptionCard(
                  title: 'Indigo Slate',
                  subtitle: 'Dark • Deep nocturne contrast',
                  icon: Icons.nightlight_round,
                  iconColor: const Color(0xFF8FA8C8),
                  isSelected: activeMode == ThemeMode.dark,
                  colors: colors,
                  innerBg: innerBg,
                  previewBuilder: () => Container(
                    height: 54,
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF171C24),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: const Color(0xFF2E3846)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Container(
                          height: 7,
                          width: 44,
                          decoration: BoxDecoration(
                            color: const Color(0xFF8FA8C8),
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                        Row(
                          children: [
                            Container(
                              width: 10,
                              height: 10,
                              decoration: const BoxDecoration(
                                color: Color(0xFFC88256),
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              height: 5,
                              width: 52,
                              decoration: BoxDecoration(
                                color: const Color(0xFFEDEAE0).withValues(alpha: 0.3),
                                borderRadius: BorderRadius.circular(4),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  onTap: () {
                    SafeHaptics.selectionClick();
                    ref.read(themeModeProvider.notifier).setThemeMode(ThemeMode.dark);
                  },
                ),
                _buildThemeOptionCard(
                  title: 'System Auto',
                  subtitle: 'Synchronized with OS solar cycle',
                  icon: Icons.settings_suggest_rounded,
                  iconColor: colors.textMuted,
                  isSelected: activeMode == ThemeMode.system,
                  colors: colors,
                  innerBg: innerBg,
                  previewBuilder: () => Container(
                    height: 54,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: colors.surfaceBorder),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Row(
                      children: [
                        Expanded(
                          child: Container(
                            color: const Color(0xFFEDEAE0),
                            padding: const EdgeInsets.all(6),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Container(
                                  height: 6,
                                  width: 22,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF2F4A6D),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                ),
                                Container(
                                  height: 5,
                                  width: 28,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF1F2A3A).withValues(alpha: 0.35),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        Expanded(
                          child: Container(
                            color: const Color(0xFF171C24),
                            padding: const EdgeInsets.all(6),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Container(
                                  height: 6,
                                  width: 22,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF8FA8C8),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                ),
                                Container(
                                  height: 5,
                                  width: 28,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFEDEAE0).withValues(alpha: 0.3),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  onTap: () {
                    SafeHaptics.selectionClick();
                    ref.read(themeModeProvider.notifier).setThemeMode(ThemeMode.system);
                  },
                ),
              ];

              if (isCompact) {
                return Column(
                  children: [
                    tiles[0],
                    const SizedBox(height: 10),
                    tiles[1],
                    const SizedBox(height: 10),
                    tiles[2],
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: tiles[0]),
                  const SizedBox(width: 12),
                  Expanded(child: tiles[1]),
                  const SizedBox(width: 12),
                  Expanded(child: tiles[2]),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildThemeOptionCard({
    required String title,
    required String subtitle,
    required IconData icon,
    required Color iconColor,
    required bool isSelected,
    required ChondrobinduThemeColors colors,
    required Color innerBg,
    required Widget Function() previewBuilder,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: innerBg,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isSelected ? colors.primary : colors.surfaceBorder,
            width: isSelected ? 1.8 : 1.0,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(icon, size: 15, color: iconColor),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.plusJakartaSans(
                            color: colors.textPrimary,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  width: 16,
                  height: 16,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isSelected ? colors.primary : colors.surface,
                    border: Border.all(
                      color: isSelected ? colors.primary : colors.surfaceBorder,
                    ),
                  ),
                  child: isSelected
                      ? Center(
                          child: Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: colors.background,
                            ),
                          ),
                        )
                      : null,
                ),
              ],
            ),
            const SizedBox(height: 10),
            previewBuilder(),
            const SizedBox(height: 8),
            Text(
              subtitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.jetBrainsMono(
                color: isSelected ? colors.primary : colors.textMuted,
                fontSize: 10.5,
                fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAcademicCalibrationsCard(
    ChondrobinduThemeColors colors,
    bool isDark,
    UserProfile profile,
  ) {
    final innerBg = isDark ? const Color(0xFF171C24) : colors.recessed;
    final isUni = _selectedTrack == AcademicTrack.university;

    final double targetCgpaVal =
        (double.tryParse(_targetCgpaController.text.trim()) ?? 3.75).clamp(2.0, 4.0);
    final String tierLabel = targetCgpaVal >= 3.75
        ? "DEAN'S LIST"
        : (targetCgpaVal >= 3.50 ? 'FIRST CLASS' : 'GOOD STANDING');

    int elapsedWeeks = 0;
    double progressPct = 0.0;
    if (_termStartDate != null) {
      final days = DateTime.now().difference(_termStartDate!).inDays;
      elapsedWeeks = (days / 7).floor().clamp(0, 14);
      progressPct = (days / (14 * 7)).clamp(0.0, 1.0);
    }

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.surfaceBorder, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.architecture_rounded, color: colors.primary, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Academic Calibrations & Grading Matrix',
                  style: GoogleFonts.plusJakartaSans(
                    color: colors.textPrimary,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Configure your academic track, evaluation formula, and term milestones.',
            style: GoogleFonts.plusJakartaSans(
              color: colors.textMuted,
              fontSize: 12.5,
            ),
          ),
          const SizedBox(height: 14),
          // Academic Track Switcher Bar
          _buildAcademicTrackSelector(colors),
          const SizedBox(height: 14),
          if (isUni) ...[
            // Target CGPA Calibration Box
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: innerBg,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: colors.surfaceBorder, width: 1),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Target CGPA',
                              style: GoogleFonts.plusJakartaSans(
                                color: colors.textPrimary,
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Threshold for term honors & GPA forecasting (4.00 Scale)',
                              style: GoogleFonts.plusJakartaSans(
                                color: colors.textMuted,
                                fontSize: 11.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: colors.surface,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: colors.surfaceBorder),
                            ),
                            child: Text(
                              targetCgpaVal.toStringAsFixed(2),
                              style: GoogleFonts.jetBrainsMono(
                                color: colors.textPrimary,
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                            decoration: BoxDecoration(
                              color: colors.secondary.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: colors.secondary.withValues(alpha: 0.4)),
                            ),
                            child: Text(
                              tierLabel,
                              style: GoogleFonts.jetBrainsMono(
                                color: colors.secondary,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SliderTheme(
                    data: SliderThemeData(
                      activeTrackColor: colors.primary,
                      inactiveTrackColor: colors.surfaceBorder,
                      thumbColor: colors.primary,
                      overlayColor: colors.primary.withValues(alpha: 0.15),
                    ),
                    child: Slider(
                      value: targetCgpaVal,
                      min: 2.00,
                      max: 4.00,
                      divisions: 40,
                      onChanged: (val) {
                        setState(() {
                          _targetCgpaController.text = val.toStringAsFixed(2);
                        });
                      },
                    ),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(child: Text('Pass (2.00)', overflow: TextOverflow.ellipsis, style: GoogleFonts.jetBrainsMono(color: colors.textMuted, fontSize: 10))),
                      Flexible(child: Text('Good (3.00)', overflow: TextOverflow.ellipsis, style: GoogleFonts.jetBrainsMono(color: colors.textMuted, fontSize: 10))),
                      Flexible(
                        child: Text(
                          'Target (${targetCgpaVal.toStringAsFixed(2)})',
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.jetBrainsMono(color: colors.primary, fontSize: 10, fontWeight: FontWeight.w600),
                        ),
                      ),
                      Flexible(child: Text('Max (4.00)', overflow: TextOverflow.ellipsis, style: GoogleFonts.jetBrainsMono(color: colors.textMuted, fontSize: 10))),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            // Term Velocity & Milestones
            Text(
              'CURRENT TERM VELOCITY & MILESTONES',
              style: GoogleFonts.jetBrainsMono(
                color: colors.textMuted,
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.7,
              ),
            ),
            const SizedBox(height: 8),
            LayoutBuilder(
              builder: (context, constraints) {
                final isNarrow = constraints.maxWidth < 500;
                final startPickerCard = InkWell(
                  onTap: () => _pickTermStartDate(context),
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: innerBg,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: colors.surfaceBorder),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.calendar_today_rounded, color: colors.primary, size: 18),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Term Start Date',
                                style: GoogleFonts.jetBrainsMono(
                                  color: colors.textMuted,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                _termStartDate != null
                                    ? DateFormat('dd MMM yyyy').format(_termStartDate!)
                                    : 'Tap to set start date',
                                style: GoogleFonts.jetBrainsMono(
                                  color: colors.textPrimary,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(Icons.edit_calendar_rounded, color: colors.textMuted, size: 16),
                      ],
                    ),
                  ),
                );

                final archiveCard = InkWell(
                  onTap: () => _showArchiveTermModal(context, profile),
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: innerBg,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: colors.surfaceBorder),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.archive_outlined, color: colors.secondary, size: 18),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'SEMESTER LIFECYCLE',
                                style: GoogleFonts.jetBrainsMono(
                                  color: colors.textMuted,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Archive Current Term',
                                style: GoogleFonts.jetBrainsMono(
                                  color: colors.textPrimary,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(Icons.chevron_right_rounded, color: colors.textMuted, size: 18),
                      ],
                    ),
                  ),
                );

                if (isNarrow) {
                  return Column(
                    children: [
                      startPickerCard,
                      const SizedBox(height: 10),
                      archiveCard,
                    ],
                  );
                }
                return Row(
                  children: [
                    Expanded(child: startPickerCard),
                    const SizedBox(width: 12),
                    Expanded(child: archiveCard),
                  ],
                );
              },
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    _termStartDate != null
                        ? 'Term Progression: Week ${elapsedWeeks.toString().padLeft(2, '0')} of 14'
                        : 'Term Progression: Not configured',
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.jetBrainsMono(
                      color: colors.textPrimary,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${(progressPct * 100).round()}% Completed',
                  style: GoogleFonts.jetBrainsMono(
                    color: colors.secondary,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: progressPct,
                minHeight: 8,
                backgroundColor: innerBg,
                valueColor: AlwaysStoppedAnimation<Color>(colors.primary),
              ),
            ),
          ] else ...[
            // College / HSC or Admission Prep Track Fields
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: innerBg,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: colors.surfaceBorder, width: 1),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        _selectedTrack == AcademicTrack.admission
                            ? 'Admission Target Goals'
                            : 'College / HSC Configuration',
                        style: GoogleFonts.plusJakartaSans(
                          color: colors.textPrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: colors.primary.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: colors.primary.withValues(alpha: 0.35)),
                        ),
                        child: Text(
                          '5.00 Scale (HSC)',
                          style: GoogleFonts.jetBrainsMono(
                            color: colors.primary,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _buildInlineInputField(
                    label: 'College / Institution',
                    controller: _collegeController,
                    colors: colors,
                    surfaceColor: colors.surface,
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _buildInlineDropdownField(
                          label: 'HSC Batch',
                          value: _hscBatch,
                          items: _batchOptions,
                          colors: colors,
                          surfaceColor: colors.surface,
                          onChanged: (v) {
                            if (v != null) setState(() => _hscBatch = v);
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _buildInlineDropdownField(
                          label: 'HSC Group',
                          value: _hscGroup,
                          items: _groupOptions,
                          colors: colors,
                          surfaceColor: colors.surface,
                          onChanged: (v) {
                            if (v != null) {
                              setState(() {
                                _hscGroup = v;
                                if (!_allTargetOptions.contains(_primaryTarget)) {
                                  _primaryTarget = _allTargetOptions.first;
                                }
                              });
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                  if (_selectedTrack == AcademicTrack.admission) ...[
                    const SizedBox(height: 12),
                    _buildInlineDropdownField(
                      label: 'Admission Target Goal',
                      value: _allTargetOptions.contains(_primaryTarget)
                          ? _primaryTarget
                          : _allTargetOptions.first,
                      items: _allTargetOptions,
                      colors: colors,
                      surfaceColor: colors.surface,
                      onChanged: _onPrimaryTargetChanged,
                    ),
                    const SizedBox(height: 12),
                    _buildInlineDropdownField(
                      label: 'Secondary Target (Optional)',
                      value: (_secondaryTarget != null &&
                              (_secondaryTarget == 'None' || _allTargetOptions.contains(_secondaryTarget)))
                          ? _secondaryTarget!
                          : 'None',
                      items: ['None', ..._allTargetOptions.where((e) => e != _primaryTarget)],
                      colors: colors,
                      surfaceColor: colors.surface,
                      onChanged: (v) => setState(() => _secondaryTarget = v),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildFocusAndSoundscapeCard(ChondrobinduThemeColors colors, bool isDark) {
    final innerBg = isDark ? const Color(0xFF171C24) : colors.recessed;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: colors.surfaceBorder, width: 1),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.timer_outlined, color: colors.primary, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Focus Rhythms & Soundscape Defaults',
                      style: GoogleFonts.plusJakartaSans(
                        color: colors.textPrimary,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'Configure your daily focus target and ambient acoustic soundscape preferences.',
                style: GoogleFonts.plusJakartaSans(
                  color: colors.textMuted,
                  fontSize: 12.5,
                ),
              ),
              const SizedBox(height: 16),
              // Daily Focus Goal Box
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: innerBg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: colors.surfaceBorder, width: 1),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            'Daily Focus Goal',
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.plusJakartaSans(
                              color: colors.textPrimary,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: colors.primary.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: colors.primary.withValues(alpha: 0.35)),
                          ),
                          child: Text(
                            '${_dailyFocusGoal.toStringAsFixed(1)}h / day',
                            style: GoogleFonts.jetBrainsMono(
                              color: colors.primary,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    SliderTheme(
                      data: SliderThemeData(
                        activeTrackColor: colors.primary,
                        inactiveTrackColor: colors.surfaceBorder,
                        thumbColor: colors.primary,
                      ),
                      child: Slider(
                        value: _dailyFocusGoal.clamp(0.5, 10.0),
                        min: 0.5,
                        max: 10.0,
                        divisions: 19,
                        onChanged: (val) => setState(() => _dailyFocusGoal = val),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              // Ambient Audio & Soundscapes card
              _buildAmbientAudioPreferencesCard(colors),
            ],
          ),
        ),
        _buildFeatureToursCard(colors.surface, colors.secondary),
      ],
    );
  }

  Widget _buildAccountSyncSecurityCard(
    ChondrobinduThemeColors colors,
    bool isDark,
    UserProfile profile,
  ) {
    final innerBg = isDark ? const Color(0xFF171C24) : colors.recessed;
    final emerald = isDark ? const Color(0xFF4ADE80) : const Color(0xFF3B7A57);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.surfaceBorder, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.security_rounded, color: colors.primary, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Account, Cloud Sync & Security',
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                  style: GoogleFonts.plusJakartaSans(
                    color: colors.textPrimary,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Manage cloud synchronization, session hygiene, support, and active scholar credentials.',
            style: GoogleFonts.plusJakartaSans(
              color: colors.textMuted,
              fontSize: 12.5,
            ),
          ),
          const SizedBox(height: 14),
          // Cloud Relay Indicator Panel
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: innerBg,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: colors.surfaceBorder, width: 1),
            ),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: emerald.withValues(alpha: 0.16),
                    shape: BoxShape.circle,
                    border: Border.all(color: emerald.withValues(alpha: 0.35)),
                  ),
                  child: Icon(Icons.cloud_done_rounded, color: emerald, size: 18),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Firestore Cloud Relay: Active & Verified',
                        style: GoogleFonts.plusJakartaSans(
                          color: colors.textPrimary,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        'UID: ${profile.uid.isNotEmpty ? profile.uid : (_currentUser?.uid ?? 'local-session')}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.jetBrainsMono(
                          color: colors.textMuted,
                          fontSize: 10.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          // Utility action row
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              OutlinedButton.icon(
                onPressed: () {
                  Navigator.push(context, MaterialPageRoute(builder: (_) => const HelpScreen()));
                },
                style: OutlinedButton.styleFrom(
                  backgroundColor: innerBg,
                  foregroundColor: colors.textPrimary,
                  side: BorderSide(color: colors.surfaceBorder),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                icon: Icon(Icons.help_outline_rounded, size: 16, color: colors.primary),
                label: Text(
                  'Help & Support',
                  style: GoogleFonts.plusJakartaSans(fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
              ),
              OutlinedButton.icon(
                onPressed: () => _showContactDeveloperModal(context),
                style: OutlinedButton.styleFrom(
                  backgroundColor: innerBg,
                  foregroundColor: colors.textPrimary,
                  side: BorderSide(color: colors.surfaceBorder),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                icon: Icon(Icons.mail_outline_rounded, size: 16, color: colors.primary),
                label: Text(
                  'Contact',
                  style: GoogleFonts.plusJakartaSans(fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
              ),
              OutlinedButton.icon(
                onPressed: () async {
                  final uid = _currentUser?.uid;
                  if (uid == null) return;
                  final scaffoldMessenger = ScaffoldMessenger.of(context);
                  final confirm = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      backgroundColor: colors.surface,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                        side: BorderSide(color: colors.surfaceBorder),
                      ),
                      title: Text(
                        'Clean Duplicate Sessions',
                        style: GoogleFonts.plusJakartaSans(
                          color: colors.textPrimary,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      content: Text(
                        'This will inspect all your study and focus sessions, merge multi-device duplicates, and preserve all your completed study time and notes. Proceed?',
                        style: GoogleFonts.plusJakartaSans(color: colors.textMuted, fontSize: 13.5),
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: Text('Cancel', style: TextStyle(color: colors.textMuted)),
                        ),
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: colors.primary,
                            foregroundColor: colors.background,
                          ),
                          onPressed: () => Navigator.pop(ctx, true),
                          child: const Text('Clean Now'),
                        ),
                      ],
                    ),
                  );

                  if (confirm == true) {
                    scaffoldMessenger.showSnackBar(
                      const SnackBar(
                        content: Text('Cleaning duplicate sessions across cloud records...'),
                        duration: Duration(seconds: 2),
                      ),
                    );
                    final removedCount = await purgeHistoricalSessionDuplicates(uid);
                    if (context.mounted) {
                      scaffoldMessenger.showSnackBar(
                        SnackBar(
                          content: Text(
                            removedCount > 0
                                ? 'Successfully cleaned $removedCount duplicate session records!'
                                : 'Your cloud study history is already clean — 0 duplicates found.',
                          ),
                          backgroundColor: emerald,
                        ),
                      );
                    }
                  }
                },
                style: OutlinedButton.styleFrom(
                  backgroundColor: innerBg,
                  foregroundColor: colors.textPrimary,
                  side: BorderSide(color: colors.surfaceBorder),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                icon: Icon(Icons.cleaning_services_rounded, size: 16, color: colors.primary),
                label: Text(
                  'Clean Duplicate Sessions',
                  style: GoogleFonts.plusJakartaSans(fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
              ),
              OutlinedButton.icon(
                onPressed: () async {
                  final uid = _currentUser?.uid;
                  if (uid == null) return;
                  final scaffoldMessenger = ScaffoldMessenger.of(context);
                  final confirm = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      backgroundColor: colors.surface,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                        side: BorderSide(color: colors.surfaceBorder),
                      ),
                      title: Text(
                        'Merge Daily Study Logs',
                        style: GoogleFonts.plusJakartaSans(
                          color: colors.textPrimary,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      content: Text(
                        'This will consolidate same-day auto-generated "Study Log:" entries into one daily journal entry per day while preserving all custom notes and reflections. Proceed?',
                        style: GoogleFonts.plusJakartaSans(color: colors.textMuted, fontSize: 13.5),
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: Text('Cancel', style: TextStyle(color: colors.textMuted)),
                        ),
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: colors.primary,
                            foregroundColor: colors.background,
                          ),
                          onPressed: () => Navigator.pop(ctx, true),
                          child: const Text('Merge Logs'),
                        ),
                      ],
                    ),
                  );

                  if (confirm == true) {
                    scaffoldMessenger.showSnackBar(
                      const SnackBar(
                        content: Text('Consolidating fragmented daily study logs...'),
                        duration: Duration(seconds: 2),
                      ),
                    );
                    final res = await JournalService().consolidateLegacyStudyLogs(uid);
                    if (context.mounted) {
                      scaffoldMessenger.showSnackBar(
                        SnackBar(
                          content: Text(
                            res.deletedDocs > 0
                                ? 'Merged ${res.deletedDocs} fragmented logs across ${res.mergedDays} study days!'
                                : 'All daily study logs are already consolidated.',
                          ),
                          backgroundColor: emerald,
                        ),
                      );
                    }
                  }
                },
                style: OutlinedButton.styleFrom(
                  backgroundColor: innerBg,
                  foregroundColor: colors.textPrimary,
                  side: BorderSide(color: colors.surfaceBorder),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                icon: Icon(Icons.merge_type_rounded, size: 16, color: colors.primary),
                label: Text(
                  'Merge Daily Study Logs',
                  style: GoogleFonts.plusJakartaSans(fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Divider(color: colors.surfaceBorder, height: 1),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, constraints) {
              final isNarrow = constraints.maxWidth < 460;
              final deleteBtn = OutlinedButton.icon(
                onPressed: () => _handleDeleteAccount(context, ref, profile),
                style: OutlinedButton.styleFrom(
                  backgroundColor: const Color(0xFFEF4444).withValues(alpha: 0.08),
                  foregroundColor: const Color(0xFFEF4444),
                  side: BorderSide(color: const Color(0xFFEF4444).withValues(alpha: 0.35)),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                icon: const Icon(Icons.delete_forever_rounded, size: 18),
                label: Text(
                  'Delete Account',
                  style: GoogleFonts.plusJakartaSans(fontSize: 13, fontWeight: FontWeight.w600),
                ),
              );

              final signOutBtn = ElevatedButton.icon(
                onPressed: () async {
                  final confirm = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      backgroundColor: colors.surface,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                        side: BorderSide(color: colors.surfaceBorder),
                      ),
                      title: Text(
                        'Sign Out',
                        style: GoogleFonts.plusJakartaSans(
                          color: colors.textPrimary,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      content: Text(
                        'Are you sure you want to sign out of Chondrobindu?',
                        style: GoogleFonts.plusJakartaSans(color: colors.textMuted, fontSize: 13.5),
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: Text('Cancel', style: TextStyle(color: colors.textMuted)),
                        ),
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFFB84A39),
                            foregroundColor: Colors.white,
                          ),
                          onPressed: () => Navigator.pop(ctx, true),
                          child: const Text('Sign Out'),
                        ),
                      ],
                    ),
                  );

                  if (confirm == true) {
                    await ref.read(authServiceProvider).signOut();
                    if (!context.mounted) return;
                    Navigator.of(context).popUntil((route) => route.isFirst);
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFB84A39),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                icon: const Icon(Icons.logout_rounded, size: 18),
                label: Text(
                  'Sign Out of Chondrobindu',
                  style: GoogleFonts.plusJakartaSans(fontSize: 13, fontWeight: FontWeight.w700),
                ),
              );

              if (isNarrow) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    signOutBtn,
                    const SizedBox(height: 10),
                    deleteBtn,
                  ],
                );
              }
              return Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  deleteBtn,
                  signOutBtn,
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildInlineInputField({
    required String label,
    required TextEditingController controller,
    required ChondrobinduThemeColors colors,
    required Color surfaceColor,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: GoogleFonts.jetBrainsMono(
            color: colors.textMuted,
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 5),
        TextFormField(
          controller: controller,
          style: GoogleFonts.plusJakartaSans(color: colors.textPrimary, fontSize: 13.5),
          decoration: InputDecoration(
            filled: true,
            fillColor: surfaceColor,
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: BorderSide(color: colors.surfaceBorder),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: BorderSide(color: colors.surfaceBorder),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: BorderSide(color: colors.primary, width: 1.4),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildInlineDropdownField({
    required String label,
    required String value,
    required List<String> items,
    required ChondrobinduThemeColors colors,
    required Color surfaceColor,
    required ValueChanged<String?> onChanged,
  }) {
    final safeValue = items.contains(value) ? value : items.first;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: GoogleFonts.jetBrainsMono(
            color: colors.textMuted,
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 5),
        DropdownButtonFormField<String>(
          initialValue: safeValue,
          dropdownColor: colors.surface,
          isExpanded: true,
          style: GoogleFonts.plusJakartaSans(color: colors.textPrimary, fontSize: 13),
          decoration: InputDecoration(
            filled: true,
            fillColor: surfaceColor,
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: BorderSide(color: colors.surfaceBorder),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: BorderSide(color: colors.surfaceBorder),
            ),
          ),
          items: items.map((e) => DropdownMenuItem(value: e, child: Text(e, overflow: TextOverflow.ellipsis))).toList(),
          onChanged: onChanged,
        ),
      ],
    );
  }

  Future<void> _showEditProfileDialog(
    BuildContext context,
    UserProfile profile,
    ChondrobinduThemeColors colors,
  ) async {
    final isUni = _selectedTrack == AcademicTrack.university;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (dialogCtx, setModalState) => AlertDialog(
          backgroundColor: colors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: colors.surfaceBorder),
          ),
          title: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Edit Academic Profile',
                style: GoogleFonts.plusJakartaSans(
                  color: colors.textPrimary,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              IconButton(
                icon: Icon(Icons.close_rounded, color: colors.textMuted, size: 20),
                onPressed: () => Navigator.pop(ctx),
              ),
            ],
          ),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'ACADEMIC PROFILE',
                    style: GoogleFonts.jetBrainsMono(
                      color: colors.primary,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (isUni) ...[
                    _buildInlineInputField(
                      label: 'University / Institution',
                      controller: _universityController,
                      colors: colors,
                      surfaceColor: colors.recessed,
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: _buildInlineInputField(
                            label: 'Department / Major',
                            controller: _majorController,
                            colors: colors,
                            surfaceColor: colors.recessed,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _buildInlineDropdownField(
                            label: 'Degree Level',
                            value: _degreeLevel,
                            items: const ['Undergraduate', 'Postgraduate'],
                            colors: colors,
                            surfaceColor: colors.recessed,
                            onChanged: (v) {
                              if (v != null) {
                                setModalState(() => _degreeLevel = v);
                                setState(() => _degreeLevel = v);
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: _buildInlineDropdownField(
                            label: 'Level',
                            value: _selectedLevel,
                            items: const ['1', '2', '3', '4'],
                            colors: colors,
                            surfaceColor: colors.recessed,
                            onChanged: (v) {
                              if (v != null) {
                                setModalState(() => _selectedLevel = v);
                                setState(() => _selectedLevel = v);
                              }
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _buildInlineDropdownField(
                            label: 'Term',
                            value: _selectedTerm,
                            items: const ['1', '2'],
                            colors: colors,
                            surfaceColor: colors.recessed,
                            onChanged: (v) {
                              if (v != null) {
                                setModalState(() => _selectedTerm = v);
                                setState(() => _selectedTerm = v);
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                  ] else ...[
                    _buildInlineInputField(
                      label: 'College / Institution',
                      controller: _collegeController,
                      colors: colors,
                      surfaceColor: colors.recessed,
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: _buildInlineDropdownField(
                            label: 'HSC Batch',
                            value: _hscBatch,
                            items: _batchOptions,
                            colors: colors,
                            surfaceColor: colors.recessed,
                            onChanged: (v) {
                              if (v != null) {
                                setModalState(() => _hscBatch = v);
                                setState(() => _hscBatch = v);
                              }
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _buildInlineDropdownField(
                            label: 'HSC Group / Division',
                            value: _hscGroup,
                            items: _groupOptions,
                            colors: colors,
                            surfaceColor: colors.recessed,
                            onChanged: (v) {
                              if (v != null) {
                                setModalState(() {
                                  _hscGroup = v;
                                  if (!_allTargetOptions.contains(_primaryTarget)) {
                                    _primaryTarget = _allTargetOptions.first;
                                  }
                                });
                                setState(() {
                                  _hscGroup = v;
                                  if (!_allTargetOptions.contains(_primaryTarget)) {
                                    _primaryTarget = _allTargetOptions.first;
                                  }
                                });
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                    if (_selectedTrack == AcademicTrack.admission) ...[
                      const SizedBox(height: 12),
                      _buildInlineDropdownField(
                        label: 'Primary Admission Target',
                        value: _allTargetOptions.contains(_primaryTarget)
                            ? _primaryTarget
                            : _allTargetOptions.first,
                        items: _allTargetOptions,
                        colors: colors,
                        surfaceColor: colors.recessed,
                        onChanged: (v) {
                          if (v != null) {
                            setModalState(() => _onPrimaryTargetChanged(v));
                          }
                        },
                      ),
                    ],
                  ],
                  const SizedBox(height: 18),
                  Divider(color: colors.surfaceBorder, height: 1),
                  const SizedBox(height: 14),
                  Text(
                    'PERSONAL IDENTITY',
                    style: GoogleFonts.jetBrainsMono(
                      color: colors.textMuted,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                    ),
                  ),
                  const SizedBox(height: 10),
                  _buildInlineInputField(
                    label: 'Full Name',
                    controller: _fullNameController,
                    colors: colors,
                    surfaceColor: colors.recessed,
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _buildInlineInputField(
                          label: 'Nickname',
                          controller: _nicknameController,
                          colors: colors,
                          surfaceColor: colors.recessed,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _buildInlineInputField(
                          label: 'Username',
                          controller: _usernameController,
                          colors: colors,
                          surfaceColor: colors.recessed,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _buildInlineInputField(
                          label: 'Phone',
                          controller: _phoneController,
                          colors: colors,
                          surfaceColor: colors.recessed,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _buildInlineInputField(
                          label: 'Home District',
                          controller: _districtController,
                          colors: colors,
                          surfaceColor: colors.recessed,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text('Cancel', style: TextStyle(color: colors.textMuted)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: colors.primary,
                foregroundColor: colors.background,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: () async {
                Navigator.pop(ctx);
                await _saveProfile();
              },
              child: Text(
                'Save Profile',
                style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDeletionWarningPoint(String text, ChondrobinduThemeColors colors) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('• ', style: TextStyle(color: Color(0xFFEF4444), fontSize: 13, fontWeight: FontWeight.bold)),
          Expanded(
            child: Text(
              text,
              style: GoogleFonts.plusJakartaSans(color: colors.textMuted, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _handleDeleteAccount(BuildContext context, WidgetRef ref, UserProfile profile) async {
    SafeHaptics.heavyImpact();
    final colors = AppColors.of(context);

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: colors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: colors.surfaceBorder),
        ),
        title: Row(
          children: [
            const Icon(Icons.warning_amber_rounded, color: Color(0xFFEF4444), size: 24),
            const SizedBox(width: 10),
            Text(
              'Delete Account?',
              style: GoogleFonts.plusJakartaSans(color: colors.textPrimary, fontWeight: FontWeight.bold, fontSize: 17),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'This action is permanent and cannot be undone. All your data will be wiped immediately:',
              style: GoogleFonts.plusJakartaSans(color: colors.textMuted, fontSize: 13, height: 1.4),
            ),
            const SizedBox(height: 12),
            _buildDeletionWarningPoint('All focus sessions, study stats & streak', colors),
            _buildDeletionWarningPoint('All mock exam records & merit rankings', colors),
            _buildDeletionWarningPoint('Syllabus checklists & chapter progress', colors),
            _buildDeletionWarningPoint('Profile photo & personal account info', colors),
            const SizedBox(height: 14),
            Text(
              'Are you sure you want to permanently delete your account?',
              style: GoogleFonts.plusJakartaSans(color: const Color(0xFFEF4444), fontSize: 12.5, fontWeight: FontWeight.w600),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Cancel', style: GoogleFonts.plusJakartaSans(color: colors.textMuted)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Delete Permanently', style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirm != true || !context.mounted) return;

    bool dialogShown = false;

    // 1. Show Loading Dialog/Spinner
    CompactLoadingDialog.show(
      context: context,
      message: 'Deleting account and wiping data...',
      indicatorColor: const Color(0xFFEF4444),
    );
    dialogShown = true;

    try {
      debugPrint('--- DEBUG: ATTEMPTING ACCOUNT DELETION ---');
      debugPrint('[DELETE ACCOUNT] Starting account deletion...');
      final user = _currentUser;
      final uid = user?.uid;
      debugPrint('[DELETE ACCOUNT] User UID: $uid');

      // 2. Delete Firestore data and storage assets
      if (profile.profileImageUrl != null && profile.profileImageUrl!.isNotEmpty) {
        try {
          final storageRef = FirebaseStorage.instance.refFromURL(profile.profileImageUrl!);
          await storageRef.delete();
        } catch (_) {}
      }
      if (uid != null) {
        try {
          final listResult = await FirebaseStorage.instance.ref().child('users/$uid').listAll();
          for (final item in listResult.items) {
            await item.delete();
          }
        } catch (_) {}
      }

      if (uid != null) {
        final firestore = FirebaseFirestore.instance;
        final userDocRef = firestore.collection('users').doc(uid);

        for (final subcol in ['focus_sessions', 'exams', 'syllabus', 'syllabus_state']) {
          try {
            final snap = await userDocRef.collection(subcol).get();
            if (snap.docs.isNotEmpty) {
              final batch = firestore.batch();
              for (final doc in snap.docs) {
                batch.delete(doc.reference);
              }
              await batch.commit();
            }
          } catch (_) {}
        }

        try {
          await userDocRef.delete();
        } catch (_) {}
      }

      // 3. Delete Firebase Auth user
      await FirebaseAuth.instance.currentUser?.delete();

      // Reset in-memory state
      ref.read(userProfileProvider.notifier).resetProfile();
      ref.read(navigationIndexProvider.notifier).state = 0;

      // 4. Route to Login Screen
      if (context.mounted) {
        if (dialogShown) {
          Navigator.of(context, rootNavigator: true).pop();
          dialogShown = false;
        }
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const AuthScreen()),
          (route) => false,
        );
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            backgroundColor: Color(0xFF10B981),
            behavior: SnackBarBehavior.floating,
            content: Text('Your account and all associated data have been deleted.'),
          ),
        );
      }
    } on FirebaseAuthException catch (e) {
      debugPrint('DEBUG: FIREBASE AUTH ERROR CODE: ${e.code}');
      debugPrint('Firebase Auth Error: ${e.code}');
      if (dialogShown && context.mounted) {
        Navigator.of(context, rootNavigator: true).pop();
        dialogShown = false;
      }

      if (e.code == 'requires-recent-login') {
        if (context.mounted) {
          _showRecentLoginReauthDialog(context, ref, profile);
        }
      } else {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              backgroundColor: const Color(0xFFEF4444),
              behavior: SnackBarBehavior.floating,
              content: Text('Deletion failed: ${e.message ?? e.code}'),
            ),
          );
        }
      }
    } catch (e) {
      debugPrint('DEBUG: GENERAL DELETION ERROR: $e');
      debugPrint('General Error: $e');
      if (dialogShown && context.mounted) {
        Navigator.of(context, rootNavigator: true).pop();
        dialogShown = false;
      }
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: const Color(0xFFEF4444),
            behavior: SnackBarBehavior.floating,
            content: Text('An unexpected error occurred: $e'),
          ),
        );
      }
    } finally {
      // THIS MUST RUN. Dismiss the loading dialog or set isLoading = false.
      if (dialogShown && context.mounted) {
        Navigator.of(context, rootNavigator: true).pop();
        dialogShown = false;
      }
    }
  }

  void _showRecentLoginReauthDialog(BuildContext context, WidgetRef ref, UserProfile profile) {
    final colors = AppColors.of(context);
    final passwordController = TextEditingController();
    final isGoogleUser = ref.read(authServiceProvider).currentUser?.providerData
            .any((p) => p.providerId == 'google.com') ??
        false;

    showDialog(
      context: context,
      builder: (reauthCtx) => StatefulBuilder(
        builder: (ctx, setState) {
          return AlertDialog(
            backgroundColor: colors.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(color: colors.surfaceBorder),
            ),
            title: Row(
              children: [
                Icon(Icons.security_rounded, color: colors.secondary, size: 22),
                const SizedBox(width: 10),
                Text(
                  'Verify Your Identity',
                  style: GoogleFonts.plusJakartaSans(color: colors.textPrimary, fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'For your security, Firebase requires a fresh sign-in before deleting your account.',
                  style: GoogleFonts.plusJakartaSans(color: colors.textMuted, fontSize: 12.5),
                ),
                const SizedBox(height: 16),
                if (isGoogleUser) ...[
                  ElevatedButton.icon(
                    onPressed: () async {
                      try {
                        await ref.read(authServiceProvider).reauthenticateWithGoogle();
                        if (reauthCtx.mounted) Navigator.pop(reauthCtx);
                        if (context.mounted) {
                          _handleDeleteAccount(context, ref, profile);
                        }
                      } catch (err) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              backgroundColor: const Color(0xFFEF4444),
                              content: Text('Re-authentication failed: $err'),
                            ),
                          );
                        }
                      }
                    },
                    icon: const Icon(Icons.g_mobiledata_rounded, size: 24),
                    label: const Text('Re-authenticate with Google', style: TextStyle(fontWeight: FontWeight.bold)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: const Color(0xFF171C24),
                      minimumSize: const Size(double.infinity, 44),
                    ),
                  ),
                ] else ...[
                  TextField(
                    controller: passwordController,
                    obscureText: true,
                    style: GoogleFonts.plusJakartaSans(color: colors.textPrimary, fontSize: 14),
                    decoration: InputDecoration(
                      hintText: 'Enter your account password',
                      hintStyle: GoogleFonts.plusJakartaSans(color: colors.textMuted, fontSize: 13),
                      filled: true,
                      fillColor: colors.recessed,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: colors.surfaceBorder, width: 0.8),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: colors.surfaceBorder, width: 0.8),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: colors.primary, width: 1.2),
                      ),
                    ),
                  ),
                ],
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(reauthCtx),
                child: Text('Cancel', style: GoogleFonts.plusJakartaSans(color: colors.textMuted)),
              ),
              if (!isGoogleUser)
                ElevatedButton(
                  onPressed: () async {
                    final pass = passwordController.text.trim();
                    if (pass.isEmpty) return;
                    try {
                      await ref.read(authServiceProvider).reauthenticateWithPassword(pass);
                      if (reauthCtx.mounted) Navigator.pop(reauthCtx);
                      if (context.mounted) {
                        _handleDeleteAccount(context, ref, profile);
                      }
                    } catch (e) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            backgroundColor: Color(0xFFEF4444),
                            content: Text('Incorrect password or authentication error.'),
                          ),
                        );
                      }
                    }
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: colors.secondary,
                    foregroundColor: const Color(0xFF171C24),
                  ),
                  child: Text('Confirm & Delete', style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.bold)),
                ),
            ],
          );
        },
      ),
    );
  }

  void _showContactDeveloperModal(BuildContext context) {
    const contactUrl = AppConstants.developerContactUrl;
    final colors = AppColors.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: colors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: colors.surfaceBorder),
        ),
        title: Row(
          children: [
            Icon(Icons.mail_outline_rounded, color: colors.primary, size: 22),
            const SizedBox(width: 10),
            Text(
              'Contact Developer',
              style: GoogleFonts.plusJakartaSans(
                color: colors.textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Reach out directly for feedback, bug reports, or collaboration:',
              style: GoogleFonts.plusJakartaSans(color: colors.textMuted, fontSize: 12.5),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: colors.recessed,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: colors.surfaceBorder),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      contactUrl,
                      style: GoogleFonts.jetBrainsMono(
                        color: colors.textPrimary,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    icon: Icon(Icons.copy_rounded, color: colors.primary, size: 18),
                    tooltip: 'Copy',
                    onPressed: () {
                      Clipboard.setData(const ClipboardData(text: contactUrl));
                      ScaffoldMessenger.of(ctx).showSnackBar(
                        SnackBar(
                          backgroundColor: colors.success,
                          behavior: SnackBarBehavior.floating,
                          content: Text(
                            'Contact link copied to clipboard.',
                            style: GoogleFonts.plusJakartaSans(color: Colors.white),
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(
              'Close',
              style: GoogleFonts.plusJakartaSans(color: colors.textMuted, fontWeight: FontWeight.w600),
            ),
          ),
          ElevatedButton.icon(
            onPressed: () {
              Navigator.pop(ctx);
              _safeLaunchUrl(context, contactUrl);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: colors.primary,
              foregroundColor: isDark ? const Color(0xFF171C24) : Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            icon: const Icon(Icons.open_in_new_rounded, size: 15),
            label: Text('Open', style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }

  /// Task 3: Export Academic Progress Report PDF
  Future<void> _exportPdfReport(BuildContext context, WidgetRef ref) async {
    await PdfReportService.handleExportPdfAction(context, ref);
  }

  /// Task 1: Level-Term Archiving Modal Dialog
  Future<void> _showArchiveTermModal(BuildContext context, UserProfile profile) async {
    final defaultTermName = 'Level ${profile.level ?? _selectedLevel} Term ${profile.term ?? _selectedTerm}';
    final nameCtrl = TextEditingController(text: defaultTermName);
    bool isArchiving = false;

    final colors = AppColors.of(context);
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) {
          return Padding(
            padding: EdgeInsets.only(
              left: 20,
              right: 20,
              top: 20,
              bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.archive_rounded, color: colors.secondary, size: 22),
                        const SizedBox(width: 10),
                        Text(
                          'Archive Current Term',
                          style: GoogleFonts.plusJakartaSans(color: colors.textPrimary, fontSize: 18, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                    IconButton(
                      icon: Icon(Icons.close_rounded, color: colors.textMuted, size: 20),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: colors.secondary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: colors.secondary.withValues(alpha: 0.3)),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.info_outline_rounded, color: colors.secondary, size: 20),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'This will package all current courses, assessments, routine, and attendance records into Archived Semesters, and reset your active dashboard for the next term.',
                          style: GoogleFonts.plusJakartaSans(color: colors.textPrimary, fontSize: 12, height: 1.35),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'SEMESTER / TERM NAME',
                  style: GoogleFonts.plusJakartaSans(color: colors.secondary, fontSize: 11, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: nameCtrl,
                  style: GoogleFonts.plusJakartaSans(color: colors.textPrimary, fontSize: 14),
                  decoration: InputDecoration(
                    hintText: 'e.g. Level 1 Term 1, Spring 2026',
                    hintStyle: GoogleFonts.plusJakartaSans(color: colors.textMuted, fontSize: 13),
                    filled: true,
                    fillColor: colors.recessed,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: colors.surfaceBorder, width: 0.8),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: colors.surfaceBorder, width: 0.8),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: colors.primary, width: 1.2),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: colors.secondary,
                      foregroundColor: const Color(0xFF171C24),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: isArchiving
                        ? null
                        : () async {
                            final name = nameCtrl.text.trim();
                            if (name.isEmpty) return;

                            setModalState(() => isArchiving = true);

                            try {
                              await ArchiveService.archiveCurrentTerm(
                                termName: name,
                                userProfile: profile,
                              );

                              if (context.mounted) {
                                Navigator.pop(ctx);
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    backgroundColor: const Color(0xFF10B981),
                                    content: Text('Successfully archived "$name" and reset dashboard!'),
                                  ),
                                );
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(builder: (_) => const ArchivedTermsScreen()),
                                );
                              }
                            } catch (e) {
                              setModalState(() => isArchiving = false);
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    backgroundColor: const Color(0xFFEF4444),
                                    content: Text('Failed to archive term: $e'),
                                  ),
                                );
                              }
                            }
                          },
                    icon: isArchiving
                        ? const AppPreloader(
                            size: 18,
                            strokeWidth: 2,
                            color: Color(0xFF171C24),
                          )
                        : const Icon(Icons.check_rounded, size: 18),
                    label: Text(
                      isArchiving ? 'Archiving Term...' : 'Confirm & Archive Term',
                      style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.bold, fontSize: 14),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildFeatureToursCard(Color cardColor, Color accentColor) {
    final colors = AppColors.of(context);
    final tourItems = [
      (
        section: TourSection.syllabus,
        title: 'Course Syllabus',
        subtitle: 'PDF syllabus import, progress tallies & chapter actions',
        icon: Icons.menu_book_rounded,
      ),
      (
        section: TourSection.planner,
        title: 'Academic Planner',
        subtitle: 'Exam calendar, assessments & class attendance',
        icon: Icons.calendar_month_rounded,
      ),
      (
        section: TourSection.timer,
        title: 'Focus Timer',
        subtitle: 'Study timer dial, interactive modes & stopwatch',
        icon: Icons.timer_rounded,
      ),
      (
        section: TourSection.timeline,
        title: 'Study Timeline',
        subtitle: 'Chronological session log & unlogged gap tracking',
        icon: Icons.timeline_rounded,
      ),
    ];

    return Container(
      margin: const EdgeInsets.only(top: 14.0),
      padding: const EdgeInsets.all(16.0),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.surfaceBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: accentColor.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(Icons.explore_rounded, color: accentColor, size: 20),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Feature Tours',
                            style: GoogleFonts.plusJakartaSans(
                              color: colors.textPrimary,
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Replay interactive guided walkthroughs',
                            overflow: TextOverflow.ellipsis,
                            maxLines: 2,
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
              ),
              TextButton(
                onPressed: () async {
                  SafeHaptics.lightImpact();
                  await TourService().resetAllTours();
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          'All onboarding tours have been reset and will display on next visit.',
                          style: GoogleFonts.plusJakartaSans(color: colors.textPrimary),
                        ),
                        backgroundColor: cardColor,
                        behavior: SnackBarBehavior.floating,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                          side: BorderSide(color: colors.surfaceBorder),
                        ),
                      ),
                    );
                  }
                },
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  visualDensity: VisualDensity.compact,
                ),
                child: Text(
                  'Reset All',
                  style: GoogleFonts.plusJakartaSans(
                    color: accentColor,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Divider(color: colors.surfaceBorder, height: 1),
          const SizedBox(height: 8),
          ...tourItems.map((item) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 6.0),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: colors.recessed,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(item.icon, color: colors.textMuted, size: 16),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.title,
                          style: GoogleFonts.plusJakartaSans(
                            color: colors.textPrimary,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          item.subtitle,
                          style: GoogleFonts.plusJakartaSans(
                            color: colors.textMuted,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  InkWell(
                    onTap: () async {
                      SafeHaptics.lightImpact();
                      await TourService().resetTour(item.section);
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              '${item.title} tour reset. It will replay when you open the screen.',
                              style: GoogleFonts.plusJakartaSans(color: colors.textPrimary),
                            ),
                            backgroundColor: cardColor,
                            behavior: SnackBarBehavior.floating,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                              side: BorderSide(color: colors.surfaceBorder),
                            ),
                          ),
                        );
                      }
                    },
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: accentColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: accentColor.withValues(alpha: 0.25)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.replay_rounded, color: accentColor, size: 12),
                          const SizedBox(width: 4),
                          Text(
                            'Replay',
                            style: GoogleFonts.plusJakartaSans(
                              color: accentColor,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }
}
