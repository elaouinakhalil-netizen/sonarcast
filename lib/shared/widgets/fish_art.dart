import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../core/models/species.dart';

/// Vector fish illustration generated from [FishShape], with a sonar glow.
/// Swap for photos later by placing `assets/images/species/<id>.jpg`.
class FishArt extends StatelessWidget {
  const FishArt({super.key, required this.shape, this.glow, this.height = 90, this.speciesId});

  final FishShape shape;
  final Color? glow;
  final double height;
  final String? speciesId;

  @override
  Widget build(BuildContext context) {
    final art = CustomPaint(size: Size(height * 2.2, height), painter: _FishPainter(shape, glow));
    final id = speciesId;
    if (id == null) return SizedBox(width: height * 2.2, height: height, child: art);
    return SizedBox(
      width: height * 2.2,
      height: height,
      child: Image.asset(
        'assets/images/species/$id.jpg',
        fit: BoxFit.cover,
        errorBuilder: (context, error, stack) => art,
      ),
    );
  }
}

class _FishPainter extends CustomPainter {
  _FishPainter(this.shape, this.glow);

  final FishShape shape;
  final Color? glow;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final len = w * 0.78;
    final x0 = w * 0.06;
    final cy = h / 2;
    final bodyH = (len * shape.depth).clamp(h * 0.18, h * 0.86).toDouble();
    final top = cy - bodyH / 2;
    final bottom = cy + bodyH / 2;
    final tailX = x0 + len;
    final pedX = x0 + len * 0.86;

    final body = Path()
      ..moveTo(x0, cy)
      ..cubicTo(x0 + len * 0.12, top - bodyH * 0.05, x0 + len * 0.55, top - bodyH * 0.08, pedX, cy - bodyH * 0.12)
      ..lineTo(pedX, cy + bodyH * 0.12)
      ..cubicTo(x0 + len * 0.55, bottom + bodyH * 0.06, x0 + len * 0.12, bottom + bodyH * 0.04, x0, cy)
      ..close();

    final tail = Path();
    if (shape.forkedTail) {
      tail
        ..moveTo(pedX - 2, cy)
        ..lineTo(tailX + len * 0.06, cy - bodyH * 0.62)
        ..lineTo(tailX - len * 0.02, cy)
        ..lineTo(tailX + len * 0.06, cy + bodyH * 0.62)
        ..close();
    } else {
      tail
        ..moveTo(pedX - 2, cy - bodyH * 0.1)
        ..quadraticBezierTo(tailX + len * 0.1, cy - bodyH * 0.6, tailX + len * 0.08, cy)
        ..quadraticBezierTo(tailX + len * 0.1, cy + bodyH * 0.6, pedX - 2, cy + bodyH * 0.1)
        ..close();
    }

    final dorsal = Path()
      ..moveTo(x0 + len * 0.3, top + bodyH * 0.04)
      ..quadraticBezierTo(x0 + len * 0.45, top - bodyH * 0.38, x0 + len * 0.62, top + bodyH * 0.02)
      ..close();
    final pelvic = Path()
      ..moveTo(x0 + len * 0.38, bottom - bodyH * 0.04)
      ..lineTo(x0 + len * 0.44, bottom + bodyH * 0.22)
      ..lineTo(x0 + len * 0.5, bottom - bodyH * 0.02)
      ..close();

    final g = glow;
    if (g != null) {
      final glowPaint = Paint()
        ..color = g.withValues(alpha: 0.45)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14);
      canvas.drawPath(body, glowPaint);
      canvas.drawPath(tail, glowPaint);
    }

    final back = Color(shape.back);
    final belly = Color(shape.belly);
    final finPaint = Paint()..color = Color.lerp(back, Colors.black, 0.15)!;
    canvas.drawPath(tail, finPaint);
    canvas.drawPath(dorsal, finPaint);
    canvas.drawPath(pelvic, finPaint);
    canvas.drawPath(
      body,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(0, top),
          Offset(0, bottom),
          [back, Color.lerp(back, belly, 0.55)!, belly],
          const [0, 0.5, 1],
        ),
    );
    // Lateral line
    canvas.drawLine(
      Offset(x0 + len * 0.2, cy - bodyH * 0.05),
      Offset(pedX - 4, cy - bodyH * 0.02),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.35)
        ..strokeWidth = 1.2,
    );
    // Gill + eye
    canvas.drawArc(
      Rect.fromCenter(center: Offset(x0 + len * 0.2, cy), width: bodyH * 0.5, height: bodyH * 0.8),
      -0.9,
      1.8,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..color = Colors.black.withValues(alpha: 0.25),
    );
    final eye = Offset(x0 + len * 0.09, cy - bodyH * 0.12);
    canvas.drawCircle(eye, bodyH * 0.09 + 1.5, Paint()..color = Colors.white);
    canvas.drawCircle(eye, bodyH * 0.06 + 1, Paint()..color = Colors.black);
    // Sheen
    canvas.drawPath(
      body,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(x0, top),
          Offset(x0 + len, bottom),
          [Colors.white.withValues(alpha: 0.18), Colors.white.withValues(alpha: 0)],
        ),
    );
  }

  @override
  bool shouldRepaint(covariant _FishPainter old) => old.shape != shape || old.glow != glow;
}
