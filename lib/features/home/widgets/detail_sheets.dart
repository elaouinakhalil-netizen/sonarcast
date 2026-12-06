import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../core/engine/feeding_engine.dart';
import '../../../core/engine/underwater_engine.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/models/marine_conditions.dart';
import '../../../core/settings/settings_controller.dart';
import '../../../core/theme/sonar_palette.dart';
import '../../../core/utils/units.dart';
import '../../../shared/widgets/glass_card.dart';
import '../../../shared/widgets/glass_sheet.dart';
import '../../../shared/widgets/hourly_chart.dart';
import '../../../shared/widgets/moon_glyph.dart';
import '../home_controller.dart';
import '../home_labels.dart';
import 'condition_grid.dart';
import 'feeding_status_bar.dart';
import 'lure_card.dart';

String _hm(BuildContext context, DateTime time) =>
    DateFormat.Hm(Localizations.localeOf(context).languageCode).format(time);

// ───────────────────────────── Condition metric ─────────────────────────────

Future<void> showConditionDetail(BuildContext context, ConditionMetric metric) {
  final l = context.l10n;
  final title = switch (metric) {
    ConditionMetric.airTemp => l.t(S.airTemp),
    ConditionMetric.waterTemp => l.t(S.waterTemp),
    ConditionMetric.wind => l.t(S.wind),
    ConditionMetric.pressure => l.t(S.pressure),
    ConditionMetric.uv => l.t(S.uvIndex),
    ConditionMetric.waves => l.t(S.waves),
  };
  return showGlassSheet(context, title: title, builder: (ctx) => _ConditionDetailBody(metric: metric));
}

class _ConditionDetailBody extends StatelessWidget {
  const _ConditionDetailBody({required this.metric});

  final ConditionMetric metric;

  @override
  Widget build(BuildContext context) {
    final snapshot = context.watch<HomeController>().snapshot;
    final units = context.watch<SettingsController>().formatter;
    final l = context.l10n;
    final p = context.palette;
    final textTheme = Theme.of(context).textTheme;
    if (snapshot == null) return const SizedBox.shrink();
    final c = snapshot.conditions;

    final (String headline, String? sub, Color color, String explain, double? Function(HourlyPoint) pick, String Function(double) fmt) =
        switch (metric) {
      ConditionMetric.airTemp => (
          units.temp(c.airTemp),
          l.t(S.feelsLike, {'value': units.temp(c.apparentTemp)}),
          p.alert,
          l.t(S.explainAirTemp),
          (HourlyPoint h) => h.airTemp,
          units.temp,
        ),
      ConditionMetric.waterTemp => (
          c.waterTemp == null ? l.t(S.notAvailable) : units.temp(c.waterTemp!),
          c.waterTemp == null ? l.t(S.inlandNote) : null,
          p.accent,
          l.t(S.explainWaterTemp),
          (HourlyPoint h) => h.waterTemp,
          units.temp,
        ),
      ConditionMetric.wind => (
          units.speed(c.windSpeed),
          '${l.t(S.gusts, {'value': units.speed(c.windGusts)})} · ${c.windDirection.round()}°',
          p.accent,
          l.t(S.explainWind),
          (HourlyPoint h) => h.windSpeed,
          units.speed,
        ),
      ConditionMetric.pressure => (
          units.pressure(c.pressure),
          units.pressureDelta(c.pressureTrend3h),
          p.sonar,
          l.t(S.explainPressure),
          (HourlyPoint h) => h.pressure,
          units.pressure,
        ),
      ConditionMetric.uv => (
          UnitFormatter.uv(c.uvIndex),
          '${l.t(S.cloudCover)} ${UnitFormatter.percent(c.cloudCover)}',
          p.uv,
          l.t(S.explainUv),
          (HourlyPoint h) => h.uvIndex,
          UnitFormatter.uv,
        ),
      ConditionMetric.waves => (
          c.waveHeight == null ? l.t(S.notAvailable) : units.height(c.waveHeight!),
          c.wavePeriod == null ? l.t(S.inlandNote) : l.t(S.wavePeriod, {'value': c.wavePeriod!.round().toString()}),
          p.accent,
          l.t(S.explainWaves),
          (HourlyPoint h) => h.waveHeight,
          units.height,
        ),
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(headline, style: textTheme.displaySmall?.copyWith(color: color)),
        if (sub != null) Text(sub, style: textTheme.bodyMedium?.copyWith(color: p.textSecondary)),
        const SizedBox(height: 16),
        GlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l.t(S.next24h), style: textTheme.titleSmall),
              const SizedBox(height: 10),
              HourlyChart(
                times: [for (final h in c.next24h) h.time],
                values: [for (final h in c.next24h) pick(h)],
                format: fmt,
                formatTime: (t) => _hm(context, t),
                color: color,
                emptyLabel: l.t(S.notAvailable),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.tips_and_updates_outlined, color: color, size: 20),
            const SizedBox(width: 10),
            Expanded(child: Text(explain, style: textTheme.bodyMedium)),
          ],
        ),
        if (c.sunrise != null && c.sunset != null) ...[
          const SizedBox(height: 16),
          Row(
            children: [
              Icon(Icons.wb_twilight_rounded, size: 18, color: p.alert),
              const SizedBox(width: 6),
              Text('${l.t(S.sunrise)} ${_hm(context, c.sunrise!)}', style: textTheme.bodySmall),
              const SizedBox(width: 16),
              Icon(Icons.nights_stay_outlined, size: 18, color: p.uv),
              const SizedBox(width: 6),
              Text('${l.t(S.sunset)} ${_hm(context, c.sunset!)}', style: textTheme.bodySmall),
            ],
          ),
        ],
      ],
    );
  }
}

