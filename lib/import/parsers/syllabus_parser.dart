import '../config/parser_rules.dart';
import '../models/import_models.dart';

/// Pure-Dart, on-device University syllabus parser.
///
/// Pipeline:
///   raw text -> normalize -> split into course blocks -> detect topic zone
///   -> split into candidate lines -> score for topic-likeness -> build tree.
///
/// Never silently deletes lines: low-score/noise lines are preserved with
/// `isSelected: false` and `ReviewLineKind.ignore` so the Review screen can
/// display them greyed out and unchecked.
class SyllabusParser {
  const SyllabusParser._();

  /// Normalizes Unicode whitespace, Bangla digits, and dashes.
  static String normalizeText(String input) {
    var out = input.replaceAll('\r\n', '\n').replaceAll('\r', '\n');

    // Convert Bangla digits (০-৯) to ASCII digits (0-9)
    ParserRules.banglaDigits.forEach((bn, en) {
      out = out.replaceAll(bn, en);
    });

    // Normalize dashes (en-dash, em-dash, minus) to ASCII hyphen
    out = out.replaceAll(RegExp(r'[–—−]'), '-');

    // Normalize non-breaking spaces & zero-width chars
    out = out.replaceAll('\u00A0', ' ').replaceAll(RegExp(r'[\u200B-\u200D\uFEFF]'), '');

    // Collapse multiple spaces/tabs on each line while preserving newlines
    final lines = out.split('\n').map((l) => l.replaceAll(RegExp(r'[ \t]+'), ' ').trim()).toList();
    return lines.join('\n').trim();
  }

  /// Parses raw pasted/extracted text into one or more [ParsedCourseSyllabus] blocks.
  static List<ParsedCourseSyllabus> parse(
    String rawText, {
    SyllabusParseOptions options = const SyllabusParseOptions(),
  }) {
    final normalized = normalizeText(rawText);
    if (normalized.isEmpty) return const [];

    final rawLines = normalized.split('\n');
    final courseBlocks = _splitIntoCourseBlocks(rawLines, options);

    return courseBlocks.map((block) => _parseCourseBlock(block, options)).toList();
  }

  /// Generates a stable, deterministic node ID such as `eee101.ch1` or `eee101.ch1.t2`.
  static String stableChapterId(String courseCode, int chapterIndex) {
    final slug = _slugifyCourseCode(courseCode);
    return '$slug.ch${chapterIndex + 1}';
  }

  static String stableTopicId(String courseCode, int chapterIndex, int topicIndex) {
    final slug = _slugifyCourseCode(courseCode);
    return '$slug.ch${chapterIndex + 1}.t${topicIndex + 1}';
  }

  static String _slugifyCourseCode(String courseCode) {
    final cleaned = courseCode.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    return cleaned.isEmpty ? 'course' : cleaned;
  }

  static List<_RawCourseBlock> _splitIntoCourseBlocks(
    List<String> lines,
    SyllabusParseOptions options,
  ) {
    final List<_RawCourseBlock> blocks = [];
    String? currentCode;
    String currentTitle = '';
    double? currentCredits;
    List<String> currentLines = [];

    for (final line in lines) {
      if (line.isEmpty) {
        if (currentLines.isNotEmpty) currentLines.add('');
        continue;
      }

      final match = ParserRules.courseCodePattern.firstMatch(line);
      // Treat as a new course anchor if the course code appears near the start of a header-like line
      // and isn't just an inline reference (e.g. "Prerequisites: EEE 101")
      final isHeaderAnchor = match != null &&
          match.start <= 12 &&
          !_isNoiseLine(line) &&
          !line.toLowerCase().contains('prerequisite');

      if (isHeaderAnchor) {
        final foundCode = '${match.group(1)!.toUpperCase()} ${match.group(2)!.toUpperCase()}';
        // Avoid splitting on the exact same course code repeated inside its own block
        if (currentCode != null && foundCode == currentCode && currentLines.length < 4) {
          currentLines.add(line);
          continue;
        }

        if (currentCode != null || currentLines.any((l) => l.trim().isNotEmpty)) {
          blocks.add(_RawCourseBlock(
            courseCode: currentCode ?? (options.fallbackCourseCode ?? 'COURSE 101'),
            courseTitle: currentTitle.isNotEmpty
                ? currentTitle
                : (options.fallbackCourseTitle ?? 'Course Syllabus'),
            credits: currentCredits,
            lines: currentLines,
          ));
        }

        currentCode = foundCode;
        currentCredits = _extractCredits(line);
        currentTitle = _extractCourseTitle(line, match.end);
        currentLines = [];
      } else {
        currentLines.add(line);
      }
    }

    if (currentCode != null || currentLines.any((l) => l.trim().isNotEmpty)) {
      blocks.add(_RawCourseBlock(
        courseCode: currentCode ?? (options.fallbackCourseCode ?? 'COURSE 101'),
        courseTitle: currentTitle.isNotEmpty
            ? currentTitle
            : (options.fallbackCourseTitle ?? 'Course Syllabus'),
        credits: currentCredits,
        lines: currentLines,
      ));
    }

    return blocks;
  }

