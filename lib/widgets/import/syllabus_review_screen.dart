import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/theme/app_colors.dart';
import '../../import/models/import_models.dart';
import '../../import/parsers/syllabus_parser.dart';
import '../../models/syllabus_node.dart';

/// Split-view Review Screen for on-device parsed course syllabi.
///
/// Desktop (>= 860px): Side-by-side Raw Text pane (left) and Parsed Tree Editor (right).
/// Mobile (< 860px): Tabbed/stacked Raw Text & Parsed Tree view.
class SyllabusReviewScreen extends StatefulWidget {
  final String rawText;
  final String courseCode;
  final String courseTitle;
  final List<SyllabusNode> existingNodes;
  final bool isOcrBeta;
  final Uint8List? ocrImageBytes;
  final Future<void> Function(List<SyllabusNode> resultNodes, bool replaceExisting) onSave;

  const SyllabusReviewScreen({
    super.key,
    required this.rawText,
    required this.courseCode,
    required this.courseTitle,
    required this.existingNodes,
    this.isOcrBeta = false,
    this.ocrImageBytes,
    required this.onSave,
  });

  @override
  State<SyllabusReviewScreen> createState() => _SyllabusReviewScreenState();
}

class _SyllabusReviewScreenState extends State<SyllabusReviewScreen> {
  bool _splitByComma = false;
  bool _replaceExisting = false;
  bool _isSaving = false;
  int _mobileTab = 1; // 0 = Raw Text, 1 = Parsed Tree (default to review tree)

  late List<ParsedImportItem> _items;
  bool _isFlatParagraph = false;

  @override
  void initState() {
    super.initState();
    _reparse();
  }

  void _reparse() {
    final parsed = SyllabusParser.parse(
      widget.rawText,
      options: SyllabusParseOptions(
        splitByComma: _splitByComma,
        fallbackCourseCode: widget.courseCode,
        fallbackCourseTitle: widget.courseTitle,
      ),
    );
    if (parsed.isEmpty) {
      _items = [];
      _isFlatParagraph = false;
    } else {
      // Flatten across parsed course blocks (for single-course view, usually 1 block)
      _items = parsed.expand((c) => c.items).toList();
      _isFlatParagraph = parsed.any((c) => c.isFlatParagraph);
    }
  }

  int get _selectedChapterCount =>
      _items.where((i) => i.isSelected && i.kind == ReviewLineKind.chapter).length;

  int get _selectedTopicCount =>
      _items.where((i) => i.isSelected && i.kind == ReviewLineKind.topic).length;

  List<ParsedImportItem> get _suggestedUnchecked => _items
      .where((i) => !i.isSelected && i.score >= 0.35 && i.cleanText.split(' ').length >= 2)
      .toList();

  void _checkSuggestedLines() {
    setState(() {
      _items = _items.map((item) {
        if (!item.isSelected && item.score >= 0.35 && item.cleanText.split(' ').length >= 2) {
          return item.copyWith(
            isSelected: true,
            kind: item.kind == ReviewLineKind.ignore ? ReviewLineKind.topic : item.kind,
          );
        }
        return item;
      }).toList();
    });
  }

  void _cycleKind(int index) {
    final item = _items[index];
    final ReviewLineKind nextKind;
    final bool nextSelected;
    switch (item.kind) {
      case ReviewLineKind.topic:
        nextKind = ReviewLineKind.chapter;
        nextSelected = true;
      case ReviewLineKind.chapter:
        nextKind = ReviewLineKind.ignore;
        nextSelected = false;
      case ReviewLineKind.ignore:
        nextKind = ReviewLineKind.topic;
        nextSelected = true;
    }
    setState(() {
      _items[index] = item.copyWith(kind: nextKind, isSelected: nextSelected);
    });
  }

  void _mergeWithPrevious(int index) {
    if (index <= 0) return;
    final prev = _items[index - 1];
    final curr = _items[index];
    final mergedText = '${prev.cleanText} ${curr.cleanText}'.trim();
    setState(() {
      _items[index - 1] = prev.copyWith(cleanText: mergedText, rawText: '${prev.rawText}\n${curr.rawText}');
      _items.removeAt(index);
    });
  }

