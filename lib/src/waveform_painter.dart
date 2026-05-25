import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Paints a real-time ECG-like waveform from a rolling buffer of BPM values.
///
/// The incoming BPM values are stored in a fixed-size circular buffer.
/// The painter draws the buffer as a continuous polyline with a gradient
/// stroke and fills the area beneath with a translucent color.
class WaveformPainter extends CustomPainter {
  WaveformPainter({
    required this.wavePoints,
    required this.color,
    this.maxPoints = 200,
  });

  /// Rolling buffer of BPM values.
  final List<double> wavePoints;

  /// Accent color used for the line and gradient.
  final Color color;

  /// Maximum number of points visible on screen.
  final int maxPoints;

  @override
  void paint(Canvas canvas, Size size) {
    if (wavePoints.isEmpty) {
      _drawPlaceholder(canvas, size);
      return;
    }

    final int visibleCount = wavePoints.length.clamp(0, maxPoints);
    final double stepX = size.width / (maxPoints - 1);

    // Compute min/max for vertical scaling.
    double minV = double.infinity;
    double maxV = -double.infinity;
    for (int i = 0; i < visibleCount; i++) {
      final double v = wavePoints[i];
      if (v < minV) minV = v;
      if (v > maxV) maxV = v;
    }
    if ((maxV - minV).abs() < 1.0) {
      minV -= 5;
      maxV += 5;
    }

    final double range = maxV - minV;
    final double padTop = size.height * 0.15;
    final double padBottom = size.height * 0.15;
    final double usableHeight = size.height - padTop - padBottom;

    // Build path
    final Path path = Path();
    final Path fillPath = Path();

    for (int i = 0; i < visibleCount; i++) {
      final double x = i * stepX;
      final double normalized = (wavePoints[i] - minV) / range;
      final double y = padTop + (1.0 - normalized) * usableHeight;
      if (i == 0) {
        path.moveTo(x, y);
        fillPath.moveTo(x, size.height - padBottom);
        fillPath.lineTo(x, y);
      } else {
        path.lineTo(x, y);
        fillPath.lineTo(x, y);
      }
    }
    fillPath.lineTo((visibleCount - 1) * stepX, size.height - padBottom);
    fillPath.close();

    // Fill with gradient
    final Paint fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: <Color>[
          color.withOpacity(0.35),
          color.withOpacity(0.02),
        ],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height))
      ..style = PaintingStyle.fill;
    canvas.drawPath(fillPath, fillPaint);

    // Stroke
    final Paint linePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;
    canvas.drawPath(path, linePaint);

    // Glow
    final Paint glowPaint = Paint()
      ..color = color.withOpacity(0.25)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6.0
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6)
      ..isAntiAlias = true;
    canvas.drawPath(path, glowPaint);

    // Latest point indicator
    if (visibleCount > 0) {
      final double lastX = (visibleCount - 1) * stepX;
      final double lastNorm = (wavePoints[visibleCount - 1] - minV) / range;
      final double lastY = padTop + (1.0 - lastNorm) * usableHeight;
      final Paint dotPaint = Paint()
        ..color = color
        ..style = PaintingStyle.fill
        ..isAntiAlias = true;
      canvas.drawCircle(Offset(lastX, lastY), 4.0, dotPaint);

      final Paint ringPaint = Paint()
        ..color = color.withOpacity(0.3)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..isAntiAlias = true;
      canvas.drawCircle(Offset(lastX, lastY), 8.0, ringPaint);
    }
  }

  void _drawPlaceholder(Canvas canvas, Size size) {
    final Paint paint = Paint()
      ..color = color.withOpacity(0.3)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..isAntiAlias = true;
    final double midY = size.height / 2;
    final Path path = Path()
      ..moveTo(0, midY)
      ..lineTo(size.width, midY);
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant WaveformPainter oldDelegate) {
    return !listEquals<double>(wavePoints, oldDelegate.wavePoints) ||
        color != oldDelegate.color;
  }

  // Utility: compare two lists without importing foundation
  static bool listEquals<T>(List<T> a, List<T> b) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

// Silence unused import warning for math (kept for future extension)
typedef _MathRef = math.Random;