  static double? _extractCredits(String line) {
    final m = ParserRules.creditPattern.firstMatch(line);
    if (m == null) return null;
    final raw = m.group(1) ?? m.group(2);
    return raw != null ? double.tryParse(raw) : null;
  }

  static String _extractCourseTitle(String line, int codeEnd) {
    var rest = line.substring(codeEnd).trim();
    rest = rest.replaceFirst(RegExp(r'^[:\-–|]+\s*'), '');
    rest = rest.replaceAll(ParserRules.creditPattern, '');
    rest = rest.replaceAll(RegExp(r'\(\s*\)'), '').trim();
    rest = rest.replaceAll(RegExp(r'[,;\-|]+$'), '').trim();
    return rest;
  }

  static ParsedCourseSyllabus _parseCourseBlock(
    _RawCourseBlock block,
    SyllabusParseOptions options,
  ) {
    final nonEmptyLines = block.lines.where((l) => l.trim().isNotEmpty).toList();
    if (nonEmptyLines.isEmpty) {
      return ParsedCourseSyllabus(
        courseCode: block.courseCode,
        courseTitle: block.courseTitle,
        credits: block.credits,
        items: const [],
      );
    }

    // Detect if explicit topic-zone start headings exist
    final hasExplicitStart = nonEmptyLines.any((l) => _matchesHeading(l, ParserRules.topicZoneStartHeadings));
    bool inTopicZone = !hasExplicitStart;
    bool hitStopZone = false;

    final List<ParsedImportItem> items = [];
    int itemCounter = 0;
    int explicitChaptersFound = 0;

    for (final rawLine in nonEmptyLines) {
      final line = rawLine.trim();

      if (_matchesHeading(line, ParserRules.topicZoneStartHeadings)) {
        inTopicZone = true;
        hitStopZone = false;
        items.add(ParsedImportItem(
          id: 'item_${itemCounter++}',
          rawText: rawLine,
          cleanText: line,
          kind: ReviewLineKind.ignore,
          isSelected: false,
          score: 0.15,
          confidence: ConfidenceLevel.low,
          inTopicZone: false,
          reasonHint: 'Section header',
        ));
        continue;
      }

      if (_matchesHeading(line, ParserRules.topicZoneStopHeadings)) {
        inTopicZone = false;
        hitStopZone = true;
        items.add(ParsedImportItem(
          id: 'item_${itemCounter++}',
          rawText: rawLine,
          cleanText: line,
          kind: ReviewLineKind.ignore,
          isSelected: false,
          score: 0.10,
          confidence: ConfidenceLevel.low,
          inTopicZone: false,
          reasonHint: 'Excluded section (References/Grading/Instructor)',
        ));
        continue;
      }

      if (!inTopicZone || hitStopZone) {
        items.add(ParsedImportItem(
          id: 'item_${itemCounter++}',
          rawText: rawLine,
          cleanText: line,
          kind: ReviewLineKind.ignore,
          isSelected: false,
          score: 0.15,
          confidence: ConfidenceLevel.low,
          inTopicZone: false,
          reasonHint: hitStopZone ? 'After syllabus end heading' : 'Header / metadata',
        ));
        continue;
      }

      // Inside topic zone: check if line is a chapter/unit heading
      final chapterTitle = _tryExtractChapterHeading(line);
      if (chapterTitle != null && !_isNoiseLine(line)) {
        explicitChaptersFound++;
        items.add(ParsedImportItem(
          id: 'item_${itemCounter++}',
          rawText: rawLine,
          cleanText: chapterTitle,
          kind: ReviewLineKind.chapter,
          isSelected: true,
          score: 0.90,
          confidence: ConfidenceLevel.high,
          inTopicZone: true,
          reasonHint: 'Unit / Chapter heading',
        ));
        continue;
      }

      // Check if line has a "Chapter Title: topic1; topic2" pattern
      final colonIdx = line.indexOf(':');
      if (colonIdx > 2 && colonIdx < 48 && !_isNoiseLine(line)) {
        final left = _stripListPrefix(line.substring(0, colonIdx).trim());
        final right = line.substring(colonIdx + 1).trim();
        if (left.isNotEmpty && right.isNotEmpty && left.split(' ').length <= 6) {
          explicitChaptersFound++;
          items.add(ParsedImportItem(
            id: 'item_${itemCounter++}',
            rawText: left,
            cleanText: left,
            kind: ReviewLineKind.chapter,
            isSelected: true,
            score: 0.85,
            confidence: ConfidenceLevel.high,
            inTopicZone: true,
            reasonHint: 'Chapter heading before colon',
          ));
          final subTopics = _splitCandidateTopics(right, splitByComma: options.splitByComma);
          for (final t in subTopics) {
            items.add(_scoreCandidateTopic(
              id: 'item_${itemCounter++}',
              rawText: t,
              inTopicZone: true,
            ));
          }
          continue;
        }
      }

      // Otherwise split line into topic candidates (bullets, semicolons, periods, optional commas)
      if (_isNoiseLine(line)) {
        items.add(_scoreCandidateTopic(
          id: 'item_${itemCounter++}',
          rawText: line,
          inTopicZone: true,
        ));
      } else {
        final segments = _splitCandidateTopics(line, splitByComma: options.splitByComma);
        for (final seg in segments) {
          items.add(_scoreCandidateTopic(
            id: 'item_${itemCounter++}',
            rawText: seg,
            inTopicZone: true,
          ));
        }
      }
    }

    // If no explicit chapters were detected, insert one default chapter for the course
    // so the tree is always course -> chapter -> topic, and mark isFlatParagraph = true.
    final bool isFlat = explicitChaptersFound == 0 &&
        items.any((i) => i.isSelected && i.kind == ReviewLineKind.topic);

    final List<ParsedImportItem> finalItems = [];
    if (isFlat) {
      finalItems.add(ParsedImportItem(
        id: 'item_flat_ch0',
        rawText: block.courseTitle,
        cleanText: block.courseTitle.isNotEmpty && block.courseTitle != 'Course Syllabus'
            ? block.courseTitle
            : 'Course Topics',
        kind: ReviewLineKind.chapter,
        isSelected: true,
        score: 0.80,
        confidence: ConfidenceLevel.medium,
        inTopicZone: true,
        reasonHint: 'Auto-grouped chapter (flat syllabus)',
      ));
    }
    finalItems.addAll(items);

    return ParsedCourseSyllabus(
      courseCode: block.courseCode,
      courseTitle: block.courseTitle,
      credits: block.credits,
      items: finalItems,
      isFlatParagraph: isFlat,
    );
  }

