import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/localization/app_localizations.dart';
import '../../../core/theme/sonar_palette.dart';
import '../../../core/utils/units.dart';
import '../../../shared/widgets/glass_card.dart';
import '../../../shared/widgets/moon_glyph.dart';
import '../home_controller.dart';
import '../home_labels.dart';

enum ConditionMetric { airTemp, waterTemp, wind, pressure, uv, waves }

class ConditionGrid extends StatelessWidget {
  const ConditionGrid({
    super.key,
    required this.snapshot,
    required this.units,
    required this.onMetricTap,
    required this.onMoonTap,
  });

  final HomeSnapshot snapshot;
  final UnitFormatter units;
  final ValueChanged<ConditionMetric> onMetricTap;
  final VoidCallback onMoonTap;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    final c = snapshot.conditions;
    final na = l.t(S.notAvailable);

    final trend = c.pressureTrend3h;
    final trendIcon = trend <= -0.8
        ? Icons.south_east_rounded
        : trend >= 0.8
            ? Icons.north_east_rounded
            : Icons.east_rounded;
    final trendLabel = trend <= -0.8
        ? l.t(S.trendFalling)
        : trend >= 0.8
            ? l.t(S.trendRising)
            : l.t(S.trendSteady);

    final uvColor = c.uvIndex >= 8
        ? p.danger
        : c.uvIndex >= 6
            ? p.alert
            : c.uvIndex >= 3
                ? p.uv
                : p.sonar;

    final tiles = <Widget>[
      _ConditionTile(
        icon: Icons.thermostat_rounded,
        label: l.t(S.airTemp),
        value: units.temp(c.airTemp),
        caption: l.t(S.feelsLike, {'value': units.temp(c.apparentTemp)}),
        color: p.alert,
        onTap: () => onMetricTap(ConditionMetric.airTemp),
      ),
      _ConditionTile(
        icon: Icons.water_rounded,
        label: l.t(S.waterTemp),
        value: c.waterTemp == null ? na : units.temp(c.waterTemp!),
        caption: c.waterTemp == null ? l.t(S.inlandNote) : '${l.t(S.clarity)}: ${l.t(clarityLabel(snapshot.clarity))}',
        color: p.accent,
        onTap: () => onMetricTap(ConditionMetric.waterTemp),
      ),
      _ConditionTile(
        icon: Icons.air_rounded,
        label: l.t(S.wind),
        value: units.speed(c.windSpeed),
        caption: l.t(S.gusts, {'value': units.speed(c.windGusts)}),
        color: p.textPrimary,
        trailing: Transform.rotate(
          angle: (c.windDirection + 180) * math.pi / 180,
          child: Icon(Icons.navigation_rounded, size: 20, color: p.accent),
        ),
        onTap: () => onMetricTap(ConditionMetric.wind),
      ),
      _ConditionTile(
        icon: Icons.speed_rounded,
        label: l.t(S.pressure),
        value: units.pressure(c.pressure),
        caption: trendLabel,
        color: p.sonar,
        trailing: Icon(trendIcon, size: 20, color: p.sonar),
        onTap: () => onMetricTap(ConditionMetric.pressure),
      ),
      _ConditionTile(
        icon: Icons.wb_sunny_rounded,
        label: l.t(S.uvIndex),
        value: UnitFormatter.uv(c.uvIndex),
        caption: '${l.t(S.cloudCover)} ${UnitFormatter.percent(c.cloudCover)}',
        color: uvColor,
        onTap: () => onMetricTap(ConditionMetric.uv),
      ),
      _ConditionTile(
        icon: Icons.waves_rounded,
        label: l.t(S.waves),
        value: c.waveHeight == null ? na : units.height(c.waveHeight!),
        caption: c.wavePeriod == null ? l.t(S.inlandNote) : l.t(S.wavePeriod, {'value': c.wavePeriod!.round().toString()}),
        color: p.accent,
        onTap: () => onMetricTap(ConditionMetric.waves),
      ),
      _ConditionTile(
        icon: Icons.nightlight_round,
        label: l.t(S.moon),
        value: '${(snapshot.moon.illumination * 100).round()}%',
        caption: l.t(moonPhaseLabel(snapshot.moon.phase)),
        color: p.textPrimary,
        trailing: MoonGlyph(fraction: snapshot.moon.fraction, size: 30),
        onTap: onMoonTap,
      ),
      _ConditionTile(
        icon: Icons.water_drop_outlined,
        label: l.t(S.humidity),
        value: UnitFormatter.percent(c.humidity),
        caption: '${l.t(S.cloudCover)} ${UnitFormatter.percent(c.cloudCover)}',
        color: p.textSecondary,
        onTap: () => onMetricTap(ConditionMetric.airTemp),
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        const spacing = 12.0;
        final tileWidth = (constraints.maxWidth - spacing) / 2;
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [for (final tile in tiles) SizedBox(width: tileWidth, child: tile)],
        );
      },
    );
  }
}

class _ConditionTile extends StatelessWidget {
  const _ConditionTile({
    required this.icon,
    required this.label,
    required this.value,
    required this.caption,
    required this.color,
    required this.onTap,
    this.trailing,
  });

  final IconData icon;
  final String label;
  final String value;
  final String caption;
  final Color color;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final textTheme = Theme.of(context).textTheme;
    return GlassCard(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
      radius: 18,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: color),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.labelSmall?.copyWith(color: p.textSecondary, fontSize: 10),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(value, style: textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
                ),
              ),
              if (trailing != null) trailing!,
            ],
          ),
          const SizedBox(height: 4),
          Text(
            caption,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: textTheme.bodySmall?.copyWith(fontSize: 11),
          ),
        ],
      ),
    );
  }
}
