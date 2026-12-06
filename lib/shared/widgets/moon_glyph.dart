import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Renders the moon disc lit according to the synodic [fraction]
/// (0 = new, 0.25 = first quarter, 0.5 = full, 0.75 = last quarter).
class MoonGlyph extends StatelessWidget {
  const MoonGlyph({super.key, required this.fraction, this.size = 40, this.glow = true});

  final double fraction;
  final double size;
  final bool glow;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(painter: _MoonPainter(fraction: fraction, glow: glow)),
    );
  }
}

class _MoonPainter extends CustomPainter {
  _MoonPainter({required this.fraction, required this.glow});

  final double fraction;
  final bool glow;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.shortestSide / 2;
    final c = Offset(size.width / 2, size.height / 2);
    final disc = Rect.fromCircle(center: c, radius: r);

    if (glow) {
      canvas.drawCircle(
        c,
        r * 1.05,
        Paint()
          ..color = const Color(0xFFE8F6FF).withValues(alpha: 0.25)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.35),
      );
    }

    canvas.drawCircle(c, r, Paint()..color = const Color(0xFF1B2540));

    final waxing = fraction < 0.5;
    final half = Path()
      ..addArc(disc, waxing ? -math.pi / 2 : math.pi / 2, math.pi)
      ..close();
    final k = r * math.cos(2 * math.pi * fraction);
    final terminator = Path()..addOval(Rect.fromCenter(center: c, width: 2 * k.abs(), height: 2 * r));
    final lit = k > 0
        ? Path.combine(PathOperation.difference, half, terminator)
        : Path.combine(PathOperation.union, half, terminator);

    canvas.drawPath(
      lit,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.3, -0.3),
          colors: const [Color(0xFFFFFBEA), Color(0xFFD9E2F0)],
        ).createShader(disc),
    );
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = const Color(0x55E8F6FF),
    );
  }

  @override
  bool shouldRepaint(covariant _MoonPainter old) => old.fraction != fraction || old.glow != glow;
}
