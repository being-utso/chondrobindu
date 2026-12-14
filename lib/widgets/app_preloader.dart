import 'dart:math';
import 'package:flutter/material.dart';
import '../core/theme/app_colors.dart';

/// Smooth v2 infinity-loop (`∞` / lemniscate) preloader matching the
/// Indigo Slate & Luminous Rust / Lime Wash & Indigo Dye design system.
class AppPreloader extends StatefulWidget {
  final double size;
  final double strokeWidth;
  final Color? color;
  final Color? trackColor;

  const AppPreloader({
    super.key,
    this.size = 42.0,
    this.strokeWidth = 3.6,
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
      duration: const Duration(milliseconds: 1800),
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final defaultTrack = isDark ? const Color(0xFF2B3545) : colors.surfaceBorder;

    return Center(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          return CustomPaint(
            size: Size(widget.size * 1.8, widget.size),
            painter: _InfinityLemniscatePainter(
              progress: _controller.value,
              strokeWidth: widget.strokeWidth,
              activeColor: widget.color,
              trackColor: widget.trackColor ?? defaultTrack,
              isDark: isDark,
              primaryColor: colors.primary,
              secondaryColor: colors.secondary,
            ),
          );
        },
      ),
    );
  }
}

class _InfinityLemniscatePainter extends CustomPainter {
  final double progress;
  final double strokeWidth;
  final Color? activeColor;
  final Color trackColor;
  final bool isDark;
  final Color primaryColor;
  final Color secondaryColor;

  _InfinityLemniscatePainter({
    required this.progress,
    required this.strokeWidth,
    required this.activeColor,
    required this.trackColor,
    required this.isDark,
    required this.primaryColor,
    required this.secondaryColor,
  });

  Offset _getLemniscatePoint(double t, double a, Offset center) {
    final sinT = sin(t);
    final cosT = cos(t);
    final denom = 1 + sinT * sinT;
    final x = (a * cosT) / denom;
    final y = (a * sinT * cosT) / denom;
    return Offset(center.dx + x, center.dy + y);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final a = size.width * 0.44;

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final trackPath = Path();
    const steps = 160;
    for (int i = 0; i <= steps; i++) {
      final t = (i / steps) * 2 * pi;
      final pt = _getLemniscatePoint(t, a, center);
      if (i == 0) {
        trackPath.moveTo(pt.dx, pt.dy);
      } else {
        trackPath.lineTo(pt.dx, pt.dy);
      }
    }
    trackPath.close();
    canvas.drawPath(trackPath, trackPaint);

    final metrics = trackPath.computeMetrics().toList();
    if (metrics.isEmpty) return;
    final metric = metrics.first;
    final totalLen = metric.length;
    if (totalLen <= 0) return;

    final segmentLen = totalLen * 0.74;
    final start = (progress * totalLen) % totalLen;
    final end = start + segmentLen;

    final activePath = Path();
    if (end <= totalLen) {
      activePath.addPath(metric.extractPath(start, end), Offset.zero);
    } else {
      activePath.addPath(metric.extractPath(start, totalLen), Offset.zero);
      activePath.addPath(metric.extractPath(0, end - totalLen), Offset.zero);
    }

    final activePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    if (activeColor != null) {
      activePaint.color = activeColor!;
    } else {
      final tipColor = isDark ? const Color(0xFFE08E63) : secondaryColor;
      final midColor = isDark ? const Color(0xFFB0C4DE) : primaryColor;
      final tailColor = isDark
          ? const Color(0xFF8FA8C8).withValues(alpha: 0.25)
          : primaryColor.withValues(alpha: 0.25);
      activePaint.shader = SweepGradient(
        center: Alignment.center,
        colors: [tailColor, midColor, tipColor, midColor],
        stops: const [0.0, 0.45, 0.85, 1.0],
        transform: GradientRotation(progress * 2 * pi),
      ).createShader(Offset.zero & size);
    }

    canvas.drawPath(activePath, activePaint);
  }

  @override
  bool shouldRepaint(covariant _InfinityLemniscatePainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.strokeWidth != strokeWidth ||
        oldDelegate.activeColor != activeColor ||
        oldDelegate.trackColor != trackColor ||
        oldDelegate.isDark != isDark;
  }
}
