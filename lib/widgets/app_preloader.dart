import 'dart:math';
import 'package:flutter/material.dart';
import '../core/theme/app_colors.dart';
import 'app_logo.dart';

/// Minimal v2 preloader matching the Indigo Slate & Luminous Rust / Lime Wash & Indigo Dye system.
class AppPreloader extends StatefulWidget {
  final double size;
  final double strokeWidth;
  final Color? color;
  final Color? trackColor;

  const AppPreloader({
    super.key,
    this.size = 56.0,
    this.strokeWidth = 2.6,
    this.color,
    this.trackColor,
  });

  @override
  State<AppPreloader> createState() => _AppPreloaderState();
}

class _AppPreloaderState extends State<AppPreloader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final ringColor = widget.color ?? colors.secondary;
    final trackColor = widget.trackColor ?? colors.surfaceBorder;
    final outerSize = widget.size + 18;

    return Center(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          final pulse = 0.96 + 0.04 * sin(_controller.value * 2 * pi);
          return SizedBox(
            width: outerSize,
            height: outerSize,
            child: Stack(
              alignment: Alignment.center,
              children: [
                CustomPaint(
                  size: Size(outerSize, outerSize),
                  painter: _MinimalRingPainter(
                    progress: _controller.value,
                    strokeWidth: widget.strokeWidth,
                    activeColor: ringColor,
                    trackColor: trackColor,
                  ),
                ),
                Transform.scale(
                  scale: pulse,
                  child: AppLogo(
                    size: widget.size,
                    showContainer: true,
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _MinimalRingPainter extends CustomPainter {
  final double progress;
  final double strokeWidth;
  final Color activeColor;
  final Color trackColor;

  _MinimalRingPainter({
    required this.progress,
    required this.strokeWidth,
    required this.activeColor,
    required this.trackColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.shortestSide - strokeWidth) / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    canvas.drawCircle(center, radius, trackPaint);

    final activePaint = Paint()
      ..color = activeColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    final startAngle = progress * 2 * pi - pi / 2;
    const sweepAngle = pi * 0.65;
    canvas.drawArc(rect, startAngle, sweepAngle, false, activePaint);
  }

  @override
  bool shouldRepaint(covariant _MinimalRingPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.activeColor != activeColor ||
        oldDelegate.trackColor != trackColor;
  }
}
