import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../core/theme/sonar_palette.dart';

/// Frosted-glass card with optional glow and tap feedback.
class GlassCard extends StatelessWidget {
  const GlassCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(16),
    this.radius = 22,
    this.glowColor,
    this.strong = false,
  });

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final double radius;
  final Color? glowColor;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final borderRadius = BorderRadius.circular(radius);
    final glow = glowColor;
    final fill = strong ? p.glassFillStrong : p.glassFill;

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        boxShadow: glow == null
            ? null
            : [BoxShadow(color: glow.withValues(alpha: 0.22), blurRadius: 28, spreadRadius: -6)],
      ),
      child: ClipRRect(
        borderRadius: borderRadius,
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 14, sigmaY: 14),
          child: Material(
            type: MaterialType.transparency,
            child: Ink(
              decoration: BoxDecoration(
                borderRadius: borderRadius,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [fill, fill.withValues(alpha: fill.a * 0.55)],
                ),
                border: Border.all(color: glow?.withValues(alpha: 0.45) ?? p.glassBorder),
              ),
              child: InkWell(
                onTap: onTap,
                borderRadius: borderRadius,
                child: Padding(padding: padding, child: child),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
