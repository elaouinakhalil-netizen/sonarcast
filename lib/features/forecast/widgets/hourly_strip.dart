import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/engine/activity_engine.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/models/forecast.dart';
import '../../../core/models/tide.dart';
import '../../../core/settings/settings_controller.dart';
import '../../../core/theme/sonar_palette.dart';
import '../../../core/utils/units.dart';
import '../../../shared/widgets/glass_card.dart';
import '../../../shared/widgets/glass_sheet.dart';
import '../forecast_controller.dart';
import '../forecast_labels.dart';

/// Horizontally scrolling hour cards for the selected day.
class HourlyStrip extends StatelessWidget {
  const HourlyStrip({super.key, required this.insight, required this.settings, this.startHour = 0});

  final DayInsight insight;
  final SettingsController settings;
  final int startHour;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final textTheme = Theme.of(context).textTheme;
    final units = settings.formatter;
    final hours = insight.day.hours.where((h) => h.time.hour >= startHour).toList();

    return SizedBox(
      height: 178,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: hours.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final h = hours[i];
          final act = insight.activity.hourAt(h.time.hour);
          final color = act == null ? p.textSecondary : activityColor(p, act.level);
          return SizedBox(
            width: 80,
            child: GlassCard(
              radius: 18,
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
              glowColor: act != null && act.level == ActivityLevel.excellent ? p.sonar : null,
              onTap: () => showHourDetail(context, insight: insight, hour: h, activity: act, units: units),
              child: Column(
                children: [
                  Text(hm(context, h.time), style: textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  Icon(
                    weatherIcon(h.weatherCode, isDay: h.isDay),
                    size: 22,
                    color: weatherIconColor(p, h.weatherCode, isDay: h.isDay),
                  ),
                  const SizedBox(height: 4),
                  Text(h.airTemp == null ? '—' : units.temp(h.airTemp!), style: textTheme.titleSmall),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (h.windDirection != null)
                        Transform.rotate(
                          angle: (h.windDirection! + 180) * math.pi / 180,
                          child: Icon(Icons.navigation_rounded, size: 11, color: p.accent),
                        ),
                      const SizedBox(width: 2),
                      Flexible(
                        child: FittedBox(
                          child: Text(
                            h.windSpeed == null ? '—' : units.speed(h.windSpeed!),
                            style: textTheme.bodySmall?.copyWith(fontSize: 11),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (h.waveHeight != null)
                    Text(units.height(h.waveHeight!), style: textTheme.bodySmall?.copyWith(fontSize: 11, color: p.accent)),
                  const Spacer(),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: LinearProgressIndicator(
                      value: (act?.score ?? 0) / 100,
                      minHeight: 5,
                      color: color,
                      backgroundColor: p.glassBorder,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

Future<void> showHourDetail(
  BuildContext context, {
  required DayInsight insight,
  required ForecastHour hour,
  required HourActivity? activity,
  required UnitFormatter units,
}) {
  final l = context.l10n;
  return showGlassSheet(
    context,
    title: '${dayMonth(context, hour.time)} · ${hm(context, hour.time)}',
    builder: (ctx) {
      final p = ctx.palette;
      final textTheme = Theme.of(ctx).textTheme;
      final tides = insight.tides;
      final mid = hour.time.add(const Duration(minutes: 30));
      final tideH = tides?.heightAt(mid);
      final tideRate = tides?.rateAt(mid);
      final color = activity == null ? p.textSecondary : activityColor(p, activity.level);

      Widget metric(IconData icon, String label, String value, Color c) => GlassCard(
            radius: 14,
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Icon(icon, size: 18, color: c),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(value, style: textTheme.titleSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                      Text(label, style: textTheme.bodySmall?.copyWith(fontSize: 11), maxLines: 1, overflow: TextOverflow.ellipsis),
                    ],
                  ),
                ),
              ],
            ),
          );

      final metrics = <Widget>[
        if (hour.airTemp != null)
          metric(Icons.thermostat_rounded, l.t(S.airTemp), units.temp(hour.airTemp!), p.alert),
        if (hour.apparentTemp != null)
          metric(Icons.accessibility_new_rounded, l.t(S.feelsLike, {'value': ''}).trim(), units.temp(hour.apparentTemp!), p.alert),
        if (hour.windSpeed != null)
          metric(Icons.air_rounded, l.t(S.wind), '${units.speed(hour.windSpeed!)} · ${hour.windDirection?.round() ?? '—'}°', p.accent),
        if (hour.windGusts != null)
          metric(Icons.air_rounded, l.t(S.gusts, {'value': ''}).trim(), units.speed(hour.windGusts!), p.accent),
        if (hour.pressure != null)
          metric(Icons.speed_rounded, l.t(S.pressure), units.pressure(hour.pressure!), p.sonar),
        if (hour.uvIndex != null)
          metric(Icons.wb_sunny_rounded, l.t(S.uvIndex), UnitFormatter.uv(hour.uvIndex!), p.uv),
        if (hour.precipProbability != null)
          metric(Icons.umbrella_rounded, l.t(F.rainChance), UnitFormatter.percent(hour.precipProbability!), p.accent),
        if (hour.cloudCover != null)
          metric(Icons.cloud_rounded, l.t(S.cloudCover), UnitFormatter.percent(hour.cloudCover!), p.textSecondary),
        if (hour.waveHeight != null)
          metric(
            Icons.waves_rounded,
            l.t(S.waves),
            '${units.height(hour.waveHeight!)}${hour.wavePeriod == null ? '' : ' · ${hour.wavePeriod!.round()} s'}',
            p.accent,
          ),
        if (hour.waterTemp != null)
          metric(Icons.water_rounded, l.t(S.waterTemp), units.temp(hour.waterTemp!), p.accent),
        if (tideH != null)
          metric(
            (tideRate ?? 0) >= 0 ? Icons.north_rounded : Icons.south_rounded,
            l.t(F.tides),
            '${units.height(tideH)} · ${(tideRate ?? 0) >= 0 ? l.t(F.rising) : l.t(F.falling)}',
            p.accent,
          ),
      ];

      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (activity != null) ...[
            Row(
              children: [
                Text('${activity.score}', style: textTheme.displaySmall?.copyWith(color: color)),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(l.t(F.fishActivity), style: textTheme.bodySmall),
                      Text(l.t(activityLabel(activity.level)), style: textTheme.titleMedium?.copyWith(color: color)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            for (final (reason, points) in activity.reasons)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  children: [
                    Icon(
                      points >= 0 ? Icons.trending_up_rounded : Icons.trending_down_rounded,
                      size: 18,
                      color: points >= 0 ? p.sonar : p.danger,
                    ),
                    const SizedBox(width: 8),
                    Expanded(child: Text(l.t(activityReasonLabel(reason)))),
                    Text(
                      '${points > 0 ? '+' : ''}$points',
                      style: textTheme.titleSmall?.copyWith(color: points >= 0 ? p.sonar : p.danger),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 14),
          ],
          LayoutBuilder(
            builder: (context, constraints) {
              final w = (constraints.maxWidth - 8) / 2;
              return Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [for (final m in metrics) SizedBox(width: w, child: m)],
              );
            },
          ),
        ],
      );
    },
  );
}

/// Exposes the tide type icon for other widgets.
IconData tideIcon(TideType type) =>
    type == TideType.high ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded;
