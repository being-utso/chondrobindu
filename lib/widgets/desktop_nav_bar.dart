import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import '../core/theme/app_colors.dart';
import '../groups/config/groups_remote_config.dart';
import '../groups/providers/groups_providers.dart';
import '../groups/widgets/groups_nav_button.dart';
import '../groups/widgets/groups_slide_over_panel.dart';
import '../models/assessment_model.dart';
import '../models/course_model.dart';
import '../models/journal_entry_model.dart';
import '../models/syllabus_models.dart';
import '../models/syllabus_node.dart';
import '../providers/firestore_providers.dart';
import '../providers/journal_provider.dart';
import '../providers/nav_provider.dart';
import '../providers/theme_provider.dart';
import '../providers/user_profile_provider.dart';
import '../screens/auth_screen.dart';
import '../screens/help_screen.dart';
import '../screens/profile_screen.dart';
import '../utils/safe_haptics.dart';
import 'app_logo.dart';

/// Global Top Navigation Bar for Desktop Views (60px height).
/// Implements Chondrobindu Dual-Theme Tokens:
/// - Light: bg-surface #F7F5F0, border #DCD7C8, primary accent #2F4A6D, text #1F2A3A / #5A6578
/// - Dark: bg-surface #202733, border #2E3846, primary accent #8FA8C8, text #EDEAE0 / #94A3B8
class DesktopNavBar extends ConsumerStatefulWidget implements PreferredSizeWidget {
  final int? selectedIndex;
  final ValueChanged<int>? onDestinationSelected;

  const DesktopNavBar({
    super.key,
    this.selectedIndex,
    this.onDestinationSelected,
  });

  @override
  Size get preferredSize => const Size.fromHeight(60.0);

  @override
  ConsumerState<DesktopNavBar> createState() => _DesktopNavBarState();
}

