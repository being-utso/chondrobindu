/// Tunable rules, anchors, headings, and noise blocklists for the on-device
/// syllabus and routine parsers. Supports English and Bangla inputs.
class ParserRules {
  const ParserRules._();

  /// Course code anchor pattern: e.g. "EEE 101", "CSE-2105", "MATH 157A", "PHY101"
  static final RegExp courseCodePattern = RegExp(
    r'\b([A-Za-z]{2,5})\s*[-\s]?\s*(\d{3,4}[A-Za-z]?)\b',
  );

  /// Credit hours pattern near course header: e.g. "(3.0 Credits)", "3.00 Cr", "Credit: 3"
  static final RegExp creditPattern = RegExp(
    r'(?:credits?|cr\.?)\s*[:\-]?\s*(\d+(?:\.\d+)?)|(\d+(?:\.\d+)?)\s*(?:credits?|cr\.?)\b',
    caseSensitive: false,
  );

  /// Headings that mark the START of the syllabus topic zone.
  static const List<String> topicZoneStartHeadings = [
    'course contents',
    'course content',
    'contents',
    'detailed syllabus',
    'syllabus',
    'topics',
    'topic outline',
    'course outline',
    'outline',
    'modules',
    'units',
    'বিষয়বস্তু',
    'পাঠ্যসূচি',
    'সিলেবাস',
  ];

  /// Headings that mark the END of the syllabus topic zone.
  static const List<String> topicZoneStopHeadings = [
    'references',
    'reference books',
    'text books',
    'textbooks',
    'recommended books',
    'books recommended',
    'grading',
    'grading policy',
    'evaluation',
    'marks distribution',
    'assessment',
    'instructor',
    'course teacher',
    'office hours',
    'prerequisites',
    'pre-requisite',
    'learning outcomes',
    'course outcomes',
    'co-po',
    'তথ্যসূত্র',
    'সহায়ক বই',
    'মূল্যায়ন',
  ];

  /// Chapter / Unit heading prefixes (numbered units become chapters).
  static final RegExp chapterHeadingPattern = RegExp(
    r'^(?:unit|chapter|module|section|part|week|lecture|অধ্যায়|ইউনিট)\s*[0-9IVXivx]+(?:\s*[:.\-–]\s*(.*))?$',
    caseSensitive: false,
  );

  /// Numbered or bulleted list item prefix: e.g. "1.", "1.1", "(a)", "•", "-", "*"
  static final RegExp listPrefixPattern = RegExp(
    r'^(?:(?:\d+(?:\.\d+)*[.)]?|\([a-zA-Z0-9]+\)|[a-zA-Z][.)]|[•●▪◦\-–*+]))\s+',
  );

  /// Noise patterns (emails, URLs, phones, titles, credits/marks/rooms/times).
  static final List<RegExp> noisePatterns = [
    RegExp(r'[a-zA-Z0-9._%+\-]+@[a-zA-Z0-9.\-]+\.[a-zA-Z]{2,}'), // Email
    RegExp(r'https?://\S+|www\.\S+', caseSensitive: false), // URL
    RegExp(r'(?:\+?880|0)1[3-9]\d{8}|\+?\d[\d\-\s]{7,}\d'), // Phone
    RegExp(
      r'\b(?:Dr\.|Prof\.|Professor|Md\.|Mr\.|Mrs\.|Ms\.|Lecturer|Assistant\s+Professor|Associate\s+Professor|Instructor)\b',
      caseSensitive: false,
    ),
    RegExp(
      r'\b(?:contact\s*hours?|credit\s*hours?|hours?\s*/\s*week|marks?\s*distribution|total\s*marks?|full\s*marks?)\b',
      caseSensitive: false,
    ),
    RegExp(r'\b\d{1,3}\s*%'), // Percentages like "20%"
    RegExp(
      r'\b(?:room|hall|building|section|semester|term|session|office\s*hours?)\s*[:#\-]?\s*[A-Za-z0-9\-]+',
      caseSensitive: false,
    ),
    RegExp(
      r'\b\d{1,2}[:.]\d{2}\s*(?:AM|PM|am|pm)?\s*[-–to]+\s*\d{1,2}[:.]\d{2}\s*(?:AM|PM|am|pm)?\b',
    ),
    RegExp(r'^\s*(?:page\s*\d+|\d+\s*/\s*\d+)\s*$', caseSensitive: false),
  ];

  /// Bangla-to-ASCII digit mapping.
  static const Map<String, String> banglaDigits = {
    '০': '0',
    '১': '1',
    '২': '2',
    '৩': '3',
    '৪': '4',
    '৫': '5',
    '৬': '6',
    '৭': '7',
    '৮': '8',
    '৯': '9',
  };

  /// Abbreviations that should NOT trigger sentence-period splitting.
  static final RegExp nonBreakingAbbreviationPattern = RegExp(
    r'\b(?:Dr|Prof|Mr|Mrs|Ms|Md|St|vs|etc|e\.g|i\.e|Fig|Eq|No|Ch|Sec|Vol|pp)\.$',
    caseSensitive: false,
  );

  /// Day-of-week mapping (ISO weekday: 1 = Monday ... 7 = Sunday).
  /// Supports English full/short names and Bangla day names.
  static const Map<String, int> dayNameToIsoWeekday = {
    'monday': 1,
    'mon': 1,
    'সোমবার': 1,
    'সোম': 1,
    'tuesday': 2,
    'tue': 2,
    'tues': 2,
    'মঙ্গলবার': 2,
    'মঙ্গল': 2,
    'wednesday': 3,
    'wed': 3,
    'বুধবার': 3,
    'বুধ': 3,
    'thursday': 4,
    'thu': 4,
    'thur': 4,
    'thurs': 4,
    'বৃহস্পতিবার': 4,
    'বৃহঃ': 4,
    'বৃহস্পতি': 4,
    'friday': 5,
    'fri': 5,
    'শুক্রবার': 5,
    'শুক্র': 5,
    'saturday': 6,
    'sat': 6,
    'শনিবার': 6,
    'শনি': 6,
    'sunday': 7,
    'sun': 7,
    'রবিবার': 7,
    'রবি': 7,
  };

  /// Time range regex: e.g. "9:00-9:50", "09.00 AM - 10.30 AM", "10:00 to 11:15", "2:00 PM - 3:30 PM"
  static final RegExp timeRangePattern = RegExp(
    r'(\d{1,2}[:.]\d{2}\s*(?:AM|PM|am|pm)?)\s*(?:[-–—]|to)\s*(\d{1,2}[:.]\d{2}\s*(?:AM|PM|am|pm)?)',
  );

  /// Room pattern: e.g. "Room 302", "R-204", "ECE-402", "Lab 2", "LT-1"
  static final RegExp roomPattern = RegExp(
    r'\b(?:Room\s*#?\s*[A-Za-z0-9\-]+|R\s*-\s*\d+[A-Za-z]?|LT\s*-\s*\d+|Lab\s*[-]?\s*[A-Za-z0-9]+|ECE\s*[-]?\s*\d+)\b',
    caseSensitive: false,
  );
}