  void _splitItem(int index) {
    final item = _items[index];
    final parts = item.cleanText
        .split(RegExp(r'\s*[,;]\s*|\s+and\s+'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    if (parts.length <= 1) return;

    setState(() {
      final newItems = <ParsedImportItem>[];
      for (int i = 0; i < parts.length; i++) {
        newItems.add(ParsedImportItem(
          id: '${item.id}_split_$i',
          rawText: parts[i],
          cleanText: parts[i],
          kind: ReviewLineKind.topic,
          isSelected: item.isSelected,
          score: item.score,
          confidence: item.confidence,
          inTopicZone: item.inTopicZone,
          reasonHint: 'Split from compound line',
        ));
      }
      _items.removeAt(index);
      _items.insertAll(index, newItems);
    });
  }

  Future<void> _editItemText(int index, ChondrobinduThemeColors colors) async {
    final item = _items[index];
    final ctrl = TextEditingController(text: item.cleanText);
    final updated = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: colors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: colors.surfaceBorder),
        ),
        title: Text(
          'Edit Item Text',
          style: GoogleFonts.plusJakartaSans(color: colors.textPrimary, fontSize: 16, fontWeight: FontWeight.w700),
        ),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          maxLines: 3,
          style: GoogleFonts.plusJakartaSans(color: colors.textPrimary, fontSize: 13.5),
          decoration: InputDecoration(
            filled: true,
            fillColor: colors.recessed,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide(color: colors.surfaceBorder),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('Cancel', style: TextStyle(color: colors.textMuted)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: colors.primary, foregroundColor: colors.background),
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('Update'),
          ),
        ],
      ),
    );
    if (updated != null && updated.isNotEmpty) {
      setState(() {
        _items[index] = item.copyWith(cleanText: updated);
      });
    }
  }

  void _groupIntoChaptersEveryN(int groupSize) {
    final selectedTopics = _items
        .where((i) => i.isSelected && i.kind == ReviewLineKind.topic)
        .toList();
    final ignoredItems = _items
        .where((i) => !i.isSelected || i.kind == ReviewLineKind.ignore)
        .toList();
    if (selectedTopics.isEmpty) return;

    final List<ParsedImportItem> regrouped = [];
    int chNum = 1;
    for (int i = 0; i < selectedTopics.length; i++) {
      if (i % groupSize == 0) {
        regrouped.add(ParsedImportItem(
          id: 'grouped_ch_$chNum',
          rawText: 'Chapter $chNum',
          cleanText: 'Chapter $chNum',
          kind: ReviewLineKind.chapter,
          isSelected: true,
          score: 0.90,
          confidence: ConfidenceLevel.high,
          reasonHint: 'Auto-grouped chapter',
        ));
        chNum++;
      }
      regrouped.add(selectedTopics[i]);
    }
    regrouped.addAll(ignoredItems);

    setState(() {
      _items = regrouped;
      _isFlatParagraph = false;
    });
  }

  /// Builds the final [SyllabusNode] tree with deterministic stable IDs (`courseCode.chN.tN`),
  /// preserving completion status for any matching existing nodes.
  List<SyllabusNode> _buildImportedTree() {
    final Map<String, bool> existingCompletionById = {};
    final Map<String, bool> existingCompletionByTitle = {};

    void indexExisting(SyllabusNode node) {
      existingCompletionById[node.id] = node.isCompleted;
      existingCompletionByTitle[node.title.toLowerCase().trim()] = node.isCompleted;
      for (final c in node.children) {
        indexExisting(c);
      }
    }

    for (final n in widget.existingNodes) {
      indexExisting(n);
    }

    final List<SyllabusNode> chapters = [];
    String currentChapterTitle = widget.courseTitle.isNotEmpty ? widget.courseTitle : 'Course Topics';
    List<ParsedImportItem> currentTopics = [];

    void flushChapter() {
      if (currentTopics.isEmpty) return;
      final chIdx = chapters.length;
      final chId = SyllabusParser.stableChapterId(widget.courseCode, chIdx);
      final List<SyllabusNode> topicNodes = [];

      for (int tIdx = 0; tIdx < currentTopics.length; tIdx++) {
        final tItem = currentTopics[tIdx];
        final tId = SyllabusParser.stableTopicId(widget.courseCode, chIdx, tIdx);
        final wasDone = existingCompletionById[tId] ??
            existingCompletionByTitle[tItem.cleanText.toLowerCase().trim()] ??
            false;
        topicNodes.add(SyllabusNode(
          id: tId,
          title: tItem.cleanText,
          isLeaf: true,
          isCompleted: wasDone,
        ));
      }

      final chNode = SyllabusNode(
        id: chId,
        title: currentChapterTitle,
        isLeaf: false,
        children: topicNodes,
      )..updateHierarchicalCompletion();

      chapters.add(chNode);
      currentTopics = [];
    }

    for (final item in _items) {
      if (!item.isSelected || item.kind == ReviewLineKind.ignore) continue;
      if (item.kind == ReviewLineKind.chapter) {
        flushChapter();
        currentChapterTitle = item.cleanText;
      } else {
        currentTopics.add(item);
      }
    }
    flushChapter();

    return chapters;
  }

  List<SyllabusNode> _computeFinalNodes() {
    final imported = _buildImportedTree();
    if (_replaceExisting || widget.existingNodes.isEmpty) {
      return imported;
    }
    return SyllabusNode.appendImportedNodes(
      existingNodes: widget.existingNodes,
      importedNodes: imported,
    ).nodes;
  }

  Future<void> _handleSave() async {
    final finalNodes = _computeFinalNodes();
    if (finalNodes.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: Color(0xFFEF4444),
          content: Text('Select at least one chapter or topic before saving.'),
        ),
      );
      return;
    }

    setState(() => _isSaving = true);
    try {
      await widget.onSave(finalNodes, _replaceExisting);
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

    final int newTopicCount = _selectedTopicCount;
    final int existingTopicCount = widget.existingNodes.fold<int>(0, (acc, n) => acc + n.totalLeafCount);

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
              'Review Parsed Syllabus',
              style: GoogleFonts.plusJakartaSans(
                color: colors.textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              '${widget.courseCode} • $_selectedTopicCount topics in $_selectedChapterCount ${_selectedChapterCount == 1 ? 'chapter' : 'chapters'}',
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
              onPressed: _isSaving || _selectedTopicCount == 0 ? null : _handleSave,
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
                _isSaving ? 'Saving...' : 'Save Syllabus',
                style: GoogleFonts.plusJakartaSans(fontSize: 12.5, fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          // Top Toolbar: Merge/Replace diff, Comma toggle, Group into chapters, Check suggested
          _buildTopToolbar(colors, isDark, newTopicCount, existingTopicCount),
          if (!isDesktop)
            Container(
              color: colors.surface,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: [
                  Expanded(
                    child: _buildMobileTabButton(
                      label: 'Parsed Tree ($_selectedTopicCount)',
                      active: _mobileTab == 1,
                      colors: colors,
                      onTap: () => setState(() => _mobileTab = 1),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _buildMobileTabButton(
                      label: 'Raw Text',
                      active: _mobileTab == 0,
                      colors: colors,
                      onTap: () => setState(() => _mobileTab = 0),
                    ),
                  ),
                ],
              ),
            ),
          Expanded(
            child: isDesktop
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        flex: 4,
                        child: _buildRawTextPane(colors, isDark),
                      ),
                      Container(width: 1, color: colors.surfaceBorder),
                      Expanded(
                        flex: 6,
                        child: _buildParsedTreePane(colors, isDark),
                      ),
                    ],
                  )
                : (_mobileTab == 0
                    ? _buildRawTextPane(colors, isDark)
                    : _buildParsedTreePane(colors, isDark)),
          ),
        ],
      ),
    );
  }

  Widget _buildMobileTabButton({
    required String label,
    required bool active,
    required ChondrobinduThemeColors colors,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: active ? colors.primary.withValues(alpha: 0.16) : colors.recessed,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: active ? colors.primary : colors.surfaceBorder),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: GoogleFonts.plusJakartaSans(
            color: active ? colors.primary : colors.textMuted,
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }

  Widget _buildTopToolbar(
    ChondrobinduThemeColors colors,
    bool isDark,
    int newTopicCount,
    int existingTopicCount,
  ) {
    final suggestedCount = _suggestedUnchecked.length;
    return Container(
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
          // Opt-in Comma Splitting Toggle
          FilterChip(
            selected: _splitByComma,
            label: Text(
              'Split by comma',
              style: GoogleFonts.plusJakartaSans(
                color: _splitByComma ? colors.primary : colors.textMuted,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            backgroundColor: colors.recessed,
            selectedColor: colors.primary.withValues(alpha: 0.16),
            side: BorderSide(color: _splitByComma ? colors.primary : colors.surfaceBorder),
            onSelected: (val) {
              setState(() {
                _splitByComma = val;
                _reparse();
              });
            },
          ),

          // Group into chapters option (helpful for flat paragraphs)
          if (_isFlatParagraph || _selectedChapterCount <= 1)
            ActionChip(
              avatar: Icon(Icons.folder_copy_outlined, size: 15, color: colors.secondary),
              label: Text(
                'Group into chapters',
                style: GoogleFonts.plusJakartaSans(
                  color: colors.textPrimary,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              backgroundColor: colors.recessed,
              side: BorderSide(color: colors.surfaceBorder),
              onPressed: () => _groupIntoChaptersEveryN(5),
            ),

          // "Check these N lines" shortcut
          if (suggestedCount > 0)
            ActionChip(
              avatar: Icon(Icons.playlist_add_check_rounded, size: 16, color: colors.primary),
              label: Text(
                'Check these $suggestedCount lines',
                style: GoogleFonts.jetBrainsMono(
                  color: colors.primary,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              backgroundColor: colors.primary.withValues(alpha: 0.12),
              side: BorderSide(color: colors.primary.withValues(alpha: 0.4)),
              onPressed: _checkSuggestedLines,
            ),

          // Merge vs Replace Diff when existing syllabus data exists
          if (existingTopicCount > 0) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: colors.recessed,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: colors.surfaceBorder),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _diffModePill(
                    label: 'Merge (+$newTopicCount)',
                    active: !_replaceExisting,
                    colors: colors,
                    onTap: () => setState(() => _replaceExisting = false),
                  ),
                  const SizedBox(width: 4),
                  _diffModePill(
                    label: 'Replace (-$existingTopicCount / +$newTopicCount)',
                    active: _replaceExisting,
                    colors: colors,
                    isDestructive: true,
                    onTap: () => setState(() => _replaceExisting = true),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _diffModePill({
    required String label,
    required bool active,
    required ChondrobinduThemeColors colors,
    required VoidCallback onTap,
    bool isDestructive = false,
  }) {
    final activeColor = isDestructive ? colors.secondary : colors.primary;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: active ? activeColor.withValues(alpha: 0.18) : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          label,
          style: GoogleFonts.jetBrainsMono(
            color: active ? activeColor : colors.textMuted,
            fontSize: 11,
            fontWeight: active ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ),
    );
  }

  Widget _buildRawTextPane(ChondrobinduThemeColors colors, bool isDark) {
    return Container(
      color: isDark ? const Color(0xFF13171E) : colors.recessed,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.isOcrBeta ? 'RAW OCR TEXT (BETA • ENGLISH ONLY)' : 'RAW INPUT SOURCE',
            style: GoogleFonts.jetBrainsMono(
              color: widget.isOcrBeta ? colors.secondary : colors.textMuted,
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.8,
            ),
          ),
          if (widget.ocrImageBytes != null) ...[
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.memory(
                widget.ocrImageBytes!,
                height: 110,
                width: double.infinity,
                fit: BoxFit.cover,
              ),
            ),
          ],
          const SizedBox(height: 10),
          Expanded(
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: colors.surfaceBorder),
              ),
              child: SingleChildScrollView(
                child: SelectableText(
                  widget.rawText,
                  style: GoogleFonts.jetBrainsMono(
                    color: colors.textPrimary,
                    fontSize: 12,
                    height: 1.55,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildParsedTreePane(ChondrobinduThemeColors colors, bool isDark) {
    if (_items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'No lines could be extracted. Try pasting formatted syllabus text.',
            style: GoogleFonts.plusJakartaSans(color: colors.textMuted, fontSize: 13.5),
          ),
        ),
      );
    }

    return ReorderableListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      buildDefaultDragHandles: false,
      itemCount: _items.length,
      onReorderItem: (oldIndex, newIndex) {
        setState(() {
          final item = _items.removeAt(oldIndex);
          _items.insert(newIndex, item);
        });
      },
      itemBuilder: (context, index) {
        final item = _items[index];
        final isChapter = item.kind == ReviewLineKind.chapter && item.isSelected;
        final isIgnored = !item.isSelected || item.kind == ReviewLineKind.ignore;
        final canSplit = item.cleanText.contains(',') ||
            item.cleanText.contains(';') ||
            item.cleanText.contains(' and ');

        final Color confColor = switch (item.confidence) {
          ConfidenceLevel.high => colors.success,
          ConfidenceLevel.medium => colors.primary,
          ConfidenceLevel.low => colors.textMuted,
        };
        final String confLabel = switch (item.confidence) {
          ConfidenceLevel.high => 'HIGH',
          ConfidenceLevel.medium => 'MED',
          ConfidenceLevel.low => 'LOW',
        };

        return Container(
          key: ValueKey('${item.id}_$index'),
          margin: EdgeInsets.only(
            bottom: 8,
            left: isChapter ? 0 : 18,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: isIgnored
                ? colors.recessed.withValues(alpha: 0.6)
                : (isChapter ? colors.primary.withValues(alpha: 0.12) : colors.surface),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isChapter
                  ? colors.primary.withValues(alpha: 0.45)
                  : colors.surfaceBorder,
            ),
          ),
          child: Row(
            children: [
              ReorderableDragStartListener(
                index: index,
                child: Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Icon(Icons.drag_indicator_rounded, color: colors.textMuted, size: 18),
                ),
              ),
              Checkbox(
                value: item.isSelected,
                activeColor: colors.primary,
                onChanged: (val) {
                  setState(() {
                    final checked = val ?? false;
                    _items[index] = item.copyWith(
                      isSelected: checked,
                      kind: checked && item.kind == ReviewLineKind.ignore
                          ? ReviewLineKind.topic
                          : item.kind,
                    );
                  });
                },
              ),
              Expanded(
                child: InkWell(
                  onTap: () => _editItemText(index, colors),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.cleanText,
                        style: GoogleFonts.plusJakartaSans(
                          color: isIgnored ? colors.textMuted : colors.textPrimary,
                          fontSize: isChapter ? 14 : 13,
                          fontWeight: isChapter ? FontWeight.w700 : FontWeight.w500,
                          decoration: isIgnored ? TextDecoration.lineThrough : null,
                        ),
                      ),
                      if (item.reasonHint != null)
                        Text(
                          item.reasonHint!,
                          style: GoogleFonts.jetBrainsMono(
                            color: colors.textMuted,
                            fontSize: 10,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 6),
              // Confidence hint pill
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: confColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  confLabel,
                  style: GoogleFonts.jetBrainsMono(
                    color: confColor,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              // Tap-to-reclassify pill (Topic / Chapter / Ignore)
              InkWell(
                onTap: () => _cycleKind(index),
                borderRadius: BorderRadius.circular(6),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: colors.recessed,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: colors.surfaceBorder),
                  ),
                  child: Text(
                    item.kind.name.toUpperCase(),
                    style: GoogleFonts.jetBrainsMono(
                      color: isChapter ? colors.primary : colors.textPrimary,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              if (index > 0)
                IconButton(
                  tooltip: 'Merge with previous',
                  icon: Icon(Icons.merge_type_rounded, size: 17, color: colors.textMuted),
                  visualDensity: VisualDensity.compact,
                  onPressed: () => _mergeWithPrevious(index),
                ),
              if (canSplit)
                IconButton(
                  tooltip: 'Split line',
                  icon: Icon(Icons.call_split_rounded, size: 17, color: colors.secondary),
                  visualDensity: VisualDensity.compact,
                  onPressed: () => _splitItem(index),
                ),
            ],
          ),
        );
      },
    );
  }
}