class _DesktopNavBarState extends ConsumerState<DesktopNavBar> {
  NavigatorState? _rootNavigator;
  bool _isSearchDialogOpen = false;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_handleGlobalKey);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handleGlobalKey);
    super.dispose();
  }

  bool _isTextInputFocused() {
    final ctx = FocusManager.instance.primaryFocus?.context;
    if (ctx == null) return false;
    if (ctx.widget is EditableText || ctx.widget is TextField) return true;
    bool found = false;
    ctx.visitAncestorElements((el) {
      if (el.widget is EditableText || el.widget is TextField) {
        found = true;
        return false;
      }
      return true;
    });
    if (found) return true;
    void visitChildren(Element el) {
      if (found) return;
      if (el.widget is EditableText) {
        found = true;
        return;
      }
      el.visitChildren(visitChildren);
    }
    if (ctx is Element) {
      ctx.visitChildren(visitChildren);
    }
    return found;
  }

  bool _handleGlobalKey(KeyEvent event) {
    if (!mounted) return false;
    if (event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.keyK &&
        (HardwareKeyboard.instance.isMetaPressed || HardwareKeyboard.instance.isControlPressed)) {
      if (!_isSearchDialogOpen) {
        _showGlobalSearchPalette(context, ref);
      }
      return true;
    }
    if (event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.keyG &&
        GroupsRemoteConfig.instance.groupsEnabled &&
        !HardwareKeyboard.instance.isMetaPressed &&
        !HardwareKeyboard.instance.isControlPressed &&
        !HardwareKeyboard.instance.isAltPressed &&
        !HardwareKeyboard.instance.isShiftPressed &&
        !_isSearchDialogOpen &&
        !ref.read(groupsWorkspaceActiveProvider) &&
        !ref.read(groupsPanelOpenProvider) &&
        (ModalRoute.of(context)?.isCurrent ?? true) &&
        !_isTextInputFocused()) {
      SafeHaptics.selectionClick();
      GroupsSlideOverPanel.show(context);
      return true;
    }
    return false;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _rootNavigator = Navigator.maybeOf(context, rootNavigator: true);
  }

  @override
  void deactivate() {
    final nav = _rootNavigator;
    if (nav != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        try {
          nav.popUntil((route) => route is! PopupRoute);
        } catch (_) {}
      });
    }
    super.deactivate();
  }

  void _showGlobalSearchPalette(BuildContext context, WidgetRef ref) {
    if (_isSearchDialogOpen) return;
    _isSearchDialogOpen = true;
    SafeHaptics.selectionClick();
    showDialog(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.6),
      builder: (dialogCtx) => _GlobalSearchDialog(
        onDestinationSelected: widget.onDestinationSelected,
      ),
    ).whenComplete(() {
      _isSearchDialogOpen = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final activeIndex = widget.selectedIndex ?? ref.watch(navigationIndexProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colors = AppColors.of(context);

    final liveProfileAsync = ref.watch(liveUserProfileProvider);
    final fallbackProfile = ref.watch(userProfileProvider);
    final profile = liveProfileAsync.value ?? fallbackProfile;
    final String displayName = profile.displayName.isNotEmpty
        ? profile.displayName
        : (profile.fullName.isNotEmpty ? profile.fullName.split(' ').first : 'Student');
    final photoUrl = profile.photoUrl.isNotEmpty ? profile.photoUrl : profile.profileImageUrl;

    final screenWidth = MediaQuery.sizeOf(context).width;
    final isCompactDesktop = screenWidth < 1100;

    return Focus(
      autofocus: true,
      onKeyEvent: (node, event) {
        if (event is KeyDownEvent &&
            event.logicalKey == LogicalKeyboardKey.keyK &&
            (HardwareKeyboard.instance.isMetaPressed || HardwareKeyboard.instance.isControlPressed)) {
          _showGlobalSearchPalette(context, ref);
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: Container(
        height: 60.0,
        decoration: BoxDecoration(
          color: colors.surface,
          border: Border(
            bottom: BorderSide(
              color: colors.surfaceBorder,
              width: 1.0,
            ),
          ),
        ),
        padding: EdgeInsets.symmetric(horizontal: isCompactDesktop ? 12.0 : 20.0),
        child: Row(
          children: [
            // Left: Chondrobindu logo mark + "চন্দ্রবিন্দু • CHONDROBINDU"
            _buildBrand(isCompactDesktop, colors),

            const SizedBox(width: 12.0),

            // Center: 6 Navigation Pills
            // [ Home | Courses | Timer | Planner | Journal | Insights ]
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  clipBehavior: Clip.none,
                  child: Container(
                    padding: const EdgeInsets.all(3.0),
                    decoration: BoxDecoration(
                      color: colors.recessed,
                      borderRadius: BorderRadius.circular(24.0),
                      border: Border.all(color: colors.surfaceBorder, width: 1.0),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _NavTabPill(
                          label: 'Home',
                          isSelected: activeIndex == 0,
                          colors: colors,
                          isDark: isDark,
                          onTap: () => _selectTab(0),
                        ),
                        _NavTabPill(
                          label: profile.isUniversityStudent ? 'Courses' : 'Subjects',
                          isSelected: activeIndex == 1,
                          colors: colors,
                          isDark: isDark,
                          onTap: () => _selectTab(1),
                        ),
                        _NavTabPill(
                          label: 'Timer',
                          isSelected: activeIndex == 2,
                          colors: colors,
                          isDark: isDark,
                          onTap: () => _selectTab(2),
                        ),
                        _NavTabPill(
                          label: 'Planner',
                          isSelected: activeIndex == 3,
                          colors: colors,
                          isDark: isDark,
                          onTap: () => _selectTab(3),
                        ),
                        _NavTabPill(
                          label: 'Journal',
                          isSelected: activeIndex == 4,
                          colors: colors,
                          isDark: isDark,
                          onTap: () => _selectTab(4),
                        ),
                        _NavTabPill(
                          label: 'Insights',
                          isSelected: activeIndex == 5,
                          colors: colors,
                          isDark: isDark,
                          onTap: () => _selectTab(5),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),

            const SizedBox(width: 12.0),

            // Right: 260px search bar (⌘K), Theme toggle pill, Notification bell, Profile avatar
            _buildRightActions(context, ref, profile, displayName, photoUrl, colors, isDark, isCompactDesktop),
          ],
        ),
      ),
    );
  }

  void _selectTab(int index) {
    SafeHaptics.selectionClick();
    widget.onDestinationSelected?.call(index);
    ref.read(navigationIndexProvider.notifier).state = index;
  }

  Widget _buildBrand(bool isCompact, ChondrobinduThemeColors colors) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    return InkWell(
      onTap: () => _selectTab(0),
      borderRadius: BorderRadius.circular(8.0),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4.0, vertical: 2.0),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppLogo(
              size: isCompact ? 28 : 32,
              showContainer: false,
              isDark: isDark,
            ),
            const SizedBox(width: 8),
            Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  'চন্দ্রবিন্দু',
                  style: GoogleFonts.plusJakartaSans(
                    color: colors.primary,
                    fontSize: isCompact ? 15.0 : 16.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.2,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 5.0),
                  child: Text(
                    '•',
                    style: GoogleFonts.jetBrainsMono(
                      color: colors.textMuted,
                      fontSize: 12.0,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  'CHONDROBINDU',
                  style: GoogleFonts.plusJakartaSans(
                    color: colors.primary,
                    fontSize: isCompact ? 11.5 : 12.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.0,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRightActions(
    BuildContext context,
    WidgetRef ref,
    UserProfile profile,
    String name,
    String? imageUrl,
    ChondrobinduThemeColors colors,
    bool isDark,
    bool isCompactDesktop,
  ) {
    final upcomingAssessments = ref.watch(upcomingAssessmentsStreamProvider).value ?? [];
    final allAssessments = ref.watch(allAssessmentsStreamProvider).value ?? upcomingAssessments;
    final routineSlots = ref.watch(weeklyRoutineStreamProvider).value ?? [];
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    final in7Days = todayStart.add(const Duration(days: 7, hours: 23, minutes: 59));

    final List<_NavAlertItem> alerts = [];

    // 1. Overdue & Upcoming Assessments within 7 days (track-aware)
    for (final a in allAssessments) {
      if (a.date == null) continue;
      final isPending = a.status.toLowerCase() == 'pending';
      final isOverdue = isPending && a.date!.isBefore(todayStart);
      final isUpcoming7d = !a.date!.isBefore(todayStart) && a.date!.isBefore(in7Days);
      if (!isOverdue && !isUpcoming7d) continue;

      final days = DateTime(a.date!.year, a.date!.month, a.date!.day).difference(todayStart).inDays;
      final badge = isOverdue
          ? 'OVERDUE'
          : (days <= 0 ? 'TODAY' : '${days}D');
      final dueLabel = isOverdue
          ? 'Overdue assessment'
          : (days <= 0 ? 'Due Today' : (days == 1 ? 'Due Tomorrow' : 'Due in $days days'));

      alerts.add(_NavAlertItem(
        badge: badge,
        title: a.courseCode.isNotEmpty ? '${a.courseCode} • ${a.name}' : a.name,
        subtitle: dueLabel,
        isUrgent: isOverdue || days <= 1,
        targetTabIndex: 3,
      ));
    }

    // 2. Today's Planner / Routine Classes (University track)
    if (profile.isUniversityStudent) {
      final todaySlots = routineSlots.where((s) => s.dayOfWeek == now.weekday).toList();
      for (final slot in todaySlots.take(3)) {
        alerts.add(_NavAlertItem(
          badge: slot.startTime,
          title: slot.courseCode.isNotEmpty ? '${slot.courseCode} • ${slot.courseTitle}' : slot.courseTitle,
          subtitle: slot.room.isNotEmpty ? 'Today • ${slot.room}' : 'Scheduled today',
          isUrgent: false,
          targetTabIndex: 3,
        ));
      }
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        // 1. 260px Command Search Bar (`⌘K`)
        if (!isCompactDesktop)
          InkWell(
            onTap: () => _showGlobalSearchPalette(context, ref),
            borderRadius: BorderRadius.circular(18),
            child: Container(
              height: 36,
              width: 260.0,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: colors.recessed,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: colors.surfaceBorder, width: 1),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.search_rounded,
                    color: colors.textMuted,
                    size: 17,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Search anything...',
                      style: GoogleFonts.plusJakartaSans(
                        color: colors.textMuted,
                        fontSize: 12,
                        fontWeight: FontWeight.w400,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: colors.surface,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: colors.surfaceBorder, width: 0.8),
                    ),
                    child: Text(
                      '⌘K',
                      style: GoogleFonts.jetBrainsMono(
                        color: colors.textPrimary,
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          )
        else
          IconButton(
            tooltip: 'Search (⌘K)',
            icon: Icon(Icons.search_rounded, color: colors.textMuted, size: 20),
            onPressed: () => _showGlobalSearchPalette(context, ref),
          ),

        SizedBox(width: isCompactDesktop ? 6.0 : 10.0),

        // 2. Working Theme Toggle Pill (Lime / Indigo)
        _buildThemeTogglePill(ref, colors, isDark),

        if (GroupsRemoteConfig.instance.groupsEnabled) ...[
          SizedBox(width: isCompactDesktop ? 6.0 : 10.0),
          const GroupsNavButton(isMobile: false),
        ],

        SizedBox(width: isCompactDesktop ? 6.0 : 10.0),

        // 3. Notification Bell with Badge
        _buildNotificationBell(context, ref, alerts, colors, isDark),

        SizedBox(width: isCompactDesktop ? 6.0 : 10.0),

        // 4. Profile Avatar / Dropdown Pill
        _buildProfileDropdown(context, profile, name, imageUrl, colors, isDark, isCompactDesktop),
      ],
    );
  }

  Widget _buildThemeTogglePill(WidgetRef ref, ChondrobinduThemeColors colors, bool isDark) {
    return Container(
      height: 32,
      decoration: BoxDecoration(
        color: colors.recessed,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.surfaceBorder, width: 1),
      ),
      padding: const EdgeInsets.all(2),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Light Mode Button
          InkWell(
            onTap: () {
              SafeHaptics.selectionClick();
              ref.read(themeModeProvider.notifier).setThemeMode(ThemeMode.light);
            },
            borderRadius: BorderRadius.circular(14),
            child: Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: !isDark ? colors.surface : Colors.transparent,
                borderRadius: BorderRadius.circular(14),
                boxShadow: !isDark
                    ? [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.08),
                          blurRadius: 4,
                          offset: const Offset(0, 1),
                        )
                      ]
                    : null,
              ),
              child: Icon(
                Icons.light_mode_outlined,
                size: 15,
                color: !isDark ? colors.primary : colors.textMuted,
              ),
            ),
          ),
          const SizedBox(width: 2),
          // Dark Mode Button
          InkWell(
            onTap: () {
              SafeHaptics.selectionClick();
              ref.read(themeModeProvider.notifier).setThemeMode(ThemeMode.dark);
            },
            borderRadius: BorderRadius.circular(14),
            child: Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: isDark ? colors.surface : Colors.transparent,
                borderRadius: BorderRadius.circular(14),
                boxShadow: isDark
                    ? [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.2),
                          blurRadius: 4,
                          offset: const Offset(0, 1),
                        )
                      ]
                    : null,
              ),
              child: Icon(
                Icons.dark_mode_outlined,
                size: 15,
                color: isDark ? colors.primary : colors.textMuted,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNotificationBell(
    BuildContext context,
    WidgetRef ref,
    List<_NavAlertItem> alerts,
    ChondrobinduThemeColors colors,
    bool isDark,
  ) {
    return PopupMenuButton<void>(
      tooltip: 'Notifications & Alerts',
      offset: const Offset(0, 44),
      color: colors.surface,
      elevation: 6,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: colors.surfaceBorder, width: 1),
      ),
      itemBuilder: (menuCtx) {
        if (alerts.isEmpty) {
          return [
            PopupMenuItem<void>(
              enabled: false,
              child: Container(
                width: 280,
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.check_circle_outline_rounded, color: colors.success, size: 34),
                    const SizedBox(height: 10),
                    Text(
                      "You're all caught up",
                      textAlign: TextAlign.center,
                      style: GoogleFonts.plusJakartaSans(
                        color: colors.textPrimary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'No upcoming exams or pending alerts in the next 7 days.',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.plusJakartaSans(
                        color: colors.textMuted,
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ];
        }
        return [
          PopupMenuItem<void>(
            enabled: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4.0),
              child: Text(
                'ACADEMIC ALERTS (${alerts.length})',
                style: GoogleFonts.jetBrainsMono(
                  color: colors.secondary,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.8,
                ),
              ),
            ),
          ),
          const PopupMenuDivider(height: 1),
          ...alerts.take(6).map((item) {
            return PopupMenuItem<void>(
              onTap: () => _selectTab(item.targetTabIndex),
              child: SizedBox(
                width: 290,
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                      decoration: BoxDecoration(
                        color: item.isUrgent
                            ? colors.secondary.withValues(alpha: 0.16)
                            : colors.recessed,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: item.isUrgent
                              ? colors.secondary.withValues(alpha: 0.45)
                              : colors.surfaceBorder,
                        ),
                      ),
                      child: Text(
                        item.badge,
                        style: GoogleFonts.jetBrainsMono(
                          color: item.isUrgent ? colors.secondary : colors.primary,
                          fontSize: 10.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            item.title,
                            style: GoogleFonts.plusJakartaSans(
                              color: colors.textPrimary,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            item.subtitle,
                            style: GoogleFonts.plusJakartaSans(
                              color: item.isUrgent ? colors.secondary : colors.textMuted,
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
        ];
      },
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: colors.recessed,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: colors.surfaceBorder, width: 1),
            ),
            child: Icon(
              Icons.notifications_none_rounded,
              color: colors.textMuted,
              size: 19,
            ),
          ),
          if (alerts.isNotEmpty)
            Positioned(
              top: 5,
              right: 5,
              child: Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: colors.secondary,
                  shape: BoxShape.circle,
                  border: Border.all(color: colors.surface, width: 1.5),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildProfileDropdown(
    BuildContext context,
    UserProfile profile,
    String name,
    String? imageUrl,
    ChondrobinduThemeColors colors,
    bool isDark,
    bool isCompactDesktop,
  ) {
    return PopupMenuButton<String>(
      tooltip: 'User Profile & Settings',
      offset: const Offset(0, 44),
      color: colors.surface,
      elevation: 6,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: colors.surfaceBorder, width: 1),
      ),
      onSelected: (value) async {
        if (value == 'settings') {
          SafeHaptics.selectionClick();
          Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ProfileScreen()));
        } else if (value == 'help') {
          SafeHaptics.selectionClick();
          Navigator.of(context).push(MaterialPageRoute(builder: (_) => const HelpScreen()));
        } else if (value == 'about') {
          SafeHaptics.selectionClick();
          if (context.mounted) {
            _showAboutDeveloperDialog(context, colors);
          }
        } else if (value == 'sign_out') {
          SafeHaptics.mediumImpact();
          if (Firebase.apps.isNotEmpty) {
            await FirebaseAuth.instance.signOut();
          }
          if (context.mounted) {
            Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
              MaterialPageRoute(builder: (_) => const AuthScreen()),
              (route) => false,
            );
          }
        }
      },
      itemBuilder: (menuCtx) => [
        // Header: Profile info
        PopupMenuItem<String>(
          enabled: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: colors.primary.withValues(alpha: 0.15),
                      border: Border.all(color: colors.primary.withValues(alpha: 0.4), width: 1.5),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      (profile.displayName.isNotEmpty ? profile.displayName : name).characters.first.toUpperCase(),
                      style: GoogleFonts.plusJakartaSans(
                        color: colors.primary,
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          profile.displayName.isNotEmpty ? profile.displayName : name,
                          style: GoogleFonts.plusJakartaSans(
                            color: colors.textPrimary,
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          profile.email.isNotEmpty ? profile.email : 'student@chondrobindu.edu',
                          style: GoogleFonts.plusJakartaSans(
                            color: colors.textMuted,
                            fontSize: 12,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Divider(color: colors.surfaceBorder, height: 1),
            ],
          ),
        ),
        PopupMenuItem<String>(
          value: 'settings',
          child: Row(
            children: [
              Icon(Icons.person_outline_rounded, color: colors.textMuted, size: 18),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  'Profile & Preferences',
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                  style: GoogleFonts.plusJakartaSans(
                    color: colors.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
        PopupMenuItem<String>(
          value: 'help',
          child: Row(
            children: [
              Icon(Icons.help_outline_rounded, color: colors.textMuted, size: 18),
              const SizedBox(width: 10),
              Text(
                'Help & Support',
                style: GoogleFonts.plusJakartaSans(
                  color: colors.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
        PopupMenuItem<String>(
          value: 'about',
          child: Row(
            children: [
              Icon(Icons.info_outline_rounded, color: colors.textMuted, size: 18),
              const SizedBox(width: 10),
              Text(
                'About Developer',
                style: GoogleFonts.plusJakartaSans(
                  color: colors.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
        const PopupMenuDivider(height: 8),
        PopupMenuItem<String>(
          value: 'sign_out',
          child: Row(
            children: [
              const Icon(Icons.logout_rounded, color: Color(0xFFEF4444), size: 18),
              const SizedBox(width: 10),
              Text(
                'Sign Out',
                style: GoogleFonts.plusJakartaSans(
                  color: const Color(0xFFEF4444),
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ],
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: isCompactDesktop ? 6.0 : 8.0, vertical: 3.5),
        decoration: BoxDecoration(
          color: colors.recessed,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: colors.surfaceBorder, width: 1),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircleAvatar(
              radius: 13,
              backgroundColor: colors.surfaceBorder,
              backgroundImage: (imageUrl != null && imageUrl.isNotEmpty)
                  ? NetworkImage(imageUrl)
                  : null,
              child: (imageUrl == null || imageUrl.isEmpty)
                  ? Text(
                      name.isNotEmpty ? name[0].toUpperCase() : 'S',
                      style: GoogleFonts.plusJakartaSans(
                        color: colors.primary,
                        fontWeight: FontWeight.bold,
                        fontSize: 11,
                      ),
                    )
                  : null,
            ),
            SizedBox(width: isCompactDesktop ? 5 : 7),
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: isCompactDesktop ? 70 : 120),
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.plusJakartaSans(
                  color: colors.textPrimary,
                  fontSize: isCompactDesktop ? 12.0 : 13.0,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 2),
            Icon(
              Icons.keyboard_arrow_down_rounded,
              color: colors.textMuted,
              size: 16,
            ),
          ],
        ),
      ),
    );
  }

  void _showAboutDeveloperDialog(BuildContext context, ChondrobinduThemeColors colors) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: colors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: colors.surfaceBorder, width: 1),
        ),
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Brand Identity Header
                Row(
                  children: [
                    const AppLogo(size: 42),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(
                                'Chondrobindu',
                                style: GoogleFonts.plusJakartaSans(
                                  color: colors.textPrimary,
                                  fontSize: 20,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -0.3,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: colors.recessed,
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(color: colors.surfaceBorder, width: 1),
                                ),
                                child: Text(
                                  'v1.0.0',
                                  style: GoogleFonts.jetBrainsMono(
                                    color: colors.primary,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'ACADEMIC OS FOR DEEP INQUIRIES',
                            style: GoogleFonts.jetBrainsMono(
                              color: colors.textMuted,
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0.7,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                // Developer Spotlight Card
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: colors.recessed,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: colors.surfaceBorder, width: 1),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'DEVELOPER SPOTLIGHT',
                        style: GoogleFonts.jetBrainsMono(
                          color: colors.secondary,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.8,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Shahriyer Sayem (Utso)',
                        style: GoogleFonts.plusJakartaSans(
                          color: colors.textPrimary,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Dept. of Electrical & Electronic Engineering, BUET',
                        style: GoogleFonts.plusJakartaSans(
                          color: colors.primary,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Chondrobindu is an all-in-one academic planner, syllabus manager, and focus companion crafted for university and college students.',
                        style: GoogleFonts.plusJakartaSans(
                          color: colors.textMuted,
                          fontSize: 12.5,
                          height: 1.45,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: ['Flutter', 'Firebase', 'Dart'].map((tag) {
                          return Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: colors.surface,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: colors.surfaceBorder, width: 1),
                            ),
                            child: Text(
                              tag,
                              style: GoogleFonts.jetBrainsMono(
                                color: colors.textPrimary,
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                // Action Buttons
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    TextButton(
                      onPressed: () {
                        Navigator.pop(ctx);
                        showLicensePage(
                          context: context,
                          applicationName: 'Chondrobindu',
                          applicationVersion: 'v1.0.0',
                          applicationLegalese: '© 2026 Chondrobindu • Shahriyer Sayem (Utso)',
                        );
                      },
                      child: Text(
                        'Open Source Licenses',
                        style: GoogleFonts.plusJakartaSans(
                          color: colors.primary,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    ElevatedButton(
                      onPressed: () => Navigator.pop(ctx),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: colors.primary,
                        foregroundColor: isDark ? const Color(0xFF171C24) : const Color(0xFFF7F5F0),
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      child: Text(
                        'Close',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Navigation Pill Widget for Desktop Top Bar.
/// Uses Primary Accent (#2F4A6D Light / #8FA8C8 Dark) for active tab with contrasting text,
/// and Muted Text (#5A6578 Light / #94A3B8 Dark) for inactive tabs with hover state.
class _NavTabPill extends StatefulWidget {
  final String label;
  final bool isSelected;
  final ChondrobinduThemeColors colors;
  final bool isDark;
  final VoidCallback onTap;

  const _NavTabPill({
    required this.label,
    required this.isSelected,
    required this.colors,
    required this.isDark,
    required this.onTap,
  });

  @override
  State<_NavTabPill> createState() => _NavTabPillState();
}

class _NavTabPillState extends State<_NavTabPill> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final active = widget.isSelected;
    final colors = widget.colors;

    // Active tab uses primary accent background with contrasting text:
    // Light: #2F4A6D bg with White text
    // Dark: #8FA8C8 bg with #171C24 dark text
    final Color activeBg = colors.primary;
    final Color activeText = widget.isDark ? const Color(0xFF171C24) : Colors.white;

    final Color inactiveText = _isHovered ? colors.textPrimary : colors.textMuted;
    final Color inactiveBg = _isHovered ? colors.surface.withValues(alpha: 0.7) : Colors.transparent;

    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: widget.onTap,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeInOut,
          padding: const EdgeInsets.symmetric(horizontal: 14.0, vertical: 6.0),
          decoration: BoxDecoration(
            color: active ? activeBg : inactiveBg,
            borderRadius: BorderRadius.circular(18.0),
            boxShadow: active
                ? [
                    BoxShadow(
                      color: colors.primary.withValues(alpha: 0.25),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    )
                  ]
                : null,
          ),
          child: Text(
            widget.label,
            style: GoogleFonts.plusJakartaSans(
              color: active ? activeText : inactiveText,
              fontSize: 13.0,
              fontWeight: active ? FontWeight.w600 : FontWeight.w500,
              letterSpacing: 0.1,
            ),
          ),
        ),
      ),
    );
  }
}

class _NavAlertItem {
  final String badge;
  final String title;
  final String subtitle;
  final bool isUrgent;
  final int targetTabIndex;

  const _NavAlertItem({
    required this.badge,
    required this.title,
    required this.subtitle,
    required this.isUrgent,
    required this.targetTabIndex,
  });
}

class _MatchedTopic {
  final String title;
  final String parentTitle;
  final String? chapterTitle;

  const _MatchedTopic({
    required this.title,
    required this.parentTitle,
    this.chapterTitle,
  });
}

class _QuickActionItem {
  final String title;
  final String subtitle;
  final String badge;
  final IconData icon;
  final VoidCallback onActivate;

  const _QuickActionItem({
    required this.title,
    required this.subtitle,
    required this.badge,
    required this.icon,
    required this.onActivate,
  });
}

/// Global Search Command Palette Dialog (`⌘K` / click)
class _GlobalSearchDialog extends ConsumerStatefulWidget {
  final ValueChanged<int>? onDestinationSelected;

  const _GlobalSearchDialog({this.onDestinationSelected});

  @override
  ConsumerState<_GlobalSearchDialog> createState() => _GlobalSearchDialogState();
}

class _GlobalSearchDialogState extends ConsumerState<_GlobalSearchDialog> {
  final TextEditingController _controller = TextEditingController();
  final FocusNode _dialogFocusNode = FocusNode();
  String _query = '';
  int _highlightedIndex = 0;

  @override
  void dispose() {
    _controller.dispose();
    _dialogFocusNode.dispose();
    super.dispose();
  }

  void _navigateToTab(int tabIndex) {
    Navigator.pop(context);
    widget.onDestinationSelected?.call(tabIndex);
    ref.read(navigationIndexProvider.notifier).state = tabIndex;
  }

  Widget _buildSectionHeader(String title, ChondrobinduThemeColors colors) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(
        title,
        style: GoogleFonts.jetBrainsMono(
          color: colors.textMuted,
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.8,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final profile = ref.watch(userProfileProvider);
    final courses = ref.watch(coursesStreamProvider).value ?? [];
    final subjects = ref.watch(activeSyllabusSubjectsStreamProvider).value ?? [];
    final assessments = ref.watch(allAssessmentsStreamProvider).value ??
        ref.watch(upcomingAssessmentsStreamProvider).value ?? [];
    final journalEntries = ref.watch(journalStreamProvider).value ?? [];
    final q = _query.trim().toLowerCase();

    final quickShortcuts = <_QuickActionItem>[
      _QuickActionItem(
        title: 'Home Dashboard',
        subtitle: 'Overview, streak, and active countdowns',
        badge: 'TAB 1',
        icon: Icons.home_outlined,
        onActivate: () => _navigateToTab(0),
      ),
      _QuickActionItem(
        title: profile.isUniversityStudent ? 'Courses & Syllabus' : 'Subjects & Syllabus',
        subtitle: 'Chapters, topics, and progress tracking',
        badge: 'TAB 2',
        icon: Icons.menu_book_rounded,
        onActivate: () => _navigateToTab(1),
      ),
      _QuickActionItem(
        title: 'Focus Timer Studio',
        subtitle: 'Deep work clock and ambient soundscapes',
        badge: 'TAB 3',
        icon: Icons.timer_outlined,
        onActivate: () => _navigateToTab(2),
      ),
      _QuickActionItem(
        title: 'Academic Planner & Routine',
        subtitle: 'Class schedule, exams, and assessments',
        badge: 'TAB 4',
        icon: Icons.calendar_month_outlined,
        onActivate: () => _navigateToTab(3),
      ),
      _QuickActionItem(
        title: 'Study Journal & Brain Dump',
        subtitle: 'Session logs and personal reflections',
        badge: 'TAB 5',
        icon: Icons.edit_note_rounded,
        onActivate: () => _navigateToTab(4),
      ),
      _QuickActionItem(
        title: 'Insights & Analytics',
        subtitle: profile.isUniversityStudent
            ? 'Focus trends, rigor matrix, and CGPA forecaster'
            : 'Focus trends, subject allocation, and rigor matrix',
        badge: 'TAB 6',
        icon: Icons.insights_rounded,
        onActivate: () => _navigateToTab(5),
      ),
      if (GroupsRemoteConfig.instance.groupsEnabled)
        _QuickActionItem(
          title: 'Open Study Groups',
          subtitle: 'Live peer timers, leaderboards, and focus circles',
          badge: 'G',
          icon: Icons.group_outlined,
          onActivate: () {
            Navigator.pop(context);
            GroupsSlideOverPanel.show(context);
          },
        ),
      _QuickActionItem(
        title: 'Profile & Preferences',
        subtitle: 'Academic track, theme, and cloud sync settings',
        badge: 'PREFS',
        icon: Icons.person_outline_rounded,
        onActivate: () {
          Navigator.pop(context);
          Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ProfileScreen()));
        },
      ),
    ];

    final matchedCourses = q.isEmpty
        ? <Course>[]
        : courses.where((c) =>
            c.code.toLowerCase().contains(q) ||
            c.title.toLowerCase().contains(q)).toList();

    final matchedSubjects = q.isEmpty
        ? <Subject>[]
        : subjects.where((s) => s.title.toLowerCase().contains(q)).toList();

    final matchedTopics = <_MatchedTopic>[];
    if (q.isNotEmpty) {
      for (final c in courses) {
        final rawData = c.rawData?['syllabusData'] ?? c.rawData?['syllabus'];
        if (rawData is List) {
          for (final item in rawData) {
            if (item is Map) {
              final node = SyllabusNode.fromMap(Map<String, dynamic>.from(item));
              void searchNode(SyllabusNode n, String? chTitle) {
                final currentCh = chTitle ?? (n.children.isNotEmpty ? n.title : null);
                if (n.title.toLowerCase().contains(q) && matchedTopics.length < 8) {
                  matchedTopics.add(_MatchedTopic(
                    title: n.title,
                    parentTitle: c.code.isNotEmpty ? c.code : c.title,
                    chapterTitle: currentCh != n.title ? currentCh : null,
                  ));
                }
                for (final child in n.children) {
                  searchNode(child, currentCh);
                }
              }
              searchNode(node, null);
            }
          }
        }
      }

      for (final s in subjects) {
        for (final ch in s.chapters) {
          if (ch.title.toLowerCase().contains(q) && matchedTopics.length < 8) {
            matchedTopics.add(_MatchedTopic(
              title: ch.title,
              parentTitle: s.title,
            ));
          }
          for (final sec in ch.sections) {
            if (sec.title.toLowerCase().contains(q) && matchedTopics.length < 8) {
              matchedTopics.add(_MatchedTopic(
                title: sec.title,
                parentTitle: s.title,
                chapterTitle: ch.title,
              ));
            }
          }
        }
      }
    }

    final matchedAssessments = q.isEmpty
        ? <Assessment>[]
        : assessments.where((a) =>
            a.name.toLowerCase().contains(q) ||
            a.courseCode.toLowerCase().contains(q) ||
            a.type.toLowerCase().contains(q)).take(8).toList();

    final matchedJournal = q.isEmpty
        ? <StudyJournalEntry>[]
        : journalEntries.where((j) =>
            j.title.toLowerCase().contains(q) ||
            (j.topicsCovered?.toLowerCase().contains(q) ?? false) ||
            j.content.toLowerCase().contains(q) ||
            (j.reflections?.toLowerCase().contains(q) ?? false)).take(8).toList();

    final List<VoidCallback> flatActions = q.isEmpty
        ? quickShortcuts.map((s) => s.onActivate).toList()
        : [
            ...matchedCourses.map((_) => () => _navigateToTab(1)),
            ...matchedSubjects.map((_) => () => _navigateToTab(1)),
            ...matchedTopics.map((_) => () => _navigateToTab(1)),
            ...matchedAssessments.map((_) => () => _navigateToTab(3)),
            ...matchedJournal.map((_) => () => _navigateToTab(4)),
          ];

    final int totalItems = flatActions.length;
    final int safeHighlighted = totalItems == 0 ? 0 : _highlightedIndex.clamp(0, totalItems - 1);

    final bool hasResults = matchedCourses.isNotEmpty ||
        matchedSubjects.isNotEmpty ||
        matchedTopics.isNotEmpty ||
        matchedAssessments.isNotEmpty ||
        matchedJournal.isNotEmpty;

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowDown): () {
          if (totalItems > 0) {
            setState(() => _highlightedIndex = (safeHighlighted + 1) % totalItems);
          }
        },
        const SingleActivator(LogicalKeyboardKey.arrowUp): () {
          if (totalItems > 0) {
            setState(() => _highlightedIndex = (safeHighlighted - 1 + totalItems) % totalItems);
          }
        },
        const SingleActivator(LogicalKeyboardKey.enter): () {
          if (totalItems > 0) {
            flatActions[safeHighlighted]();
          }
        },
      },
      child: Dialog(
        backgroundColor: colors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: colors.surfaceBorder, width: 1),
        ),
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 48),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600, maxHeight: 540),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Search Input Row
                Container(
                  decoration: BoxDecoration(
                    color: colors.recessed,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: colors.surfaceBorder, width: 1),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: Row(
                    children: [
                      Icon(Icons.search_rounded, color: colors.primary, size: 20),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: _controller,
                          autofocus: true,
                          style: GoogleFonts.plusJakartaSans(color: colors.textPrimary, fontSize: 14),
                          decoration: InputDecoration(
                            hintText: 'Search courses, subjects, topics, assessments, journal...',
                            hintStyle: GoogleFonts.plusJakartaSans(color: colors.textMuted, fontSize: 14),
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            fillColor: Colors.transparent,
                          ),
                          onChanged: (val) => setState(() {
                            _query = val;
                            _highlightedIndex = 0;
                          }),
                          onSubmitted: (_) {
                            if (totalItems > 0) {
                              flatActions[safeHighlighted]();
                            }
                          },
                        ),
                      ),
                      if (_query.isNotEmpty)
                        IconButton(
                          icon: Icon(Icons.close_rounded, color: colors.textMuted, size: 18),
                          onPressed: () {
                            _controller.clear();
                            setState(() {
                              _query = '';
                              _highlightedIndex = 0;
                            });
                          },
                        ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: colors.surface,
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: colors.surfaceBorder),
                        ),
                        child: Text(
                          'ESC',
                          style: GoogleFonts.jetBrainsMono(color: colors.textMuted, fontSize: 10),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 16),

                // Results or Zero-Query Quick Shortcuts
                Flexible(
                  child: q.isEmpty
                      ? ListView(
                          shrinkWrap: true,
                          children: [
                            _buildSectionHeader('QUICK NAVIGATION', colors),
                            ...List.generate(quickShortcuts.length, (idx) {
                              final item = quickShortcuts[idx];
                              final isHighlighted = idx == safeHighlighted;
                              return ListTile(
                                dense: true,
                                tileColor: isHighlighted ? colors.primary.withValues(alpha: 0.1) : null,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                leading: Icon(item.icon, color: colors.primary, size: 19),
                                title: Text(
                                  item.title,
                                  style: GoogleFonts.plusJakartaSans(
                                    color: colors.textPrimary,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 13,
                                  ),
                                ),
                                subtitle: Text(
                                  item.subtitle,
                                  style: GoogleFonts.plusJakartaSans(
                                    color: colors.textMuted,
                                    fontSize: 11.5,
                                  ),
                                ),
                                trailing: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: colors.recessed,
                                    borderRadius: BorderRadius.circular(5),
                                    border: Border.all(color: colors.surfaceBorder),
                                  ),
                                  child: Text(
                                    item.badge,
                                    style: GoogleFonts.jetBrainsMono(
                                      color: colors.textMuted,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                onTap: item.onActivate,
                              );
                            }),
                          ],
                        )
                      : !hasResults
                          ? Center(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(vertical: 36.0),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.search_off_rounded,
                                      color: colors.textMuted.withValues(alpha: 0.5),
                                      size: 36,
                                    ),
                                    const SizedBox(height: 10),
                                    Text(
                                      'No matching records found',
                                      style: GoogleFonts.plusJakartaSans(
                                        color: colors.textMuted,
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            )
                          : ListView(
                              shrinkWrap: true,
                              children: [
                                if (matchedCourses.isNotEmpty) ...[
                                  _buildSectionHeader('COURSES', colors),
                                  ...matchedCourses.map((c) => ListTile(
                                        dense: true,
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                        leading: Icon(Icons.school_outlined, color: colors.primary, size: 20),
                                        title: Text(
                                          '${c.code} • ${c.title}',
                                          style: GoogleFonts.plusJakartaSans(
                                              color: colors.textPrimary, fontWeight: FontWeight.w600, fontSize: 13),
                                        ),
                                        subtitle: Text(
                                          '${c.credits} Credits • ${c.courseType.displayName}',
                                          style: GoogleFonts.jetBrainsMono(color: colors.textMuted, fontSize: 11),
                                        ),
                                        onTap: () => _navigateToTab(1),
                                      )),
                                  const SizedBox(height: 12),
                                ],
                                if (matchedSubjects.isNotEmpty) ...[
                                  _buildSectionHeader('SUBJECTS', colors),
                                  ...matchedSubjects.map((s) => ListTile(
                                        dense: true,
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                        leading: Icon(Icons.menu_book_rounded, color: colors.secondary, size: 20),
                                        title: Text(
                                          s.title,
                                          style: GoogleFonts.plusJakartaSans(
                                              color: colors.textPrimary, fontWeight: FontWeight.w600, fontSize: 13),
                                        ),
                                        subtitle: Text(
                                          '${s.chapters.length} Chapters • Syllabus Subject',
                                          style: GoogleFonts.jetBrainsMono(color: colors.textMuted, fontSize: 11),
                                        ),
                                        onTap: () => _navigateToTab(1),
                                      )),
                                  const SizedBox(height: 12),
                                ],
                                if (matchedTopics.isNotEmpty) ...[
                                  _buildSectionHeader('SYLLABUS TOPICS', colors),
                                  ...matchedTopics.map((t) => ListTile(
                                        dense: true,
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                        leading: Icon(Icons.account_tree_outlined, color: colors.primary, size: 18),
                                        title: Text(
                                          t.title,
                                          style: GoogleFonts.plusJakartaSans(
                                              color: colors.textPrimary, fontWeight: FontWeight.w600, fontSize: 13),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        subtitle: Text(
                                          t.chapterTitle != null ? '${t.parentTitle} • ${t.chapterTitle}' : t.parentTitle,
                                          style: GoogleFonts.jetBrainsMono(color: colors.textMuted, fontSize: 11),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        onTap: () => _navigateToTab(1),
                                      )),
                                  const SizedBox(height: 12),
                                ],
                                if (matchedAssessments.isNotEmpty) ...[
                                  _buildSectionHeader('PLANNER & ASSESSMENTS', colors),
                                  ...matchedAssessments.map((a) => ListTile(
                                        dense: true,
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                        leading: Icon(Icons.assignment_outlined, color: colors.success, size: 20),
                                        title: Text(
                                          a.courseCode.isNotEmpty ? '${a.courseCode} — ${a.name}' : a.name,
                                          style: GoogleFonts.plusJakartaSans(
                                              color: colors.textPrimary, fontWeight: FontWeight.w600, fontSize: 13),
                                        ),
                                        subtitle: Text(
                                          a.date != null
                                              ? 'Date: ${a.date!.day}/${a.date!.month}/${a.date!.year} • Total Marks: ${a.totalMarks.toStringAsFixed(0)}'
                                              : 'Unscheduled • Total Marks: ${a.totalMarks.toStringAsFixed(0)}',
                                          style: GoogleFonts.jetBrainsMono(color: colors.textMuted, fontSize: 11),
                                        ),
                                        onTap: () => _navigateToTab(3),
                                      )),
                                  const SizedBox(height: 12),
                                ],
                                if (matchedJournal.isNotEmpty) ...[
                                  _buildSectionHeader('JOURNAL ENTRIES', colors),
                                  ...matchedJournal.map((j) => ListTile(
                                        dense: true,
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                        leading: Icon(Icons.edit_note_rounded, color: colors.secondary, size: 22),
                                        title: Text(
                                          j.title,
                                          style: GoogleFonts.plusJakartaSans(
                                              color: colors.textPrimary, fontWeight: FontWeight.w600, fontSize: 13),
                                        ),
                                        subtitle: Text(
                                          '${j.timestamp.day}/${j.timestamp.month}/${j.timestamp.year} • ${j.durationMinutes}m focus • ${j.topicsCovered ?? j.subjectOrCourseId}',
                                          style: GoogleFonts.jetBrainsMono(color: colors.textMuted, fontSize: 11),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        onTap: () => _navigateToTab(4),
                                      )),
                                ],
                              ],
                            ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
