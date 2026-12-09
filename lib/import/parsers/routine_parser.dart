import '../config/parser_rules.dart';
import '../models/import_models.dart';
import 'syllabus_parser.dart';

/// Pure-Dart, on-device routine/timetable parser supporting both University
/// (course codes) and College/HSC (subject names), in English and Bangla.
class RoutineParser {
  const RoutineParser._();

  /// Parses pasted or OCR'd routine text line-by-line into [ParsedRoutineSlot] items.
  static List<ParsedRoutineSlot> parseText(
    String rawText, {
    List<String> knownSubjectNames = const [],
  }) {
    final normalized = SyllabusParser.normalizeText(rawText);
    if (normalized.isEmpty) return const [];

    final lines = normalized.split('\n').where((l) => l.trim().isNotEmpty).toList();
    final List<ParsedRoutineSlot> slots = [];

    int? activeDay;
    int counter = 0;

    for (final rawLine in lines) {
      final line = rawLine.trim();
      final detectedDay = _detectDay(line);
      final timeMatch = ParserRules.timeRangePattern.firstMatch(line);

      // Case 1: Line is a standalone day header (e.g., "Sunday:" or "রবিবার")
      if (detectedDay != null && timeMatch == null && line.split(' ').length <= 3) {
        activeDay = detectedDay;
        continue;
      }

      // Case 2: Line contains a time range (either with its own day or under activeDay)
      if (timeMatch != null) {
        final day = detectedDay ?? activeDay ?? 6; // Default Saturday if unspecified
        if (detectedDay != null) activeDay = detectedDay;

        final startTime = _normalizeTimeString(timeMatch.group(1)!);
        final endTime = _normalizeTimeString(timeMatch.group(2)!);

        // Extract remaining text after removing day name and time range
        var remainder = line.replaceFirst(timeMatch.group(0)!, ' ');
        remainder = _stripDayWord(remainder);

        // Extract optional room
        String room = '';
        final roomMatch = ParserRules.roomPattern.firstMatch(remainder);
        if (roomMatch != null) {
          room = roomMatch.group(0)!.trim();
          remainder = remainder.replaceFirst(roomMatch.group(0)!, ' ');
        }

        // Extract optional teacher initials in parentheses e.g. "(MSR)"
        String teacher = '';
        final teacherParen = RegExp(r'\(([A-Z]{2,5})\)').firstMatch(remainder);
        if (teacherParen != null) {
          teacher = teacherParen.group(1)!;
          remainder = remainder.replaceFirst(teacherParen.group(0)!, ' ');
        }

        // Extract course code (University) or match subject name (College/HSC)
        String courseCode = '';
        String courseTitle = '';
        final codeMatch = ParserRules.courseCodePattern.firstMatch(remainder);
        if (codeMatch != null) {
          courseCode = '${codeMatch.group(1)!.toUpperCase()} ${codeMatch.group(2)!.toUpperCase()}';
          courseTitle = remainder
              .replaceFirst(codeMatch.group(0)!, ' ')
              .replaceAll(RegExp(r'^[\s:\-–|,]+|[\s:\-–|,]+$'), '')
              .trim();
        } else {
          final cleanedRemainder = remainder
              .replaceAll(RegExp(r'^[\s:\-–|,]+|[\s:\-–|,]+$'), '')
              .replaceAll(RegExp(r'\s+'), ' ')
              .trim();
          // Check known subject names first
          final matchedSubject = knownSubjectNames.firstWhere(
            (s) => cleanedRemainder.toLowerCase().contains(s.toLowerCase()),
            orElse: () => '',
          );
          if (matchedSubject.isNotEmpty) {
            courseCode = matchedSubject;
          } else {
            courseCode = cleanedRemainder.isNotEmpty ? cleanedRemainder : 'Class';
          }
        }

        final isLab = line.toLowerCase().contains('lab') ||
            line.toLowerCase().contains('sessional') ||
            line.toLowerCase().contains('practical');

        final hasStrongAnchor = codeMatch != null || detectedDay != null;
        final confidence = hasStrongAnchor
            ? ConfidenceLevel.high
            : (courseCode != 'Class' ? ConfidenceLevel.medium : ConfidenceLevel.low);

        slots.add(ParsedRoutineSlot(
          id: 'slot_${counter++}',
          dayOfWeek: day,
          startTime: startTime,
          endTime: endTime,
          courseCode: courseCode,
          courseTitle: courseTitle,
          room: room,
          teacher: teacher,
          isLab: isLab,
          confidence: confidence,
          isSelected: confidence != ConfidenceLevel.low,
          rawLine: rawLine,
        ));
      }
    }

    return slots;
  }

