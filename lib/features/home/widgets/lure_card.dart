import 'package:flutter/material.dart';

import '../../../core/engine/underwater_engine.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/theme/sonar_palette.dart';
import '../../../shared/widgets/glass_card.dart';
import '../home_labels.dart';

class LureSwatches extends StatelessWidget {
  const LureSwatches({super.key, required this.advice, this.size = 26});

  final LureAdvice advice;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = LureAdvisor.swatches(advice);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final c in colors)
          Container(
            width: size,
            height: size,
            margin: const EdgeInsetsDirectional.only(end: 6),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: c,
              border: Border.all(color: Colors.white.withValues(alpha: 0.4)),
              boxShadow: [BoxShadow(color: c.withValues(alpha: 0.6), blurRadius: 10)],
            ),
          ),
      ],
    );
  }
}

class LureCard extends StatelessWidget {
  const LureCard({super.key, required this.advice, required this.onTap});

  final LureAdvice advice;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    final textTheme = Theme.of(context).textTheme;
    return GlassCard(
      onTap: onTap,
      glowColor: p.uv,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              LureSwatches(advice: advice),
              const SizedBox(width: 6),
              Expanded(child: Text(l.t(lureTitleLabel(advice)), style: textTheme.titleMedium)),
              Icon(Icons.chevron_right_rounded, color: p.textSecondary),
            ],
          ),
          const SizedBox(height: 10),
          Text(l.t(lureBodyLabel(advice)), style: textTheme.bodyMedium?.copyWith(color: p.textSecondary)),
        ],
      ),
    );
  }
}