  static bool _matchesHeading(String line, List<String> headings) {
    final cleaned = line.toLowerCase().replaceAll(RegExp(r'[:.\-–\s]+$'), '').trim();
    return headings.any((h) => cleaned == h || cleaned.startsWith('$h:'));
  }

  static String? _tryExtractChapterHeading(String line) {
    final m = ParserRules.chapterHeadingPattern.firstMatch(line);
    if (m != null) {
      final trailing = m.group(1)?.trim();
      if (trailing != null && trailing.isNotEmpty) {
        return trailing;
      }
      return line.replaceAll(RegExp(r'[:\-–]+$'), '').trim();
    }
    return null;
  }

  static List<String> _splitCandidateTopics(String line, {required bool splitByComma}) {
    // 1. Split by semicolons first
    final semiParts = line.split(RegExp(r'\s*;\s*'));
    final List<String> periodParts = [];

    // 2. Split by sentence periods (avoiding abbreviations like Dr., e.g., i.e., and decimal numbers)
    for (final part in semiParts) {
      final split = _splitBySentencePeriods(part);
      periodParts.addAll(split);
    }

    // 3. Optional comma splitting (opt-in toggle)
    final List<String> result = [];
    for (final p in periodParts) {
      if (splitByComma) {
        final commaParts = p.split(RegExp(r'\s*,\s*(?:and\s+)?|\s+and\s+(?=[A-Z])'));
        for (final cp in commaParts) {
          final cleaned = _stripListPrefix(cp).trim();
          if (cleaned.isNotEmpty) result.add(cleaned);
        }
      } else {
        final cleaned = _stripListPrefix(p).trim();
        if (cleaned.isNotEmpty) result.add(cleaned);
      }
    }
    return result;
  }

