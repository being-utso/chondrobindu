import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/theme/app_colors.dart';
import '../services/presence_publisher.dart';

/// Prompt shown when resuming after a long background gap:
/// "You were away, how much should we credit?" defaulting to the capped duration.
class AwayGapCreditDialog extends StatefulWidget {
  final Duration awayDuration;
  final int capMinutes;

  const AwayGapCreditDialog({
    super.key,
    required this.awayDuration,
    this.capMinutes = 240,
  });

  static Future<int?> show(
    BuildContext context, {
    required Duration awayDuration,
    int capMinutes = 240,
  }) {
    return showDialog<int>(
      context: context,
      builder: (_) => AwayGapCreditDialog(
        awayDuration: awayDuration,
        capMinutes: capMinutes,
      ),
    );
  }

  @override
  State<AwayGapCreditDialog> createState() => _AwayGapCreditDialogState();
}

class _AwayGapCreditDialogState extends State<AwayGapCreditDialog> {
  late int _selectedMinutes;

  @override
  void initState() {
    super.initState();
    _selectedMinutes = PresencePublisher.computeAwayGapDefaultMinutes(
      gap: widget.awayDuration,
      capMinutes: widget.capMinutes,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final maxSlider = widget.capMinutes.clamp(15, 240).toDouble();

    return AlertDialog(
      backgroundColor: colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: colors.surfaceBorder),
      ),
      title: Text(
        'You were away — how much should we credit?',
        style: GoogleFonts.plusJakartaSans(
          color: colors.textPrimary,
          fontSize: 16,
          fontWeight: FontWeight.w700,
        ),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Elapsed while away: ${widget.awayDuration.inMinutes}m (capped at ${widget.capMinutes}m).',
            style: GoogleFonts.plusJakartaSans(color: colors.textMuted, fontSize: 12.5),
          ),
          const SizedBox(height: 14),
          Center(
            child: Text(
              '$_selectedMinutes min',
              style: GoogleFonts.jetBrainsMono(
                color: colors.primary,
                fontSize: 22,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Slider(
            value: _selectedMinutes.toDouble().clamp(0, maxSlider),
            min: 0,
            max: maxSlider,
            divisions: (maxSlider ~/ 5).clamp(1, 48),
            onChanged: (v) => setState(() => _selectedMinutes = v.round()),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, 0),
          child: Text('Discard', style: GoogleFonts.plusJakartaSans(color: colors.textMuted)),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: colors.primary,
            foregroundColor: colors.background,
          ),
          onPressed: () => Navigator.pop(context, _selectedMinutes),
          child: Text('Credit ${_selectedMinutes}m'),
        ),
      ],
    );
  }
}
