import 'package:flutter/material.dart';

import '../../core/theme/sonar_palette.dart';

/// A soft shimmering placeholder shaped like the content that is loading, so
/// a screen looks ready at once instead of showing a spinner.
class Skeleton extends StatefulWidget {
  const Skeleton({super.key, required this.child});

  /// Shapes made of [SkeletonBox] widgets.
  final Widget child;

  /// A ready-made feed placeholder: [count] cards with a picture and two lines.
  static Widget feed({int count = 3}) => Skeleton(
        child: Column(
          children: [
            for (var i = 0; i < count; i++)
              const Padding(
                padding: EdgeInsets.only(bottom: 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      SkeletonBox(width: 36, height: 36, radius: 18),
                      SizedBox(width: 10),
                      SkeletonBox(width: 120, height: 12),
                    ]),
                    SizedBox(height: 10),
                    SkeletonBox(height: 180, radius: 18),
                    SizedBox(height: 10),
                    SkeletonBox(width: 220, height: 12),
                  ],
                ),
              ),
          ],
        ),
      );

  /// A ready-made list placeholder: [count] rows of text.
  static Widget lines({int count = 3}) => Skeleton(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < count; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: SkeletonBox(width: i.isEven ? 260 : 180, height: 12),
              ),
          ],
        ),
      );

  @override
  State<Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<Skeleton> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1300))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final base = p.glassFillStrong;
    final shine = p.accent.withValues(alpha: 0.16);
    return AnimatedBuilder(
      animation: _c,
      child: widget.child,
      builder: (context, child) {
        final t = _c.value * 3 - 1;
        return ShaderMask(
          blendMode: BlendMode.srcATop,
          shaderCallback: (rect) => LinearGradient(
            begin: Alignment(t - 1, -0.3),
            end: Alignment(t + 1, 0.3),
            colors: [base, shine, base],
            stops: const [0.35, 0.5, 0.65],
          ).createShader(rect),
          child: child,
        );
      },
    );
  }
}

/// One grey block inside a [Skeleton].
class SkeletonBox extends StatelessWidget {
  const SkeletonBox({super.key, this.width, required this.height, this.radius = 8});

  final double? width;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width ?? double.infinity,
      height: height,
      decoration: BoxDecoration(
        color: context.palette.glassFillStrong,
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }
}
