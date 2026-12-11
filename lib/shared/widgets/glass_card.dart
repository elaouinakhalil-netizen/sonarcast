import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/sonar_palette.dart';

/// Glass card with optional glow and a quick, tactile press response.
///
/// It draws the frosted look with gradients only (no live blur): a blur per
/// card was the main cause of stutter when scrolling long screens on Android.
class GlassCard extends StatefulWidget {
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
  State<GlassCard> createState() => _GlassCardState();
}

class _GlassCardState extends State<GlassCard> {
  bool _pressed = false;

  void _setPressed(bool v) {
    if (_pressed != v && mounted) setState(() => _pressed = v);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final borderRadius = BorderRadius.circular(widget.radius);
    final glow = widget.glowColor;
    final fill = widget.strong ? p.glassFillStrong : p.glassFill;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final tappable = widget.onTap != null;

    final card = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        color: dark ? p.background.withValues(alpha: 0.55) : null,
        boxShadow: [
          if (glow != null) BoxShadow(color: glow.withValues(alpha: 0.22), blurRadius: 28, spreadRadius: -6),
          if (!dark) BoxShadow(color: p.textPrimary.withValues(alpha: 0.06), blurRadius: 18, offset: const Offset(0, 6)),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: borderRadius,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [fill, fill.withValues(alpha: fill.a * 0.5)],
            ),
            border: Border.all(color: glow?.withValues(alpha: 0.45) ?? p.glassBorder),
          ),
          child: InkWell(
            onTap: tappable
                ? () {
                    HapticFeedback.lightImpact();
                    widget.onTap!();
                  }
                : null,
            onHighlightChanged: tappable ? _setPressed : null,
            borderRadius: borderRadius,
            child: Padding(padding: widget.padding, child: widget.child),
          ),
        ),
      ),
    );

    if (!tappable) return card;
    return AnimatedScale(
      scale: _pressed ? 0.975 : 1,
      duration: const Duration(milliseconds: 110),
      curve: Curves.easeOut,
      child: card,
    );
  }
}
