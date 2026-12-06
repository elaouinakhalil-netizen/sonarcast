import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Hero header: uses `assets/images/hero.jpg` when present, otherwise an
/// animated golden-hour scene of an angler fighting a leaping trophy fish.
class HeroBanner extends StatelessWidget {
  const HeroBanner({
    super.key,
    required this.greeting,
    required this.location,
    required this.onSettings,
    required this.onLocationTap,
  });

  final String greeting;
  final String location;
  final VoidCallback onSettings;
  final VoidCallback onLocationTap;

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.paddingOf(context).top;
    final textTheme = Theme.of(context).textTheme;

    return SizedBox(
      height: 250 + topInset,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(
            'assets/images/hero.jpg',
            fit: BoxFit.cover,
            errorBuilder: (context, error, stack) => const AnimatedHeroScene(),
          ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: [0, 0.35, 0.7, 1],
                colors: [Color(0x99060D1F), Color(0x00060D1F), Color(0x33060D1F), Color(0xE6060D1F)],
              ),
            ),
          ),
          Padding(
            padding: EdgeInsetsDirectional.fromSTEB(20, topInset + 8, 8, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.radar, color: Color(0xFF00F5D4), size: 22),
                    const SizedBox(width: 8),
                    Text(
                      'SONARCAST',
                      style: textTheme.labelLarge?.copyWith(
                        color: Colors.white,
                        letterSpacing: 3,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      onPressed: onSettings,
                      icon: const Icon(Icons.tune_rounded, color: Colors.white),
                    ),
                  ],
                ),
                const Spacer(),
                Text(
                  greeting,
                  style: textTheme.headlineMedium?.copyWith(
                    color: Colors.white,
                    shadows: const [Shadow(color: Colors.black54, blurRadius: 12)],
                  ),
                ),
                const SizedBox(height: 8),
                InkWell(
                  onTap: onLocationTap,
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: const Color(0x6600F5D4)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.my_location, size: 14, color: Color(0xFF00F5D4)),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            location,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.bodySmall?.copyWith(color: Colors.white),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class AnimatedHeroScene extends StatefulWidget {
  const AnimatedHeroScene({super.key});

  @override
  State<AnimatedHeroScene> createState() => _AnimatedHeroSceneState();
}

class _AnimatedHeroSceneState extends State<AnimatedHeroScene> with SingleTickerProviderStateMixin {
  late final AnimationController _ticker;
  final Stopwatch _clock = Stopwatch()..start();

  @override
  void initState() {
    super.initState();
    _ticker = AnimationController(vsync: this, duration: const Duration(seconds: 1))..repeat();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _clock.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(painter: _HeroScenePainter(repaint: _ticker, clock: _clock)),
    );
  }
}

class _HeroScenePainter extends CustomPainter {
  _HeroScenePainter({required Listenable repaint, required this.clock}) : super(repaint: repaint);

  final Stopwatch clock;

  static const _silhouette = Color(0xFF0A0E1C);

  @override
  void paint(Canvas canvas, Size size) {
    final t = clock.elapsedMicroseconds / 1e6;
    final w = size.width;
    final h = size.height;
    final s = h / 260;
    final horizon = h * 0.6;

    // Sky
    final sky = Rect.fromLTWH(0, 0, w, horizon);
    canvas.drawRect(
      sky,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(0, horizon),
          const [Color(0xFF140F3A), Color(0xFF4E2468), Color(0xFFD9573A), Color(0xFFFFB24D)],
          const [0, 0.4, 0.8, 1],
        ),
    );

    // Sun + halo
    final sunCenter = Offset(w * 0.7, horizon - 6 * s);
    final sunR = 30 * s;
    canvas.drawCircle(
      sunCenter,
      sunR * 4,
      Paint()
        ..shader = ui.Gradient.radial(
          sunCenter,
          sunR * 4,
          const [Color(0x99FFD27A), Color(0x00FFD27A)],
        ),
    );
    canvas.drawCircle(sunCenter, sunR, Paint()..color = const Color(0xFFFFE6A8));

