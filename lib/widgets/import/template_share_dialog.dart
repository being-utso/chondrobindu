import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../import/models/template_models.dart';
import '../../import/services/template_service.dart';
import '../app_preloader.dart';

/// Reusable Stitch-styled dialog to publish a syllabus or routine as a
/// share-code template (1 Firestore write) or copy as a `$0` `.json` export.
class TemplateShareDialog extends StatefulWidget {
  final TemplateKind kind;
  final String defaultTitle;
  final String courseCode;
  final List<Map<String, dynamic>> sanitizedPayload;

  const TemplateShareDialog({
    super.key,
    required this.kind,
    required this.defaultTitle,
    this.courseCode = '',
    required this.sanitizedPayload,
  });

  static Future<void> show({
    required BuildContext context,
    required TemplateKind kind,
    required String defaultTitle,
    String courseCode = '',
    required List<Map<String, dynamic>> sanitizedPayload,
  }) {
    return showDialog(
      context: context,
      builder: (_) => TemplateShareDialog(
        kind: kind,
        defaultTitle: defaultTitle,
        courseCode: courseCode,
        sanitizedPayload: sanitizedPayload,
      ),
    );
  }

  /// Opens a lightweight dialog to report a shared template by code.
  static Future<void> showReportDialog({
    required BuildContext context,
    required String templateCode,
  }) async {
    final reasonController = TextEditingController();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? const Color(0xFF202733) : const Color(0xFFF7F5F0);
    final innerBg = isDark ? const Color(0xFF1B222C) : const Color(0xFFE5E1D5);
    final border = isDark ? const Color(0xFF2E3846) : const Color(0xFFDCD7C8);
    final textPrimary = isDark ? Colors.white : const Color(0xFF171C24);
    final textMuted = isDark ? const Color(0xFF8B95A5) : const Color(0xFF5A6577);

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: cardBg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: border),
        ),
        title: Text(
          'Report Template $templateCode',
          style: GoogleFonts.plusJakartaSans(
            color: textPrimary,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Flag spam, personal data, or broken structure.',
              style: GoogleFonts.plusJakartaSans(color: textMuted, fontSize: 12.5),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: reasonController,
              maxLines: 3,
              style: GoogleFonts.plusJakartaSans(color: textPrimary, fontSize: 13),
              decoration: InputDecoration(
                hintText: 'Reason (e.g. contains personal info / wrong course)',
                hintStyle: GoogleFonts.plusJakartaSans(color: textMuted, fontSize: 12),
                filled: true,
                fillColor: innerBg,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide(color: border),
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Cancel', style: GoogleFonts.plusJakartaSans(color: textMuted)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
              foregroundColor: Colors.white,
              elevation: 0,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Submit Report', style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );

    if (confirmed == true && context.mounted) {
      try {
        await TemplateService().reportTemplate(templateCode, reasonController.text.trim());
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Template reported. Thank you.')),
          );
        }
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Could not submit report: $e')),
          );
        }
      }
    }
    reasonController.dispose();
  }

  @override
  State<TemplateShareDialog> createState() => _TemplateShareDialogState();
}

