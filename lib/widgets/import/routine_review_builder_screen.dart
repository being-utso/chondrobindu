import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/theme/app_colors.dart';
import '../../import/models/import_models.dart';
import '../../import/parsers/routine_parser.dart';
import '../../models/course_model.dart';
import '../../models/routine_slot_model.dart';

/// Routine Review & Manual Grid Builder Screen (College / HSC & University tracks).
///
/// Supports:
/// 1. Parsed Routine Review (split view: raw text vs editable parsed slots)
/// 2. Fast Manual Grid Builder (tap any Day × Time cell -> pick subject/course)
class RoutineReviewBuilderScreen extends StatefulWidget {
  final String initialRawText;
  final List<ParsedRoutineSlot>? initialSlots;
  final bool startInGridMode;
  final bool isUniversityTrack;
  final List<String> availableSubjectNames;
  final List<RoutineSlot> existingSlots;
  final Future<void> Function(List<RoutineSlot> finalSlots, bool replaceExisting) onSave;

  const RoutineReviewBuilderScreen({
    super.key,
    this.initialRawText = '',
    this.initialSlots,
    this.startInGridMode = false,
    required this.isUniversityTrack,
    required this.availableSubjectNames,
    required this.existingSlots,
    required this.onSave,
  });

  @override
  State<RoutineReviewBuilderScreen> createState() => _RoutineReviewBuilderScreenState();
}

class _RoutineReviewBuilderScreenState extends State<RoutineReviewBuilderScreen> {
  late bool _isGridMode;
  bool _replaceExisting = false;
  bool _isSaving = false;
  late List<ParsedRoutineSlot> _slots;

  // Standard BD academic week: Sat (6), Sun (7), Mon (1), Tue (2), Wed (3), Thu (4)
  static const List<int> _gridDays = [6, 7, 1, 2, 3, 4];
  static const List<String> _dayShortLabels = ['SAT', 'SUN', 'MON', 'TUE', 'WED', 'THU'];

  final List<({String start, String end})> _timeRows = [
    (start: '08:00 AM', end: '09:00 AM'),
    (start: '09:00 AM', end: '10:00 AM'),
    (start: '10:00 AM', end: '11:00 AM'),
    (start: '11:00 AM', end: '12:00 PM'),
    (start: '12:00 PM', end: '01:00 PM'),
    (start: '02:00 PM', end: '03:00 PM'),
    (start: '03:00 PM', end: '04:00 PM'),
  ];

  @override
  void initState() {
    super.initState();
    _isGridMode = widget.startInGridMode ||
        (widget.initialRawText.trim().isEmpty && (widget.initialSlots == null || widget.initialSlots!.isEmpty));
    if (widget.initialSlots != null && widget.initialSlots!.isNotEmpty) {
      _slots = List<ParsedRoutineSlot>.from(widget.initialSlots!);
    } else if (widget.initialRawText.trim().isNotEmpty) {
      _slots = RoutineParser.parseText(
        widget.initialRawText,
        knownSubjectNames: widget.availableSubjectNames,
      );
    } else {
      // Seed grid from existing slots when opening Manual Grid Builder directly
      _slots = widget.existingSlots
          .map((s) => ParsedRoutineSlot(
                id: s.id,
                dayOfWeek: s.dayOfWeek,
                startTime: s.startTime,
                endTime: s.endTime,
                courseCode: s.courseCode.isNotEmpty ? s.courseCode : s.courseTitle,
                courseTitle: s.courseTitle,
                room: s.room,
                teacher: s.teacherBadge ?? '',
                isLab: s.slotType == CourseType.sessional,
                confidence: ConfidenceLevel.high,
                isSelected: true,
              ))
          .toList();
    }
  }

  int get _selectedCount => _slots.where((s) => s.isSelected).length;

  ParsedRoutineSlot? _findCellSlot(int dayOfWeek, String startTime) {
    for (final s in _slots) {
      if (s.isSelected &&
          s.dayOfWeek == dayOfWeek &&
          s.startTime.toUpperCase() == startTime.toUpperCase()) {
        return s;
      }
    }
    return null;
  }

