import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../core/theme/app_colors.dart';

/// Clean, zero-dependency Markdown & formula renderer for Journal View Mode.
///
/// Supports `# / ## / ###` headings, `**bold**`, `*italic*`, `` `inline code` ``,
/// `- ` / `* ` / `• ` / `1. ` lists, `- [ ]` / `- [x]` checkboxes, `> blockquotes`,
/// and `$$ ... $$` formula blocks using Stitch design tokens.
class JournalMarkdownView extends StatelessWidget {
  final String text;
  final String emptyHint;
  final Color? textColor;

  const JournalMarkdownView({
    super.key,
    required this.text,
    this.emptyHint = 'No content yet. Click Edit Note to start writing.',
    this.textColor,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bodyColor =
        textColor ?? (isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155));

    if (text.trim().isEmpty) {
      return Text(
        emptyHint,
        style: GoogleFonts.plusJakartaSans(
          fontSize: 14,
          height: 1.55,
          color: colors.textMuted,
        ),
      );
    }

    final lines = text.split('\n');
    final widgets = <Widget>[];
    final formulaBuffer = StringBuffer();
    bool inFormulaBlock = false;

    for (final rawLine in lines) {
      final trimmed = rawLine.trim();

      // Multi-line $$ ... $$ block
      if (trimmed.startsWith(r'$$') && trimmed.endsWith(r'$$') && trimmed.length > 4) {
        final inner = trimmed.substring(2, trimmed.length - 2).trim();
        widgets.add(_buildFormulaBlock(inner, colors, isDark));
        continue;
      }
      if (trimmed == r'$$') {
        if (inFormulaBlock) {
          widgets.add(_buildFormulaBlock(formulaBuffer.toString().trim(), colors, isDark));
          formulaBuffer.clear();
          inFormulaBlock = false;
        } else {
          inFormulaBlock = true;
        }
        continue;
      }
      if (inFormulaBlock) {
        formulaBuffer.writeln(rawLine);
        continue;
      }

      if (trimmed.isEmpty) {
        widgets.add(const SizedBox(height: 8));
        continue;
      }

      // Headings
      if (trimmed.startsWith('### ')) {
        widgets.add(Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 4),
          child: Text(
            trimmed.substring(4),
            style: GoogleFonts.plusJakartaSans(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: colors.primary,
            ),
          ),
        ));
        continue;
      }
      if (trimmed.startsWith('## ')) {
        widgets.add(Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 4),
          child: Text(
            trimmed.substring(3),
            style: GoogleFonts.plusJakartaSans(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: colors.textPrimary,
            ),
          ),
        ));
        continue;
      }
      if (trimmed.startsWith('# ')) {
        widgets.add(Padding(
          padding: const EdgeInsets.only(top: 10, bottom: 6),
          child: Text(
            trimmed.substring(2),
            style: GoogleFonts.plusJakartaSans(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: colors.textPrimary,
              letterSpacing: -0.3,
            ),
          ),
        ));
        continue;
      }

      // Blockquote
      if (trimmed.startsWith('> ')) {
        widgets.add(Container(
          margin: const EdgeInsets.symmetric(vertical: 4),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: colors.recessed,
            border: Border(left: BorderSide(color: colors.primary, width: 3)),
            borderRadius: const BorderRadius.only(
              topRight: Radius.circular(6),
              bottomRight: Radius.circular(6),
            ),
          ),
          child: _buildInlineRichText(
            trimmed.substring(2),
            bodyColor: colors.textSecondary,
            colors: colors,
            isDark: isDark,
          ),
        ));
        continue;
      }

      // Checkboxes
      if (trimmed.startsWith('- [ ] ') || trimmed.startsWith('- [x] ')) {
        final isDone = trimmed.startsWith('- [x] ');
        final label = trimmed.substring(6);
        widgets.add(Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Icon(
                  isDone ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded,
                  size: 16,
                  color: isDone ? const Color(0xFF4ADE80) : colors.textMuted,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildInlineRichText(
                  label,
                  bodyColor: isDone ? colors.textMuted : bodyColor,
                  colors: colors,
                  isDark: isDark,
                  strikeThrough: isDone,
                ),
              ),
            ],
          ),
        ));
        continue;
      }

      // Bullet lists (- , * , • )
      if (trimmed.startsWith('- ') ||
          trimmed.startsWith('* ') ||
          trimmed.startsWith('• ')) {
        final bulletText = trimmed.substring(2);
        widgets.add(Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 7, right: 8, left: 4),
                child: Container(
                  width: 5,
                  height: 5,
                  decoration: BoxDecoration(
                    color: colors.secondary,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
              Expanded(
                child: _buildInlineRichText(
                  bulletText,
                  bodyColor: bodyColor,
                  colors: colors,
                  isDark: isDark,
                ),
              ),
            ],
          ),
        ));
        continue;
      }

      // Numbered lists (1. , 2. , etc.)
      final numMatch = RegExp(r'^(\d+\.)\s+(.*)$').firstMatch(trimmed);
      if (numMatch != null) {
        widgets.add(Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 24,
                child: Text(
                  numMatch.group(1)!,
                  style: GoogleFonts.jetBrainsMono(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: colors.primary,
                  ),
                ),
              ),
              Expanded(
                child: _buildInlineRichText(
                  numMatch.group(2)!,
                  bodyColor: bodyColor,
                  colors: colors,
                  isDark: isDark,
                ),
              ),
            ],
          ),
        ));
        continue;
      }

      // Regular paragraph line
      widgets.add(Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: _buildInlineRichText(
          rawLine,
          bodyColor: bodyColor,
          colors: colors,
          isDark: isDark,
        ),
      ));
    }

    if (inFormulaBlock && formulaBuffer.isNotEmpty) {
      widgets.add(_buildFormulaBlock(formulaBuffer.toString().trim(), colors, isDark));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: widgets,
    );
  }

  Widget _buildFormulaBlock(
    String formula,
    ChondrobinduThemeColors colors,
    bool isDark,
  ) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0D1219) : colors.recessed,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: colors.surfaceBorder),
      ),
      child: SelectableText(
        formula,
        style: GoogleFonts.jetBrainsMono(
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
          color: colors.primary,
        ),
      ),
    );
  }

  Widget _buildInlineRichText(
    String line, {
    required Color bodyColor,
    required ChondrobinduThemeColors colors,
    required bool isDark,
    bool strikeThrough = false,
  }) {
    final baseStyle = GoogleFonts.plusJakartaSans(
      fontSize: 15,
      height: 1.6,
      color: bodyColor,
      decoration: strikeThrough ? TextDecoration.lineThrough : null,
    );

    final spans = _parseInlineSpans(
      line,
      baseStyle: baseStyle,
      colors: colors,
      isDark: isDark,
    );

    return SelectableText.rich(TextSpan(children: spans));
  }

  List<InlineSpan> _parseInlineSpans(
    String input, {
    required TextStyle baseStyle,
    required ChondrobinduThemeColors colors,
    required bool isDark,
  }) {
    final spans = <InlineSpan>[];
    final tokenRegex = RegExp(r'(\*\*[^*]+\*\*|\*[^*]+\*|`[^`]+`)');
    int cursor = 0;

    for (final match in tokenRegex.allMatches(input)) {
      if (match.start > cursor) {
        spans.add(TextSpan(
          text: input.substring(cursor, match.start),
          style: baseStyle,
        ));
      }

      final token = match.group(0)!;
      if (token.startsWith('**') && token.endsWith('**') && token.length > 4) {
        spans.add(TextSpan(
          text: token.substring(2, token.length - 2),
          style: baseStyle.copyWith(
            fontWeight: FontWeight.w700,
            color: colors.textPrimary,
          ),
        ));
      } else if (token.startsWith('*') && token.endsWith('*') && token.length > 2) {
        spans.add(TextSpan(
          text: token.substring(1, token.length - 1),
          style: baseStyle.copyWith(fontStyle: FontStyle.italic),
        ));
      } else if (token.startsWith('`') && token.endsWith('`') && token.length > 2) {
        spans.add(TextSpan(
          text: ' ${token.substring(1, token.length - 1)} ',
          style: GoogleFonts.jetBrainsMono(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: colors.secondary,
            backgroundColor: isDark ? const Color(0xFF1B222C) : colors.recessed,
          ),
        ));
      } else {
        spans.add(TextSpan(text: token, style: baseStyle));
      }

      cursor = match.end;
    }

    if (cursor < input.length) {
      spans.add(TextSpan(text: input.substring(cursor), style: baseStyle));
    }
    return spans;
  }
}
