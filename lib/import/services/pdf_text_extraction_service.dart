import 'dart:typed_data';
import 'package:syncfusion_flutter_pdf/pdf.dart';

import '../models/import_models.dart';
import '../parsers/mojibake_detector.dart';

class PdfExtractionResult {
  final String rawText;
  final List<PositionedTextItem> positionedItems;
  final bool isGarbled;

  const PdfExtractionResult({
    required this.rawText,
    required this.positionedItems,
    required this.isGarbled,
  });
}

/// Client-side PDF text extractor that captures X/Y bounding boxes per text line
/// (required to rebuild routine timetable grids) and runs Bijoy/mojibake detection.
class PdfTextExtractionService {
  const PdfTextExtractionService._();

  static PdfExtractionResult extractFromBytes(Uint8List bytes) {
    final PdfDocument pdfDoc = PdfDocument(inputBytes: bytes);
    try {
      final int pageCount = pdfDoc.pages.count;
      final PdfTextExtractor extractor = PdfTextExtractor(pdfDoc);
      final List<PositionedTextItem> items = [];
      final StringBuffer rawBuffer = StringBuffer();

      for (int p = 0; p < pageCount; p++) {
        final List<TextLine> lines = extractor.extractTextLines(
          startPageIndex: p,
          endPageIndex: p,
        );

        // Sort top-to-bottom, then left-to-right
        lines.sort((a, b) {
          final dy = (a.bounds.top - b.bounds.top).abs();
          if (dy <= 4.0) {
            return a.bounds.left.compareTo(b.bounds.left);
          }
          return a.bounds.top.compareTo(b.bounds.top);
        });

        for (final line in lines) {
          final text = line.text.trim();
          if (text.isEmpty) continue;
          items.add(PositionedTextItem(
            text: text,
            x: line.bounds.left,
            y: line.bounds.top,
            width: line.bounds.width,
            height: line.bounds.height,
            pageIndex: p,
          ));
          rawBuffer.writeln(text);
        }
      }

      final rawText = rawBuffer.toString().trim();
      final garbled = MojibakeDetector.isGarbled(rawText);

      return PdfExtractionResult(
        rawText: rawText,
        positionedItems: items,
        isGarbled: garbled,
      );
    } finally {
      pdfDoc.dispose();
    }
  }
}