  Future<void> _openCellPicker(
    BuildContext context,
    int dayOfWeek,
    String startTime,
    String endTime,
    ChondrobinduThemeColors colors,
  ) async {
    final existing = _findCellSlot(dayOfWeek, startTime);
    final subjectCtrl = TextEditingController(text: existing?.courseCode ?? '');
    final roomCtrl = TextEditingController(text: existing?.room ?? '');
    bool isLab = existing?.isLab ?? false;

    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (dialogCtx, setModalState) => AlertDialog(
          backgroundColor: colors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: colors.surfaceBorder),
          ),
          title: Text(
            '${RoutineParser.dayLabel(dayOfWeek)} • $startTime',
            style: GoogleFonts.plusJakartaSans(
              color: colors.textPrimary,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          content: SizedBox(
            width: 380,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (widget.availableSubjectNames.isNotEmpty) ...[
                    Text(
                      widget.isUniversityTrack ? 'QUICK PICK COURSE' : 'QUICK PICK SUBJECT',
                      style: GoogleFonts.jetBrainsMono(
                        color: colors.textMuted,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: widget.availableSubjectNames.map((name) {
                        final selected = subjectCtrl.text.trim() == name;
                        return ChoiceChip(
                          label: Text(
                            name,
                            style: GoogleFonts.plusJakartaSans(
                              color: selected ? colors.primary : colors.textPrimary,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          selected: selected,
                          backgroundColor: colors.recessed,
                          selectedColor: colors.primary.withValues(alpha: 0.16),
                          side: BorderSide(color: selected ? colors.primary : colors.surfaceBorder),
                          onSelected: (_) {
                            setModalState(() => subjectCtrl.text = name);
                          },
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 14),
                  ],
                  TextField(
                    controller: subjectCtrl,
                    style: GoogleFonts.plusJakartaSans(color: colors.textPrimary, fontSize: 13.5),
                    decoration: InputDecoration(
                      labelText: widget.isUniversityTrack ? 'Course Code / Name' : 'Subject Name',
                      labelStyle: TextStyle(color: colors.textMuted, fontSize: 12.5),
                      filled: true,
                      fillColor: colors.recessed,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide(color: colors.surfaceBorder),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: roomCtrl,
                    style: GoogleFonts.plusJakartaSans(color: colors.textPrimary, fontSize: 13.5),
                    decoration: InputDecoration(
                      labelText: 'Room / Lab (Optional)',
                      labelStyle: TextStyle(color: colors.textMuted, fontSize: 12.5),
                      filled: true,
                      fillColor: colors.recessed,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide(color: colors.surfaceBorder),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: isLab,
                    activeColor: colors.primary,
                    title: Text(
                      widget.isUniversityTrack ? 'Lab / Sessional' : 'Practical',
                      style: GoogleFonts.plusJakartaSans(color: colors.textPrimary, fontSize: 13),
                    ),
                    onChanged: (v) => setModalState(() => isLab = v ?? false),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            if (existing != null)
              TextButton(
                onPressed: () => Navigator.pop(ctx, '__DELETE__'),
                child: const Text('Clear Cell', style: TextStyle(color: Color(0xFFEF4444))),
              ),
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text('Cancel', style: TextStyle(color: colors.textMuted)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: colors.primary, foregroundColor: colors.background),
              onPressed: () => Navigator.pop(ctx, '__SAVE__'),
              child: const Text('Apply'),
            ),
          ],
        ),
      ),
    );

    if (result == '__DELETE__' && existing != null) {
      setState(() {
        _slots.removeWhere((s) => s.id == existing.id);
      });
    } else if (result == '__SAVE__' && subjectCtrl.text.trim().isNotEmpty) {
      final code = subjectCtrl.text.trim();
      final room = roomCtrl.text.trim();
      setState(() {
        if (existing != null) {
          final idx = _slots.indexWhere((s) => s.id == existing.id);
          if (idx != -1) {
            _slots[idx] = existing.copyWith(
              courseCode: code,
              courseTitle: code,
              room: room,
              isLab: isLab,
            );
          }
        } else {
          _slots.add(ParsedRoutineSlot(
            id: 'grid_${dayOfWeek}_${startTime.replaceAll(' ', '')}_${DateTime.now().microsecondsSinceEpoch}',
            dayOfWeek: dayOfWeek,
            startTime: startTime,
            endTime: endTime,
            courseCode: code,
            courseTitle: code,
            room: room,
            isLab: isLab,
            confidence: ConfidenceLevel.high,
            isSelected: true,
          ));
        }
      });
    }
  }

  List<RoutineSlot> _buildFinalSlots() {
    final selected = _slots.where((s) => s.isSelected).map((s) {
      final slug = '${s.dayOfWeek}_${s.startTime}_${s.courseCode}'
          .toLowerCase()
          .replaceAll(RegExp(r'[^a-z0-9]'), '_');
      return RoutineSlot(
        id: slug,
        courseId: '',
        courseCode: s.courseCode,
        courseTitle: s.courseTitle.isNotEmpty ? s.courseTitle : s.courseCode,
        dayOfWeek: s.dayOfWeek,
        startTime: s.startTime,
        endTime: s.endTime,
        room: s.room,
        teacherBadge: s.teacher.isNotEmpty ? s.teacher : null,
        slotType: s.isLab ? CourseType.sessional : CourseType.theory,
      );
    }).toList();

    if (_replaceExisting || widget.existingSlots.isEmpty || _isGridMode && widget.initialRawText.trim().isEmpty) {
      return selected;
    }

    // Merge with existing slots without duplicating identical day+startTime+code
    final merged = List<RoutineSlot>.from(widget.existingSlots);
    for (final s in selected) {
      final exists = merged.any((m) =>
          m.dayOfWeek == s.dayOfWeek &&
          m.startTime.toUpperCase() == s.startTime.toUpperCase() &&
          m.courseCode.toLowerCase() == s.courseCode.toLowerCase());
      if (!exists) merged.add(s);
    }
    return merged;
  }

  Future<void> _handleSave() async {
    final finalSlots = _buildFinalSlots();
    setState(() => _isSaving = true);
    try {
      await widget.onSave(finalSlots, _replaceExisting);
      if (mounted) Navigator.of(context).pop(true);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isDesktop = MediaQuery.sizeOf(context).width >= 860;

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        backgroundColor: colors.surface,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: Icon(Icons.close_rounded, color: colors.textPrimary, size: 20),
          onPressed: () => Navigator.pop(context, false),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Routine Builder & Review',
              style: GoogleFonts.plusJakartaSans(
                color: colors.textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              '$_selectedCount class slots active',
              style: GoogleFonts.jetBrainsMono(
                color: colors.primary,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: colors.surfaceBorder),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: ElevatedButton.icon(
              onPressed: _isSaving ? null : _handleSave,
              style: ElevatedButton.styleFrom(
                backgroundColor: colors.primary,
                foregroundColor: isDark ? const Color(0xFF171C24) : const Color(0xFFF7F5F0),
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              icon: _isSaving
                  ? SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: isDark ? const Color(0xFF171C24) : const Color(0xFFF7F5F0),
                      ),
                    )
                  : const Icon(Icons.check_rounded, size: 17),
              label: Text(
                _isSaving ? 'Saving...' : 'Save Routine',
                style: GoogleFonts.plusJakartaSans(fontSize: 12.5, fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          // Mode Switcher Bar (Manual Grid Builder vs Parsed List Review)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              color: colors.surface,
              border: Border(bottom: BorderSide(color: colors.surfaceBorder)),
            ),
            child: Wrap(
              spacing: 10,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                ChoiceChip(
                  avatar: Icon(Icons.grid_on_rounded, size: 15, color: _isGridMode ? colors.primary : colors.textMuted),
                  label: Text('Manual Grid Builder', style: GoogleFonts.plusJakartaSans(fontSize: 12, fontWeight: FontWeight.w700)),
                  selected: _isGridMode,
                  backgroundColor: colors.recessed,
                  selectedColor: colors.primary.withValues(alpha: 0.16),
                  side: BorderSide(color: _isGridMode ? colors.primary : colors.surfaceBorder),
                  onSelected: (_) => setState(() => _isGridMode = true),
                ),
                ChoiceChip(
                  avatar: Icon(Icons.list_alt_rounded, size: 15, color: !_isGridMode ? colors.primary : colors.textMuted),
                  label: Text('Parsed Slots ($_selectedCount)', style: GoogleFonts.plusJakartaSans(fontSize: 12, fontWeight: FontWeight.w700)),
                  selected: !_isGridMode,
                  backgroundColor: colors.recessed,
                  selectedColor: colors.primary.withValues(alpha: 0.16),
                  side: BorderSide(color: !_isGridMode ? colors.primary : colors.surfaceBorder),
                  onSelected: (_) => setState(() => _isGridMode = false),
                ),
                if (widget.existingSlots.isNotEmpty && widget.initialRawText.trim().isNotEmpty)
                  FilterChip(
                    selected: _replaceExisting,
                    label: Text(
                      _replaceExisting ? 'Replace Existing' : 'Merge with Existing',
                      style: GoogleFonts.jetBrainsMono(
                        color: _replaceExisting ? colors.secondary : colors.primary,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    backgroundColor: colors.recessed,
                    selectedColor: colors.secondary.withValues(alpha: 0.16),
                    side: BorderSide(color: _replaceExisting ? colors.secondary : colors.surfaceBorder),
                    onSelected: (v) => setState(() => _replaceExisting = v),
                  ),
              ],
            ),
          ),
          Expanded(
            child: _isGridMode
                ? _buildManualGridBuilder(colors, isDark)
                : _buildParsedListReview(colors, isDark, isDesktop),
          ),
        ],
      ),
    );
  }

  Widget _buildManualGridBuilder(ChondrobinduThemeColors colors, bool isDark) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Tap any cell to assign a ${widget.isUniversityTrack ? 'course' : 'subject'}. Tap an occupied cell to edit or clear.',
            style: GoogleFonts.plusJakartaSans(color: colors.textMuted, fontSize: 12.5),
          ),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SizedBox(
              width: 780,
              child: Column(
                children: [
                  // Header Row
                  Row(
                    children: [
                      SizedBox(
                        width: 96,
                        child: Text(
                          'TIME',
                          style: GoogleFonts.jetBrainsMono(
                            color: colors.textMuted,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      ..._dayShortLabels.map((label) => Expanded(
                            child: Center(
                              child: Text(
                                label,
                                style: GoogleFonts.jetBrainsMono(
                                  color: colors.primary,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          )),
                    ],
                  ),
                  const SizedBox(height: 8),
                  // Time Slot Rows
                  ..._timeRows.map((row) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 96,
                            child: Text(
                              row.start,
                              style: GoogleFonts.jetBrainsMono(
                                color: colors.textMuted,
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          ..._gridDays.map((day) {
                            final cell = _findCellSlot(day, row.start);
                            final occupied = cell != null;
                            return Expanded(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 3),
                                child: InkWell(
                                  onTap: () => _openCellPicker(context, day, row.start, row.end, colors),
                                  borderRadius: BorderRadius.circular(8),
                                  child: Container(
                                    height: 54,
                                    padding: const EdgeInsets.all(6),
                                    decoration: BoxDecoration(
                                      color: occupied
                                          ? colors.primary.withValues(alpha: 0.16)
                                          : colors.surface,
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                        color: occupied ? colors.primary : colors.surfaceBorder,
                                      ),
                                    ),
                                    alignment: Alignment.center,
                                    child: occupied
                                        ? Column(
                                            mainAxisAlignment: MainAxisAlignment.center,
                                            children: [
                                              Text(
                                                cell.courseCode,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: GoogleFonts.jetBrainsMono(
                                                  color: colors.textPrimary,
                                                  fontSize: 10.5,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                              if (cell.room.isNotEmpty)
                                                Text(
                                                  cell.room,
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: GoogleFonts.jetBrainsMono(
                                                    color: colors.textMuted,
                                                    fontSize: 9.5,
                                                  ),
                                                ),
                                            ],
                                          )
                                        : Icon(
                                            Icons.add_rounded,
                                            size: 16,
                                            color: colors.textMuted.withValues(alpha: 0.4),
                                          ),
                                  ),
                                ),
                              ),
                            );
                          }),
                        ],
                      ),
                    );
                  }),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildParsedListReview(ChondrobinduThemeColors colors, bool isDark, bool isDesktop) {
    final listWidget = _slots.isEmpty
        ? Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                'No class slots parsed yet. Switch to Manual Grid Builder or paste a routine.',
                style: GoogleFonts.plusJakartaSans(color: colors.textMuted, fontSize: 13.5),
              ),
            ),
          )
        : ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: _slots.length,
            itemBuilder: (context, index) {
              final slot = _slots[index];
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: slot.isSelected ? colors.surface : colors.recessed.withValues(alpha: 0.6),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: colors.surfaceBorder),
                ),
                child: Row(
                  children: [
                    Checkbox(
                      value: slot.isSelected,
                      activeColor: colors.primary,
                      onChanged: (v) {
                        setState(() {
                          _slots[index] = slot.copyWith(isSelected: v ?? false);
                        });
                      },
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${RoutineParser.dayLabel(slot.dayOfWeek)} • ${slot.startTime} - ${slot.endTime}',
                            style: GoogleFonts.jetBrainsMono(
                              color: colors.primary,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            slot.courseTitle.isNotEmpty
                                ? '${slot.courseCode} — ${slot.courseTitle}'
                                : slot.courseCode,
                            style: GoogleFonts.plusJakartaSans(
                              color: slot.isSelected ? colors.textPrimary : colors.textMuted,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if (slot.room.isNotEmpty || slot.teacher.isNotEmpty)
                            Text(
                              [slot.room, slot.teacher].where((e) => e.isNotEmpty).join(' • '),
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
              );
            },
          );

    if (!isDesktop || widget.initialRawText.trim().isEmpty) {
      return listWidget;
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          flex: 4,
          child: Container(
            color: isDark ? const Color(0xFF13171E) : colors.recessed,
            padding: const EdgeInsets.all(16),
            child: SingleChildScrollView(
              child: SelectableText(
                widget.initialRawText,
                style: GoogleFonts.jetBrainsMono(color: colors.textPrimary, fontSize: 12, height: 1.5),
              ),
            ),
          ),
        ),
        Container(width: 1, color: colors.surfaceBorder),
        Expanded(flex: 6, child: listWidget),
      ],
    );
  }
}
