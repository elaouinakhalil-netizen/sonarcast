import 'package:flutter/material.dart';

import '../../../core/engine/feeding_engine.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/theme/sonar_palette.dart';
import '../../../shared/widgets/glass_card.dart';
import '../home_labels.dart';

Color feedingTierColor(SonarPalette p, FeedingTier tier) => switch (tier) {
      FeedingTier.prime => p.sonar,
      FeedingTier.good => p.accent,
      FeedingTier.fair => p.alert,
      FeedingTier.slow => p.danger,
    };

/// Live motivational status line driven by current conditions.
class FeedingStatusBar extends StatefulWidget {
  const FeedingStatusBar({super.key, required this.analysis, required this.onTap});

  final FeedingAnalysis analysis;
  final VoidCallback onTap;

  @override
  State<FeedingStatusBar> createState() => _FeedingStatusBarState();
}

class _FeedingStatusBarState extends State<FeedingStatusBar> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..repeat(reverse: true);

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    final a = widget.analysis;
    final color = feedingTierColor(p, a.tier);
    final reasons = a.highlights.map((f) => l.t(feedingFactorLabel(f))).join(' · ');
    final textTheme = Theme.of(context).textTheme;

    return GlassCard(
      onTap: widget.onTap,
      glowColor: color,
      strong: true,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: [
          AnimatedBuilder(
            animation: _pulse,
            builder: (context, _) {
              final v = _pulse.value;
              return Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: color,
                  boxShadow: [
                    BoxShadow(
                      color: color.withValues(alpha: 0.4 + 0.5 * v),
                      blurRadius: 6 + 10 * v,
                      spreadRadius: 1 + 3 * v,
                    ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l.t(feedingTierLabel(a.tier)), style: textTheme.titleSmall?.copyWith(color: color)),
                if (reasons.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(reasons, style: textTheme.bodySmall),
                ],
              ],
            ),
          ),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '${a.score}',
                style: textTheme.headlineSmall?.copyWith(color: color, fontWeight: FontWeight.w800),
              ),
              Text(l.t(S.feedingScore), style: textTheme.labelSmall?.copyWith(color: p.textSecondary, fontSize: 9)),
            ],
          ),
        ],
      ),
    );
  }
}
