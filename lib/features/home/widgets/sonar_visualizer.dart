import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../core/engine/underwater_engine.dart';
import '../../../core/theme/sonar_palette.dart';

class SonarFish {
  const SonarFish({
    required this.depth,
    required this.speed,
    required this.phase,
    required this.size,
    required this.leftward,
    required this.wobble,
  });

  final double depth;
  final double speed;
  final double phase;
  final double size;
  final bool leftward;
  final double wobble;
}

/// Geometry shared by the painter and hit-testing.
class SonarScene {
  SonarScene(this.env) : fish = _spawn(env);

  final SonarEnvironment env;
  final List<SonarFish> fish;

  static const double topInset = 36;
  static const double bottomInset = 8;

  static List<SonarFish> _spawn(SonarEnvironment env) {
    final rnd = math.Random(17 + env.fishCount * 31 + env.zoneTop.round());
    final list = <SonarFish>[];
    for (var i = 0; i < env.fishCount; i++) {
      list.add(SonarFish(
        depth: env.zoneTop + rnd.nextDouble() * (env.zoneBottom - env.zoneTop),
        speed: 0.018 + rnd.nextDouble() * 0.035,
        phase: rnd.nextDouble() * 1.2,
        size: 0.8 + rnd.nextDouble() * 0.7,
        leftward: rnd.nextBool(),
        wobble: rnd.nextDouble() * math.pi * 2,
      ));
    }
    // A couple of stragglers outside the active zone for realism.
    for (var i = 0; i < 2; i++) {
      final deep = env.zoneBottom + 2 + rnd.nextDouble() * 3;
      list.add(SonarFish(
        depth: math.min(deep, env.maxDepth - 6),
        speed: 0.01 + rnd.nextDouble() * 0.015,
        phase: rnd.nextDouble() * 1.2,
        size: 0.7 + rnd.nextDouble() * 0.4,
        leftward: rnd.nextBool(),
        wobble: rnd.nextDouble() * math.pi * 2,
      ));
    }
    return list;
  }

  double depthToY(double depth, Size size) =>
      topInset + (depth / env.maxDepth) * (size.height - topInset - bottomInset);

  double yToDepth(double y, Size size) =>
      ((y - topInset) / (size.height - topInset - bottomInset) * env.maxDepth)
          .clamp(0.0, env.maxDepth)
          .toDouble();

  Offset fishPosition(SonarFish f, double t, Size size) {
    var x01 = (f.phase + t * f.speed) % 1.2 - 0.1;
    if (f.leftward) x01 = 1 - x01;
    final y = depthToY(f.depth, size) + math.sin(t * 0.9 + f.wobble) * 4;
    return Offset(x01 * size.width, y);
  }

  double bottomDepthAt(double x01) =>
      env.maxDepth - 3.5 + math.sin(x01 * 7.0) * 1.6 + math.sin(x01 * 17.0 + 1.3) * 0.8;
}

/// Futuristic animated underwater sonar & UV penetration canvas.
class SonarVisualizer extends StatefulWidget {
  const SonarVisualizer({
    super.key,
    required this.environment,
    required this.depthLabel,
    required this.onFishTap,
    required this.onWaterTap,
    this.height = 300,
  });

  final SonarEnvironment environment;
  final String Function(double meters) depthLabel;
  final ValueChanged<double> onFishTap;
  final ValueChanged<double> onWaterTap;
  final double height;

  @override
  State<SonarVisualizer> createState() => _SonarVisualizerState();
}

class _SonarVisualizerState extends State<SonarVisualizer> with SingleTickerProviderStateMixin {
  late final AnimationController _ticker;
  final Stopwatch _clock = Stopwatch()..start();
  late SonarScene _scene;

  @override
  void initState() {
    super.initState();
    _scene = SonarScene(widget.environment);
    _ticker = AnimationController(vsync: this, duration: const Duration(seconds: 1))..repeat();
  }

  @override
  void didUpdateWidget(covariant SonarVisualizer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.environment != widget.environment) {
      _scene = SonarScene(widget.environment);
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _clock.stop();
    super.dispose();
  }