class _TemplateShareDialogState extends State<TemplateShareDialog> {
  late final TextEditingController _titleController;
  bool _isPublishing = false;
  String? _publishedCode;
  String? _error;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(text: widget.defaultTitle);
  }

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
  }

  SharedTemplate _buildDraftTemplate(String code) {
    return SharedTemplate(
      code: code,
      kind: widget.kind,
      title: _titleController.text.trim().isEmpty
          ? widget.defaultTitle
          : _titleController.text.trim(),
      courseCode: widget.courseCode,
      rev: 1,
      payload: widget.sanitizedPayload,
    );
  }

  Future<void> _publishToFirestore() async {
    if (widget.sanitizedPayload.isEmpty) {
      setState(() => _error = 'Nothing to publish yet.');
      return;
    }
    setState(() {
      _isPublishing = true;
      _error = null;
    });
    try {
      final draft = _buildDraftTemplate('TEMP-000');
      final code = await TemplateService().publishTemplate(draft);
      if (!mounted) return;
      setState(() {
        _isPublishing = false;
        _publishedCode = code;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isPublishing = false;
        _error = 'Publish failed: $e';
      });
    }
  }

  Future<void> _copyJsonExport() async {
    if (widget.sanitizedPayload.isEmpty) {
      setState(() => _error = 'Nothing to export yet.');
      return;
    }
    final jsonStr = _buildDraftTemplate(_publishedCode ?? 'LOCAL-JSON').toJsonString();
    await Clipboard.setData(ClipboardData(text: jsonStr));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Template JSON copied to clipboard (save as .json to share offline).'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? const Color(0xFF202733) : const Color(0xFFF7F5F0);
    final innerBg = isDark ? const Color(0xFF1B222C) : const Color(0xFFE5E1D5);
    final border = isDark ? const Color(0xFF2E3846) : const Color(0xFFDCD7C8);
    final indigo = isDark ? const Color(0xFF8FA8C8) : const Color(0xFF2F4A6D);
    const rust = Color(0xFFC88256);
    final textPrimary = isDark ? Colors.white : const Color(0xFF171C24);
    final textMuted = isDark ? const Color(0xFF8B95A5) : const Color(0xFF5A6577);

    return AlertDialog(
      backgroundColor: cardBg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: border),
      ),
      title: Row(
        children: [
          Icon(Icons.share_rounded, color: indigo, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              widget.kind == TemplateKind.syllabus
                  ? 'Share / Export Syllabus Template'
                  : 'Share / Export Routine Template',
              style: GoogleFonts.plusJakartaSans(
                color: textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Personal progress, completion checkboxes, and notes are stripped automatically.',
              style: GoogleFonts.plusJakartaSans(color: textMuted, fontSize: 12),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _titleController,
              style: GoogleFonts.plusJakartaSans(color: textPrimary, fontSize: 13.5),
              decoration: InputDecoration(
                labelText: 'Template Title',
                labelStyle: GoogleFonts.plusJakartaSans(color: textMuted, fontSize: 12),
                filled: true,
                fillColor: innerBg,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide(color: border),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide(color: border),
                ),
              ),
            ),
            const SizedBox(height: 14),
            if (_publishedCode != null)
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: innerBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: indigo.withValues(alpha: 0.6)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'SHARE CODE READY',
                      style: GoogleFonts.plusJakartaSans(
                        color: textMuted,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: SelectableText(
                            _publishedCode!,
                            style: GoogleFonts.jetBrainsMono(
                              color: indigo,
                              fontSize: 22,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Copy code',
                          icon: const Icon(Icons.copy_rounded, color: rust, size: 20),
                          onPressed: () {
                            Clipboard.setData(ClipboardData(text: _publishedCode!));
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('Copied $_publishedCode')),
                            );
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: GoogleFonts.plusJakartaSans(
                  color: const Color(0xFFF87171),
                  fontSize: 12,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text('Close', style: GoogleFonts.plusJakartaSans(color: textMuted)),
        ),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            foregroundColor: textPrimary,
            side: BorderSide(color: border),
          ),
          onPressed: _copyJsonExport,
          icon: const Icon(Icons.data_object_rounded, size: 16),
          label: Text('Copy .json', style: GoogleFonts.plusJakartaSans(fontSize: 12.5)),
        ),
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: rust,
            foregroundColor: Colors.white,
            elevation: 0,
          ),
          onPressed: _isPublishing ? null : _publishToFirestore,
          icon: _isPublishing
              ? const AppPreloader(size: 14, strokeWidth: 2)
              : const Icon(Icons.cloud_upload_rounded, size: 16),
          label: Text(
            _publishedCode == null ? 'Publish Code' : 'Published',
            style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w600, fontSize: 12.5),
          ),
        ),
      ],
    );
  }
}