  /// Rebuilds a routine grid from X/Y positioned PDF text items (used in Checkpoint 4).
  /// Clusters items by Y coordinate (rows) and X coordinate (columns), then matches
  /// row/column headers to days and time slots.
  static List<ParsedRoutineSlot> parsePositionedItems(
    List<PositionedTextItem> items, {
    double rowTolerance = 8.0,
    List<String> knownSubjectNames = const [],
  }) {
    if (items.isEmpty) return const [];

    // 1. Cluster by Y (rows)
    final sorted = List<PositionedTextItem>.from(items)
      ..sort((a, b) {
        final p = a.pageIndex.compareTo(b.pageIndex);
        if (p != 0) return p;
        return a.y.compareTo(b.y);
      });

    final List<List<PositionedTextItem>> rows = [];
    for (final item in sorted) {
      if (rows.isEmpty) {
        rows.add([item]);
        continue;
      }
      final lastRow = rows.last;
      if (lastRow.first.pageIndex == item.pageIndex &&
          (item.y - lastRow.first.y).abs() <= rowTolerance) {
        lastRow.add(item);
      } else {
        rows.add([item]);
      }
    }

    // Sort each row left-to-right by X
    for (final row in rows) {
      row.sort((a, b) => a.x.compareTo(b.x));
    }

    // 2. Detect time-slot column headers from top rows
    final Map<double, ({String start, String end})> timeColumns = {};
    for (final row in rows.take(4)) {
      for (final cell in row) {
        final norm = SyllabusParser.normalizeText(cell.text);
        final tm = ParserRules.timeRangePattern.firstMatch(norm);
        if (tm != null) {
          timeColumns[cell.x] = (
            start: _normalizeTimeString(tm.group(1)!),
            end: _normalizeTimeString(tm.group(2)!),
          );
        }
      }
    }

    // 3. If header time columns exist, map each day row's cells to the nearest time column
    if (timeColumns.isNotEmpty) {
      final List<ParsedRoutineSlot> tableSlots = [];
      int counter = 0;

      for (final row in rows) {
        int? rowDay;
        for (final cell in row) {
          rowDay = _detectDay(SyllabusParser.normalizeText(cell.text));
          if (rowDay != null) break;
        }
        if (rowDay == null) continue;

        for (final cell in row) {
          final norm = SyllabusParser.normalizeText(cell.text);
          if (_detectDay(norm) != null || ParserRules.timeRangePattern.hasMatch(norm)) {
            continue;
          }
          if (norm.trim().isEmpty || norm.trim() == '-') continue;

          // Find nearest time column by X distance
          double bestDist = double.infinity;
          ({String start, String end})? matchedTime;
          timeColumns.forEach((colX, tRange) {
            final d = (cell.x - colX).abs();
            if (d < bestDist) {
              bestDist = d;
              matchedTime = tRange;
            }
          });

          if (matchedTime != null) {
            final codeMatch = ParserRules.courseCodePattern.firstMatch(norm);
            final roomMatch = ParserRules.roomPattern.firstMatch(norm);
            final code = codeMatch != null
                ? '${codeMatch.group(1)!.toUpperCase()} ${codeMatch.group(2)!.toUpperCase()}'
                : norm.trim();

            tableSlots.add(ParsedRoutineSlot(
              id: 'tbl_slot_${counter++}',
              dayOfWeek: rowDay,
              startTime: matchedTime!.start,
              endTime: matchedTime!.end,
              courseCode: code,
              room: roomMatch?.group(0) ?? '',
              isLab: norm.toLowerCase().contains('lab') || norm.toLowerCase().contains('sessional'),
              confidence: codeMatch != null ? ConfidenceLevel.high : ConfidenceLevel.medium,
              isSelected: true,
              rawLine: cell.text,
            ));
          }
        }
      }

      if (tableSlots.isNotEmpty) return tableSlots;
    }

    // Fallback: join rows as lines and run line-by-line parser
    final joined = rows.map((r) => r.map((c) => c.text).join(' ')).join('\n');
    return parseText(joined, knownSubjectNames: knownSubjectNames);
  }

  static int? _detectDay(String line) {
    final lower = line.toLowerCase();
    for (final entry in ParserRules.dayNameToIsoWeekday.entries) {
      if (RegExp('(?:^|\\s)${RegExp.escape(entry.key)}(?:\\s|:|,|\$)', caseSensitive: false)
          .hasMatch(lower)) {
        return entry.value;
      }
    }
    return null;
  }

  static String _stripDayWord(String input) {
    var out = input;
    for (final key in ParserRules.dayNameToIsoWeekday.keys) {
      out = out.replaceAll(
        RegExp('(?:^|\\s)${RegExp.escape(key)}(?=\\s|:|,|\$)', caseSensitive: false),
        ' ',
      );
    }
    return out.trim();
  }

  static String _normalizeTimeString(String raw) {
    var clean = raw.trim().replaceAll('.', ':').toUpperCase();
    // If AM/PM is missing, infer standard academic hours (08:00-11:59 AM, 12:00-05:59 PM)
    if (!clean.contains('AM') && !clean.contains('PM')) {
      final parts = clean.split(':');
      final hour = int.tryParse(parts.first.trim()) ?? 9;
      if (hour >= 8 && hour <= 11) {
        clean = '$clean AM';
      } else if (hour == 12 || (hour >= 1 && hour <= 6)) {
        clean = '$clean PM';
      } else {
        clean = '$clean AM';
      }
    }
    return clean.replaceAll(RegExp(r'\s+'), ' ');
  }

  static String dayLabel(int isoWeekday) => switch (isoWeekday) {
        1 => 'Monday',
        2 => 'Tuesday',
        3 => 'Wednesday',
        4 => 'Thursday',
        5 => 'Friday',
        6 => 'Saturday',
        7 => 'Sunday',
        _ => 'Saturday',
      };
}