  void _handleTap(Offset position, Size size) {
    final t = _clock.elapsedMicroseconds / 1e6;
    SonarFish? best;
    var bestDistance = double.infinity;
    for (final f in _scene.fish) {
      final d = (_scene.fishPosition(f, t, size) - position).distance;
      if (d < bestDistance) {
        bestDistance = d;
        best = f;
      }
    }
    if (best != null && bestDistance <= 32) {
      widget.onFishTap(best.depth);
    } else {
      widget.onWaterTap(_scene.yToDepth(position.dy, size));
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final size = Size(constraints.maxWidth, widget.height);
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (d) => _handleTap(d.localPosition, size),
            child: RepaintBoundary(
              child: CustomPaint(
                size: size,
                painter: _SonarPainter(
                  repaint: _ticker,
                  clock: _clock,
                  scene: _scene,
                  palette: p,
                  depthLabel: widget.depthLabel,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _SonarPainter extends CustomPainter {
  _SonarPainter({
    required Listenable repaint,
    required this.clock,
    required this.scene,
    required this.palette,
    required this.depthLabel,
  }) : super(repaint: repaint);

  final Stopwatch clock;
  final SonarScene scene;
  final SonarPalette palette;
  final String Function(double meters) depthLabel;

  static const _pingPeriod = 2.6;

  @override
  void paint(Canvas canvas, Size size) {
    final t = clock.elapsedMicroseconds / 1e6;
    final env = scene.env;
    final w = size.width;
    final h = size.height;
    final surfaceY = SonarScene.topInset - 4;
    final transducer = Offset(w / 2, SonarScene.topInset - 8);

    _paintWater(canvas, size, env);
    _paintDepthGrid(canvas, size, env);
    _paintUvRays(canvas, size, env, t);
    _paintActiveZone(canvas, size, env, t);
    _paintPlankton(canvas, size, t);

    final pingRadius = ((t % _pingPeriod) / _pingPeriod) * h * 1.15;
    _paintFish(canvas, size, t, transducer, pingRadius);
    _paintBottom(canvas, size);
    _paintPing(canvas, size, transducer, t);
    _paintSurface(canvas, w, surfaceY, t);
    _paintBoat(canvas, transducer);
  }

  void _paintWater(Canvas canvas, Size size, SonarEnvironment env) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(0, size.height),
          [palette.waterTop, palette.waterBottom],
        ),
    );
    final murk = switch (env.clarity) {
      WaterClarity.clear => 0.0,
      WaterClarity.moderate => 0.18,
      WaterClarity.murky => 0.38,
    };
    if (murk > 0) {
      canvas.drawRect(rect, Paint()..color = const Color(0xFF3B4A2A).withValues(alpha: murk));
    }
  }

  void _paintDepthGrid(Canvas canvas, Size size, SonarEnvironment env) {
    final dash = Paint()
      ..color = palette.accent.withValues(alpha: 0.12)
      ..strokeWidth = 1;
    for (double d = 5; d < env.maxDepth; d += 5) {
      final y = scene.depthToY(d, size);
      for (double x = 44; x < size.width; x += 10) {
        canvas.drawLine(Offset(x, y), Offset(x + 5, y), dash);
      }
      _label(canvas, depthLabel(d), Offset(8, y - 7), palette.accent.withValues(alpha: 0.6), 10);
    }
  }

  void _paintUvRays(Canvas canvas, Size size, SonarEnvironment env, double t) {
    if (env.uvPenetrationDepth <= 0.5) return;
    final intensity = (env.uvIndex / 10).clamp(0.2, 1.0).toDouble();
    final bottomY = scene.depthToY(env.uvPenetrationDepth, size);
    final top = SonarScene.topInset - 4;
    const rays = 7;
    for (var i = 0; i < rays; i++) {
      final x0 = size.width * (0.08 + i * 0.14) + math.sin(t * 0.35 + i * 1.7) * 10;
      final tilt = math.sin(t * 0.25 + i) * 18;
      final shimmer = 0.75 + 0.25 * math.sin(t * 1.6 + i * 2.1);
      final path = Path()
        ..moveTo(x0 - 5, top)
        ..lineTo(x0 + 5, top)
        ..lineTo(x0 + 24 + tilt, bottomY)
        ..lineTo(x0 - 24 + tilt, bottomY)
        ..close();
      canvas.drawPath(
        path,
        Paint()
          ..shader = ui.Gradient.linear(
            Offset(0, top),
            Offset(0, bottomY),
            [
              palette.uv.withValues(alpha: 0.42 * intensity * shimmer),
              palette.accent.withValues(alpha: 0.10 * intensity),
              palette.uv.withValues(alpha: 0.0),
            ],
            const [0, 0.6, 1],
          ),
      );
    }
    // UV reach marker
    final marker = Paint()
      ..color = palette.uv.withValues(alpha: 0.7)
      ..strokeWidth = 1.2;
    for (double x = 44; x < size.width - 70; x += 14) {
      canvas.drawLine(Offset(x, bottomY), Offset(x + 7, bottomY), marker);
    }
    _label(
      canvas,
      'UV ${depthLabel(env.uvPenetrationDepth)}',
      Offset(size.width - 66, bottomY - 7),
      palette.uv,
      10,
      bold: true,
    );
  }

  void _paintActiveZone(Canvas canvas, Size size, SonarEnvironment env, double t) {
    final top = scene.depthToY(env.zoneTop, size);
    final bottom = scene.depthToY(env.zoneBottom, size);
    final pulse = 0.5 + 0.5 * math.sin(t * 2.0);
    final rect = Rect.fromLTRB(40, top, size.width, bottom);
    canvas.drawRect(
      rect,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(0, top),
          Offset(0, bottom),
          [
            palette.sonar.withValues(alpha: 0.03),
            palette.sonar.withValues(alpha: 0.10 + 0.06 * pulse),
            palette.sonar.withValues(alpha: 0.03),
          ],
          const [0, 0.5, 1],
        ),
    );
    final edge = Paint()
      ..color = palette.sonar.withValues(alpha: 0.45 + 0.25 * pulse)
      ..strokeWidth = 1;
    canvas.drawLine(Offset(40, top), Offset(size.width, top), edge);
    canvas.drawLine(Offset(40, bottom), Offset(size.width, bottom), edge);
  }

  void _paintPlankton(Canvas canvas, Size size, double t) {
    final dot = Paint()..color = palette.accent.withValues(alpha: 0.35);
    for (var i = 0; i < 46; i++) {
      final seedX = (i * 0.6180339887) % 1.0;
      final seedY = (i * 0.4142135623) % 1.0;
      final x = ((seedX + t * 0.008 * (1 + i % 3)) % 1.0) * size.width;
      final y = SonarScene.topInset +
          ((seedY + math.sin(t * 0.3 + i) * 0.01) % 1.0) * (size.height - SonarScene.topInset - 20);
      canvas.drawCircle(Offset(x, y), 0.8 + (i % 3) * 0.4, dot);
    }
  }

  void _paintFish(Canvas canvas, Size size, double t, Offset transducer, double pingRadius) {
    for (final f in scene.fish) {
      final pos = scene.fishPosition(f, t, size);
      if (pos.dx < -30 || pos.dx > size.width + 30) continue;
      final hit = (1 - ((pos - transducer).distance - pingRadius).abs() / 40).clamp(0.0, 1.0).toDouble();
      final glowAlpha = 0.35 + 0.65 * hit;
      final len = 17 * f.size;
      final ht = 6.5 * f.size;
      final dir = f.leftward ? -1.0 : 1.0;

      final body = Path()
        ..moveTo(len * dir, 0)
        ..quadraticBezierTo(len * 0.2 * dir, -ht, -len * 0.55 * dir, -ht * 0.15)
        ..lineTo(-len * dir, -ht * 0.9)
        ..lineTo(-len * 0.85 * dir, 0)
        ..lineTo(-len * dir, ht * 0.9)
        ..lineTo(-len * 0.55 * dir, ht * 0.15)
        ..quadraticBezierTo(len * 0.2 * dir, ht, len * dir, 0)
        ..close();

      canvas.save();
      canvas.translate(pos.dx, pos.dy);
      canvas.drawPath(
        body,
        Paint()
          ..color = palette.sonar.withValues(alpha: 0.55 * glowAlpha)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 5 + 6 * hit),
      );
      canvas.drawPath(
        body,
        Paint()
          ..shader = ui.Gradient.linear(
            Offset(-len, 0),
            Offset(len, 0),
            [palette.accent.withValues(alpha: 0.9), palette.sonar],
          ),
      );
      // Eye
      canvas.drawCircle(Offset(len * 0.55 * dir, -ht * 0.15), 1.2 * f.size, Paint()..color = palette.waterBottom);
      canvas.restore();
    }
  }

  void _paintBottom(Canvas canvas, Size size) {
    final path = Path();
    final contour = Path();
    for (double x = 0; x <= size.width + 4; x += 4) {
      final y = scene.depthToY(scene.bottomDepthAt(x / size.width), size);
      if (x == 0) {
        path.moveTo(x, y);
        contour.moveTo(x, y);
      } else {
        path.lineTo(x, y);
        contour.lineTo(x, y);
      }
    }
    path
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(
      path,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(0, size.height - 40),
          Offset(0, size.height),
          [palette.sonar.withValues(alpha: 0.25), palette.seabed],
        ),
    );
    canvas.drawPath(
      contour,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..color = palette.sonar.withValues(alpha: 0.35)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );
    canvas.drawPath(
      contour,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = palette.sonar,
    );
  }

