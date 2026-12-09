// Pure-Dart models for the on-device import & review pipeline.
// Zero Flutter UI or Firebase dependencies.

enum ImportSourceKind {
  pasteText,
  pdfText,
  ocrBeta,
  shareTemplate,
}

enum ReviewLineKind {
  topic,
  chapter,
  ignore,
}

enum ConfidenceLevel {
  high,
  medium,
  low,
}

/// A single extracted line/item shown in the Review screen.
class ParsedImportItem {
  final String id;
  final String rawText;
  final String cleanText;
  final ReviewLineKind kind;
  final bool isSelected;
  final double score; // 0.0 to 1.0
  final ConfidenceLevel confidence;
  final bool inTopicZone;
  final String? reasonHint;
  final int chapterIndex; // Which chapter this topic belongs to (when kind == topic)

  const ParsedImportItem({
    required this.id,
    required this.rawText,
    required this.cleanText,
    required this.kind,
    required this.isSelected,
    required this.score,
    required this.confidence,
    this.inTopicZone = true,
    this.reasonHint,
    this.chapterIndex = 0,
  });

  ParsedImportItem copyWith({
    String? id,
    String? rawText,
    String? cleanText,
    ReviewLineKind? kind,
    bool? isSelected,
    double? score,
    ConfidenceLevel? confidence,
    bool? inTopicZone,
    String? reasonHint,
    int? chapterIndex,
  }) {
    return ParsedImportItem(
      id: id ?? this.id,
      rawText: rawText ?? this.rawText,
      cleanText: cleanText ?? this.cleanText,
      kind: kind ?? this.kind,
      isSelected: isSelected ?? this.isSelected,
      score: score ?? this.score,
      confidence: confidence ?? this.confidence,
      inTopicZone: inTopicZone ?? this.inTopicZone,
      reasonHint: reasonHint ?? this.reasonHint,
      chapterIndex: chapterIndex ?? this.chapterIndex,
    );
  }
}

/// A parsed course block containing chapters/topics and all reviewable items
/// (including unchecked/greyed noise lines so nothing is silently dropped).
class ParsedCourseSyllabus {
  final String courseCode;
  final String courseTitle;
  final double? credits;
  final List<ParsedImportItem> items;
  final bool isFlatParagraph;

  const ParsedCourseSyllabus({
    required this.courseCode,
    required this.courseTitle,
    this.credits,
    required this.items,
    this.isFlatParagraph = false,
  });

  int get selectedChapterCount =>
      items.where((i) => i.isSelected && i.kind == ReviewLineKind.chapter).length;

  int get selectedTopicCount =>
      items.where((i) => i.isSelected && i.kind == ReviewLineKind.topic).length;

  int get suggestedUncheckedCount => items
      .where((i) =>
          !i.isSelected &&
          i.kind == ReviewLineKind.topic &&
          i.score >= 0.45)
      .length;
}

/// Options controlling how the syllabus parser splits and scores text.
class SyllabusParseOptions {
  final bool splitByComma;
  final String? fallbackCourseCode;
  final String? fallbackCourseTitle;

  const SyllabusParseOptions({
    this.splitByComma = false,
    this.fallbackCourseCode,
    this.fallbackCourseTitle,
  });
}

/// Text item with X/Y bounding box coordinates (used in Checkpoint 4 for PDF tables).
class PositionedTextItem {
  final String text;
  final double x;
  final double y;
  final double width;
  final double height;
  final int pageIndex;

  const PositionedTextItem({
    required this.text,
    required this.x,
    required this.y,
    this.width = 0,
    this.height = 0,
    this.pageIndex = 0,
  });
}

/// A parsed class/subject routine slot for the Routine Review & Grid Builder.
class ParsedRoutineSlot {
  final String id;
  final int dayOfWeek; // 1 = Monday .. 7 = Sunday
  final String startTime;
  final String endTime;
  final String courseCode;
  final String courseTitle;
  final String room;
  final String teacher;
  final bool isLab;
  final ConfidenceLevel confidence;
  final bool isSelected;
  final String rawLine;

  const ParsedRoutineSlot({
    required this.id,
    required this.dayOfWeek,
    required this.startTime,
    required this.endTime,
    required this.courseCode,
    this.courseTitle = '',
    this.room = '',
    this.teacher = '',
    this.isLab = false,
    this.confidence = ConfidenceLevel.high,
    this.isSelected = true,
    this.rawLine = '',
  });

  ParsedRoutineSlot copyWith({
    String? id,
    int? dayOfWeek,
    String? startTime,
    String? endTime,
    String? courseCode,
    String? courseTitle,
    String? room,
    String? teacher,
    bool? isLab,
    ConfidenceLevel? confidence,
    bool? isSelected,
    String? rawLine,
  }) {
    return ParsedRoutineSlot(
      id: id ?? this.id,
      dayOfWeek: dayOfWeek ?? this.dayOfWeek,
      startTime: startTime ?? this.startTime,
      endTime: endTime ?? this.endTime,
      courseCode: courseCode ?? this.courseCode,
      courseTitle: courseTitle ?? this.courseTitle,
      room: room ?? this.room,
      teacher: teacher ?? this.teacher,
      isLab: isLab ?? this.isLab,
      confidence: confidence ?? this.confidence,
      isSelected: isSelected ?? this.isSelected,
      rawLine: rawLine ?? this.rawLine,
    );
  }
}