// ───────────────────────────── Feeding score ─────────────────────────────

Future<void> showFeedingDetail(BuildContext context) {
  return showGlassSheet(
    context,
    title: context.l10n.t(S.feedingScore),
    builder: (ctx) => const _FeedingDetailBody(),
  );
}

class _FeedingDetailBody extends StatelessWidget {
  const _FeedingDetailBody();

  @override
  Widget build(BuildContext context) {
    final snapshot = context.watch<HomeController>().snapshot;
    if (snapshot == null) return const SizedBox.shrink();
    final l = context.l10n;
    final p = context.palette;
    final textTheme = Theme.of(context).textTheme;
    final a = snapshot.feeding;
    final color = feedingTierColor(p, a.tier);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            SizedBox.square(
              dimension: 110,
              child: CustomPaint(
                painter: _ScoreRingPainter(score: a.score, color: color, track: p.glassBorder),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('${a.score}', style: textTheme.headlineMedium?.copyWith(color: color)),
                      Text(l.t(S.scoreOutOf), style: textTheme.bodySmall),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 18),
            Expanded(child: Text(l.t(feedingTierLabel(a.tier)), style: textTheme.titleMedium?.copyWith(color: color))),
          ],
        ),
        const SizedBox(height: 20),
        Text(l.t(S.whyThisScore), style: textTheme.titleSmall),
        const SizedBox(height: 10),
        for (final impact in a.impacts)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: GlassCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              radius: 14,
              child: Row(
                children: [
                  Icon(
                    impact.points >= 0 ? Icons.trending_up_rounded : Icons.trending_down_rounded,
                    color: impact.points >= 0 ? p.sonar : p.danger,
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Expanded(child: Text(l.t(feedingFactorLabel(impact.factor)))),
                  Text(
                    '${impact.points > 0 ? '+' : ''}${impact.points}',
                    style: textTheme.titleSmall?.copyWith(color: impact.points >= 0 ? p.sonar : p.danger),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _ScoreRingPainter extends CustomPainter {
  _ScoreRingPainter({required this.score, required this.color, required this.track});

  final int score;
  final Color color;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(8);
    canvas.drawArc(
      rect,
      0,
      math.pi * 2,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 9
        ..color = track,
    );
    final sweep = math.pi * 2 * (score / 100);
    canvas.drawArc(
      rect,
      -math.pi / 2,
      sweep,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 12
        ..strokeCap = StrokeCap.round
        ..color = color.withValues(alpha: 0.35)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
    canvas.drawArc(
      rect,
      -math.pi / 2,
      sweep,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 9
        ..strokeCap = StrokeCap.round
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(covariant _ScoreRingPainter old) =>
      old.score != score || old.color != color || old.track != track;
}

// ───────────────────────────── Moon ─────────────────────────────

Future<void> showMoonDetail(BuildContext context) {
  return showGlassSheet(context, title: context.l10n.t(S.moon), builder: (ctx) => const _MoonDetailBody());
}

class _MoonDetailBody extends StatelessWidget {
  const _MoonDetailBody();

  @override
  Widget build(BuildContext context) {
    final snapshot = context.watch<HomeController>().snapshot;
    if (snapshot == null) return const SizedBox.shrink();
    final l = context.l10n;
    final p = context.palette;
    final textTheme = Theme.of(context).textTheme;
    final moon = snapshot.moon;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            MoonGlyph(fraction: moon.fraction, size: 96),
            const SizedBox(width: 20),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l.t(moonPhaseLabel(moon.phase)), style: textTheme.titleLarge),
                  const SizedBox(height: 4),
                  Text(
                    '${l.t(S.illumination)}: ${(moon.illumination * 100).round()}%',
                    style: textTheme.bodyMedium?.copyWith(color: p.accent),
                  ),
                  Text(
                    l.t(S.moonAge, {'day': moon.ageDays.toStringAsFixed(1)}),
                    style: textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        if (moon.isStrong)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              children: [
                Icon(Icons.bolt_rounded, color: p.sonar),
                const SizedBox(width: 6),
                Text(l.t(S.reasonMoonStrong), style: textTheme.titleSmall?.copyWith(color: p.sonar)),
              ],
            ),
          ),
        Text(l.t(S.moonBody), style: textTheme.bodyMedium),
      ],
    );
  }
}

// ───────────────────────────── Sonar ─────────────────────────────

Future<void> showSonarDetail(BuildContext context, {double? fishDepth, double? tappedDepth}) {
  final l = context.l10n;
  return showGlassSheet(
    context,
    title: fishDepth != null ? l.t(S.targetDetected) : l.t(S.sonarTitle),
    builder: (ctx) => _SonarDetailBody(fishDepth: fishDepth, tappedDepth: tappedDepth),
  );
}

class _SonarDetailBody extends StatelessWidget {
  const _SonarDetailBody({this.fishDepth, this.tappedDepth});

  final double? fishDepth;
  final double? tappedDepth;

  @override
  Widget build(BuildContext context) {
    final snapshot = context.watch<HomeController>().snapshot;
    final units = context.watch<SettingsController>().formatter;
    if (snapshot == null) return const SizedBox.shrink();
    final l = context.l10n;
    final p = context.palette;
    final textTheme = Theme.of(context).textTheme;
    final env = snapshot.sonar;

    Widget stat(IconData icon, String label, String value, Color color) => Expanded(
          child: GlassCard(
            radius: 14,
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, color: color, size: 18),
                const SizedBox(height: 6),
                Text(value, style: textTheme.titleMedium?.copyWith(color: color)),
                Text(label, style: textTheme.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (fishDepth != null) ...[
          Row(
            children: [
              Icon(Icons.set_meal_rounded, color: p.sonar, size: 30),
              const SizedBox(width: 10),
              Text(units.depth(fishDepth!), style: textTheme.displaySmall?.copyWith(color: p.sonar)),
            ],
          ),
          const SizedBox(height: 8),
          Text(l.t(S.targetBody, {'depth': units.depth(fishDepth!)}), style: textTheme.bodyMedium),
          const SizedBox(height: 16),
        ] else if (tappedDepth != null) ...[
          Text(units.depth(tappedDepth!), style: textTheme.displaySmall?.copyWith(color: p.accent)),
          const SizedBox(height: 8),
        ],
        Row(
          children: [
            stat(Icons.layers_rounded, l.t(S.activeZone), '${units.depth(env.zoneTop)}–${units.depth(env.zoneBottom)}', p.sonar),
            const SizedBox(width: 8),
            stat(Icons.flare_rounded, l.t(S.uvPenetration), units.depth(env.uvPenetrationDepth), p.uv),
            const SizedBox(width: 8),
            stat(Icons.visibility_rounded, l.t(S.clarity), l.t(clarityLabel(env.clarity)), p.accent),
          ],
        ),
        const SizedBox(height: 16),
        Text(
          l.t(S.sonarExplainBody, {
            'uv': units.depth(env.uvPenetrationDepth),
            'top': units.depth(env.zoneTop),
            'bottom': units.depth(env.zoneBottom),
          }),
          style: textTheme.bodyMedium,
        ),
        const SizedBox(height: 16),
        LureCard(advice: snapshot.lure, onTap: () => showLureDetail(context)),
      ],
    );
  }
}

// ───────────────────────────── Lure guide ─────────────────────────────

Future<void> showLureDetail(BuildContext context) {
  return showGlassSheet(context, title: context.l10n.t(S.lureTitle), builder: (ctx) => const _LureDetailBody());
}

class _LureDetailBody extends StatelessWidget {
  const _LureDetailBody();

  @override
  Widget build(BuildContext context) {
    final snapshot = context.watch<HomeController>().snapshot;
    if (snapshot == null) return const SizedBox.shrink();
    final l = context.l10n;
    final p = context.palette;
    final textTheme = Theme.of(context).textTheme;

    return Column(
      children: [
        for (final advice in LureAdvice.values)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: GlassCard(
              glowColor: advice == snapshot.lure ? p.uv : null,
              strong: advice == snapshot.lure,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      LureSwatches(advice: advice, size: 20),
                      const SizedBox(width: 4),
                      Expanded(child: Text(l.t(lureTitleLabel(advice)), style: textTheme.titleSmall)),
                      if (advice == snapshot.lure) Icon(Icons.check_circle_rounded, color: p.uv),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(l.t(lureBodyLabel(advice)), style: textTheme.bodySmall),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// Exposed for the clarity legend chip.
String clarityText(AppLocalizations l, WaterClarity clarity) => l.t(clarityLabel(clarity));

/// Exposed for the status bar.
String tierText(AppLocalizations l, FeedingTier tier) => l.t(feedingTierLabel(tier));