  void _paintPing(Canvas canvas, Size size, Offset transducer, double t) {
    const halfAngle = 0.62;
    final maxR = size.height * 1.15;
    final cone = Paint()
      ..color = palette.accent.withValues(alpha: 0.10)
      ..strokeWidth = 1;
    for (final side in [-1.0, 1.0]) {
      final a = math.pi / 2 + side * halfAngle;
      canvas.drawLine(transducer, transducer + Offset(math.cos(a), math.sin(a)) * maxR, cone);
    }
    for (var k = 0; k < 2; k++) {
      final phase = (((t + k * _pingPeriod / 2) % _pingPeriod) / _pingPeriod);
      final r = phase * maxR;
      final alpha = (1 - phase) * 0.7;
      final rect = Rect.fromCircle(center: transducer, radius: r);
      canvas.drawArc(
        rect,
        math.pi / 2 - halfAngle,
        halfAngle * 2,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5
          ..color = palette.accent.withValues(alpha: alpha * 0.35)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
      );
      canvas.drawArc(
        rect,
        math.pi / 2 - halfAngle,
        halfAngle * 2,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4
          ..color = palette.accent.withValues(alpha: alpha),
      );
    }
  }

  void _paintSurface(Canvas canvas, double width, double y, double t) {
    final path = Path()..moveTo(0, y);
    for (double x = 0; x <= width; x += 6) {
      path.lineTo(x, y + math.sin(x / 18 + t * 2) * 1.6);
    }
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..color = palette.accent.withValues(alpha: 0.7),
    );
  }

  void _paintBoat(Canvas canvas, Offset transducer) {
    final hull = Path()
      ..moveTo(transducer.dx - 22, transducer.dy - 10)
      ..lineTo(transducer.dx + 22, transducer.dy - 10)
      ..lineTo(transducer.dx + 14, transducer.dy + 2)
      ..lineTo(transducer.dx - 14, transducer.dy + 2)
      ..close();
    canvas.drawPath(hull, Paint()..color = palette.textPrimary.withValues(alpha: 0.85));
    canvas.drawCircle(
      transducer + const Offset(0, 4),
      3,
      Paint()
        ..color = palette.accent
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
    );
  }

  void _label(Canvas canvas, String text, Offset at, Color color, double fontSize, {bool bold = false}) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: fontSize,
          fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
          letterSpacing: 0.4,
        ),
      ),
      textDirection: ui.TextDirection.ltr,
    )..layout();
    tp.paint(canvas, at);
  }

  @override
  bool shouldRepaint(covariant _SonarPainter oldDelegate) =>
      oldDelegate.scene != scene || oldDelegate.palette != palette;
}