    // Thin cloud streaks
    final cloud = Paint()..color = const Color(0x33FFE0C0);
    for (var i = 0; i < 3; i++) {
      final y = horizon * (0.45 + i * 0.12);
      final x = ((t * 6 * (i + 1) + i * 140) % (w + 260)) - 200;
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(x, y, 180 * s, 5 * s), Radius.circular(3 * s)),
        cloud,
      );
    }

    // Birds
    final bird = Paint()
      ..color = _silhouette.withValues(alpha: 0.8)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6 * s
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 3; i++) {
      final bx = w * (0.18 + i * 0.07) + math.sin(t * 0.5 + i) * 6;
      final by = horizon * (0.25 + i * 0.06);
      final flap = math.sin(t * 6 + i * 2) * 3 * s;
      final path = Path()
        ..moveTo(bx - 7 * s, by - flap)
        ..quadraticBezierTo(bx - 3 * s, by - 4 * s, bx, by)
        ..quadraticBezierTo(bx + 3 * s, by - 4 * s, bx + 7 * s, by - flap);
      canvas.drawPath(path, bird);
    }

    // Sea
    final sea = Rect.fromLTWH(0, horizon, w, h - horizon);
    canvas.drawRect(
      sea,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(0, horizon),
          Offset(0, h),
          const [Color(0xFF7A3E4A), Color(0xFF1E2448), Color(0xFF060D1F)],
          const [0, 0.35, 1],
        ),
    );

    // Sun reflection shimmer
    for (var i = 0; i < 16; i++) {
      final y = horizon + (i + 1) * (h - horizon) / 18;
      final width = sunR * (1.8 - i * 0.07) * (0.6 + 0.4 * math.sin(t * 2.2 + i * 1.3));
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(sunCenter.dx, y), width: width * 2, height: 2.2 * s),
          const Radius.circular(2),
        ),
        Paint()..color = const Color(0xFFFFD27A).withValues(alpha: (0.75 - i * 0.04).clamp(0.05, 1.0).toDouble()),
      );
    }

    // Wave lines
    final wave = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2 * s
      ..color = const Color(0x33FFFFFF);
    for (var row = 0; row < 4; row++) {
      final baseY = horizon + (h - horizon) * (0.2 + row * 0.2);
      final path = Path()..moveTo(0, baseY);
      for (double x = 0; x <= w; x += 8) {
        path.lineTo(x, baseY + math.sin(x / (24 * s) + t * (1 + row * 0.3) + row) * 1.8 * s);
      }
      canvas.drawPath(path, wave);
    }

    // Boat
    final bob = math.sin(t * 1.3) * 2.5 * s;
    final bx = w * 0.27;
    final wy = horizon + (h - horizon) * 0.42 + bob;
    final silhouette = Paint()..color = _silhouette;
    final hull = Path()
      ..moveTo(bx - 78 * s, wy - 18 * s)
      ..lineTo(bx + 66 * s, wy - 18 * s)
      ..quadraticBezierTo(bx + 56 * s, wy + 4 * s, bx + 34 * s, wy + 8 * s)
      ..lineTo(bx - 60 * s, wy + 8 * s)
      ..quadraticBezierTo(bx - 74 * s, wy - 2 * s, bx - 78 * s, wy - 18 * s)
      ..close();
    canvas.drawPath(hull, silhouette);
    // Console / cabin
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(bx - 50 * s, wy - 34 * s, 30 * s, 16 * s), Radius.circular(3 * s)),
      silhouette,
    );
    canvas.drawLine(
      Offset(bx - 44 * s, wy - 34 * s),
      Offset(bx - 44 * s, wy - 52 * s),
      Paint()
        ..color = _silhouette
        ..strokeWidth = 2 * s,
    );

    // Angler
    final fight = math.sin(t * 1.4);
    final hip = Offset(bx + 12 * s, wy - 30 * s);
    final shoulder = Offset(bx + 6 * s + fight * 1.5 * s, wy - 52 * s);
    final limb = Paint()
      ..color = _silhouette
      ..strokeWidth = 6 * s
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(bx + 4 * s, wy - 18 * s), hip, limb);
    canvas.drawLine(Offset(bx + 18 * s, wy - 18 * s), hip, limb);
    canvas.drawLine(hip, shoulder, limb..strokeWidth = 9 * s);
    canvas.drawCircle(shoulder + Offset(-1 * s, -9 * s), 6.5 * s, silhouette);
    // Cap brim
    canvas.drawLine(
      shoulder + Offset(-1 * s, -13 * s),
      shoulder + Offset(8 * s, -12 * s),
      Paint()
        ..color = _silhouette
        ..strokeWidth = 2.5 * s,
    );
    final hands = Offset(bx + 26 * s, wy - 44 * s);
    canvas.drawLine(shoulder, hands, limb..strokeWidth = 4.5 * s);

    // Leaping fish
    final leap = (math.sin(t * 1.4) + 1) / 2;
    final fishPos = Offset(w * 0.53 + math.cos(t * 0.7) * 10 * s, horizon + 8 * s - leap * 78 * s);
    final fishAngle = -math.cos(t * 1.4) * 0.6 - 0.2;

    // Rod (bends toward the fish)
    final rodBase = hands + Offset(-6 * s, 6 * s);
    final tip = Offset(bx + 104 * s, wy - 104 * s + (1 - leap) * 22 * s);
    final control = Offset(bx + 52 * s, wy - 140 * s);
    final rod = Path()
      ..moveTo(rodBase.dx, rodBase.dy)
      ..quadraticBezierTo(control.dx, control.dy, tip.dx, tip.dy);
    canvas.drawPath(
      rod,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6 * s
        ..strokeCap = StrokeCap.round
        ..color = _silhouette,
    );

    // Line
    final mouth = fishPos + Offset(math.cos(fishAngle + math.pi) * 22 * s, math.sin(fishAngle + math.pi) * 22 * s);
    canvas.drawLine(
      tip,
      mouth,
      Paint()
        ..color = const Color(0xCCFFF1D0)
        ..strokeWidth = 0.9,
    );

    // Splash
    if (leap < 0.35) {
      final splash = Paint()..color = const Color(0xAAFFE6C0);
      for (var i = 0; i < 9; i++) {
        final a = -math.pi / 2 + (i - 4) * 0.28;
        final dist = (0.35 - leap) * 70 * s + i % 3 * 3 * s;
        canvas.drawCircle(
          Offset(fishPos.dx + math.cos(a) * dist, horizon + 10 * s + math.sin(a) * dist * 0.6),
          1.6 * s,
          splash,
        );
      }
    }

    canvas.save();
    canvas.translate(fishPos.dx, fishPos.dy);
    canvas.rotate(fishAngle);
    final fish = Path()
      ..moveTo(-24 * s, 0)
      ..cubicTo(-14 * s, -12 * s, 10 * s, -11 * s, 18 * s, -2 * s)
      ..lineTo(30 * s, -10 * s)
      ..lineTo(27 * s, 0)
      ..lineTo(30 * s, 10 * s)
      ..lineTo(18 * s, 2 * s)
      ..cubicTo(10 * s, 10 * s, -14 * s, 11 * s, -24 * s, 0)
      ..close();
    canvas.drawPath(fish, silhouette);
    // Dorsal fin
    canvas.drawPath(
      Path()
        ..moveTo(-6 * s, -9 * s)
        ..lineTo(4 * s, -17 * s)
        ..lineTo(8 * s, -8 * s)
        ..close(),
      silhouette,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _HeroScenePainter oldDelegate) => false;
}
