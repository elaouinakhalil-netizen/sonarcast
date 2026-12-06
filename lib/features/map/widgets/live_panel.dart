import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/localization/app_localizations.dart';
import '../../../core/models/fishing_spot.dart';
import '../../../core/services/spot_conditions_service.dart';
import '../../../core/theme/sonar_palette.dart';
import '../../../core/utils/units.dart';
import '../../../shared/widgets/glass_card.dart';

/// Live weather / marine / tide or river data for a coordinate.
class LivePanel extends StatelessWidget {
  const LivePanel({super.key, required this.future, required this.waterType, required this.units});

  final Future<SpotSnapshot> future;
  final WaterType waterType;
  final UnitFormatter units;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    final textTheme = Theme.of(context).textTheme;

    return GlassCard(
      glowColor: p.accent,
      padding: const EdgeInsets.all(14),
      child: FutureBuilder<SpotSnapshot>(
        future: future,
        builder: (context, snap) {
          final header = Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: snap.hasData ? p.sonar : p.alert,
                  boxShadow: [BoxShadow(color: snap.hasData ? p.sonar : p.alert, blurRadius: 6)],
                ),
              ),
              const SizedBox(width: 8),
              Text(l.t(M.liveNow), style: textTheme.titleSmall),
            ],
          );
          if (snap.connectionState != ConnectionState.done) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                header,
                const SizedBox(height: 12),
                Row(
                  children: [
                    SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2, color: p.accent)),
                    const SizedBox(width: 10),
                    Expanded(child: Text(l.t(M.loadingLive), style: textTheme.bodySmall)),
                  ],
                ),
              ],
            );
          }
          final data = snap.data;
          if (data == null) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [header, const SizedBox(height: 10), Text(l.t(M.liveUnavailable), style: textTheme.bodySmall)],
            );
          }
          final c = data.conditions;
          final hmFmt = DateFormat.Hm(Localizations.localeOf(context).languageCode);
          final items = <(IconData, String, String, Color)>[
            (Icons.thermostat_rounded, l.t(S.airTemp), units.temp(c.airTemp), p.alert),
            (
              Icons.air_rounded,
              l.t(S.wind),
              '${units.speed(c.windSpeed)} · ${l.t(S.gusts, {'value': units.speed(c.windGusts)})}',
              p.accent,
            ),
            (Icons.speed_rounded, l.t(S.pressure), units.pressure(c.pressure), p.sonar),
            (Icons.wb_sunny_rounded, l.t(S.uvIndex), UnitFormatter.uv(c.uvIndex), p.uv),
            if (c.waterTemp != null) (Icons.water_rounded, l.t(S.waterTemp), units.temp(c.waterTemp!), p.accent),
            if (c.waveHeight != null)
              (
                Icons.waves_rounded,
                l.t(S.waves),
                '${units.height(c.waveHeight!)}${c.wavePeriod == null ? '' : ' · ${c.wavePeriod!.round()} s'}',
                p.accent,
              ),
            if (waterType == WaterType.saltwater && data.tideNow != null)
              (
                (data.tideRate ?? 0) >= 0 ? Icons.north_rounded : Icons.south_rounded,
                l.t(M.tideNow),
                '${units.height(data.tideNow!)} · ${(data.tideRate ?? 0) >= 0 ? l.t(F.rising) : l.t(F.falling)}',
                p.accent,
              ),
            if (data.nextHigh != null)
              (
                Icons.arrow_upward_rounded,
                l.t(M.nextHigh),
                '${hmFmt.format(data.nextHigh!.time)} · ${units.height(data.nextHigh!.height)}',
                p.accent,
              ),
            if (data.nextLow != null)
              (
                Icons.arrow_downward_rounded,
                l.t(M.nextLow),
                '${hmFmt.format(data.nextLow!.time)} · ${units.height(data.nextLow!.height)}',
                p.uv,
              ),
            if (waterType == WaterType.freshwater && data.riverDischarge != null)
              (
                Icons.water_rounded,
                l.t(M.riverFlow),
                '${data.riverDischarge!.toStringAsFixed(data.riverDischarge! < 10 ? 1 : 0)} m³/s'
                    '${data.riverDischargeMean == null ? '' : ' · ${l.t(M.riverNormal, {'v': data.riverDischargeMean!.toStringAsFixed(data.riverDischargeMean! < 10 ? 1 : 0)})}'}',
                p.sonar,
              ),
          ];

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              header,
              const SizedBox(height: 12),
              LayoutBuilder(
                builder: (context, constraints) {
                  final w = (constraints.maxWidth - 8) / 2;
                  return Wrap(
                    spacing: 8,
                    runSpacing: 10,
                    children: [
                      for (final (icon, label, value, color) in items)
                        SizedBox(
                          width: w,
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(icon, size: 16, color: color),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(value, style: textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700)),
                                    Text(label, style: textTheme.bodySmall?.copyWith(fontSize: 11)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  );
                },
              ),
              ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    Transform.rotate(
                      angle: (c.windDirection + 180) * math.pi / 180,
                      child: Icon(Icons.navigation_rounded, size: 14, color: p.accent),
                    ),
                    const SizedBox(width: 6),
                    Text('${l.t(S.wind)} ${c.windDirection.round()}°', style: textTheme.bodySmall),
                  ],
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}
