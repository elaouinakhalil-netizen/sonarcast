import 'package:flutter/material.dart';

import '../../../core/models/fishing_spot.dart';
import '../../../core/theme/sonar_palette.dart';
import '../spot_labels.dart';

/// Glowing map pin: colour = water type, ring = your private/public spot.
class SpotMarker extends StatelessWidget {
  const SpotMarker({super.key, required this.spot, this.selected = false});

  final FishingSpot spot;
  final bool selected;

  static const double width = 46;
  static const double height = 58;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final color = waterColor(p, spot.waterType);
    final ring = spot.isMine ? (spot.visibility == SpotVisibility.private ? p.alert : p.uv) : color;
    final size = selected ? 38.0 : 32.0;

    return SizedBox(
      width: width,
      height: height,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: p.backgroundDeep.withValues(alpha: 0.9),
              border: Border.all(color: ring, width: spot.isMine ? 2.6 : 1.8),
              boxShadow: [
                BoxShadow(color: color.withValues(alpha: selected ? 0.8 : 0.5), blurRadius: selected ? 18 : 10),
              ],
            ),
            child: Icon(environmentIcon(spot.environment), size: size * 0.52, color: color),
          ),
          CustomPaint(size: const Size(12, 9), painter: _TailPainter(ring)),
          Container(
            width: 6,
            height: 3,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(3),
              color: Colors.black.withValues(alpha: 0.35),
            ),
          ),
        ],
      ),
    );
  }
}

class _TailPainter extends CustomPainter {
  _TailPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width / 2, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _TailPainter old) => old.color != color;
}

/// Pulsing "you are here" dot.
class UserLocationDot extends StatefulWidget {
  const UserLocationDot({super.key});

  @override
  State<UserLocationDot> createState() => _UserLocationDotState();
}

class _UserLocationDotState extends State<UserLocationDot> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))
    ..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        final v = _c.value;
        return Stack(
          alignment: Alignment.center,
          children: [
            Container(
              width: 16 + 30 * v,
              height: 16 + 30 * v,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: p.accent.withValues(alpha: 0.35 * (1 - v)),
              ),
            ),
            Container(
              width: 16,
              height: 16,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: p.accent,
                border: Border.all(color: Colors.white, width: 2.5),
                boxShadow: [BoxShadow(color: p.accent, blurRadius: 10)],
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Temporary pin shown while the drop form is open.
class PendingPin extends StatelessWidget {
  const PendingPin({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return SizedBox(
      width: SpotMarker.width,
      height: SpotMarker.height,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: p.alert,
              boxShadow: [BoxShadow(color: p.alert, blurRadius: 16)],
            ),
            child: const Icon(Icons.add_location_alt_rounded, size: 20, color: Colors.black),
          ),
          CustomPaint(size: const Size(12, 9), painter: _TailPainter(p.alert)),
        ],
      ),
    );
  }
}