  static List<String> _splitBySentencePeriods(String text) {
    final trimmed = text.trim();
    if (!trimmed.contains('.')) return [trimmed];

    final List<String> segments = [];
    final buffer = StringBuffer();

    for (int i = 0; i < trimmed.length; i++) {
      final ch = trimmed[i];
      buffer.write(ch);

      if (ch == '.') {
        final current = buffer.toString();
        final nextChar = i + 1 < trimmed.length ? trimmed[i + 1] : '';
        final prevChar = i - 1 >= 0 ? trimmed[i - 1] : '';

        final isDecimalOrNumbering =
            RegExp(r'\d').hasMatch(prevChar) && RegExp(r'\d').hasMatch(nextChar);
        final isAbbreviation = ParserRules.nonBreakingAbbreviationPattern.hasMatch(current);
        final isLeadingListNum = RegExp(r'^\s*\d+(?:\.\d+)*\.$').hasMatch(current);

        if (!isDecimalOrNumbering &&
            !isAbbreviation &&
            !isLeadingListNum &&
            (nextChar == ' ' || nextChar.isEmpty)) {
          final seg = current.replaceAll(RegExp(r'\.+$'), '').trim();
          if (seg.isNotEmpty) segments.add(seg);
          buffer.clear();
        }
      }
    }

    final rem = buffer.toString().replaceAll(RegExp(r'\.+$'), '').trim();
    if (rem.isNotEmpty) segments.add(rem);
    return segments;
  }

  static String _stripListPrefix(String text) {
    var out = text.trim();
    while (ParserRules.listPrefixPattern.hasMatch(out)) {
      out = out.replaceFirst(ParserRules.listPrefixPattern, '').trim();
    }
    return out;
  }

  static bool _isNoiseLine(String line) {
    for (final pattern in ParserRules.noisePatterns) {
      if (pattern.hasMatch(line)) return true;
    }
    return false;
  }

  static ParsedImportItem _scoreCandidateTopic({
    required String id,
    required String rawText,
    required bool inTopicZone,
  }) {
    final clean = _stripListPrefix(rawText).replaceAll(RegExp(r'[.,;:\-]+$'), '').trim();
    final words = clean.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    final wordCount = words.length;

    double score = 0.0;
    final List<String> hints = [];

    if (inTopicZone) {
      score += 0.40;
    } else {
      hints.add('Outside topic zone');
    }

    // Noun-phrase / letter start bonus
    if (clean.isNotEmpty && RegExp(r'^[A-Za-z\u0980-\u09FF]').hasMatch(clean)) {
      score += 0.20;
    }

    // Ideal topic length: 3-15 words (or 2 words if substantive)
    if (wordCount >= 3 && wordCount <= 15) {
      score += 0.30;
    } else if (wordCount == 2) {
      score += 0.15;
    } else if (wordCount == 1) {
      score -= 0.15;
      hints.add('Single word');
    } else if (wordCount > 15) {
      score -= 0.10;
      hints.add('Long sentence');
    }

    // Noise penalty
    if (_isNoiseLine(rawText)) {
      score -= 0.55;
      hints.add('Matches noise pattern');
    }

    // ALL CAPS penalty (usually headers/labels, not topics)
    final alphaOnly = clean.replaceAll(RegExp(r'[^A-Za-z]'), '');
    if (alphaOnly.length >= 4 && alphaOnly == alphaOnly.toUpperCase()) {
      score -= 0.25;
      hints.add('All caps');
    }

    final clampedScore = score.clamp(0.0, 1.0);
    final ConfidenceLevel conf;
    if (clampedScore >= 0.70) {
      conf = ConfidenceLevel.high;
    } else if (clampedScore >= 0.45) {
      conf = ConfidenceLevel.medium;
    } else {
      conf = ConfidenceLevel.low;
    }

    final bool isNoise = clampedScore < 0.45 || clean.isEmpty;

    return ParsedImportItem(
      id: id,
      rawText: rawText,
      cleanText: clean.isEmpty ? rawText : clean,
      kind: isNoise ? ReviewLineKind.ignore : ReviewLineKind.topic,
      isSelected: !isNoise,
      score: clampedScore,
      confidence: conf,
      inTopicZone: inTopicZone,
      reasonHint: hints.isNotEmpty ? hints.join(' • ') : null,
    );
  }
}

class _RawCourseBlock {
  final String courseCode;
  final String courseTitle;
  final double? credits;
  final List<String> lines;

  const _RawCourseBlock({
    required this.courseCode,
    required this.courseTitle,
    this.credits,
    required this.lines,
  });
}
