import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/localization/app_localizations.dart';
import '../../core/services/location_service.dart';
import '../../core/settings/settings_controller.dart';
import '../../core/theme/sonar_palette.dart';
import '../../core/utils/spot_time.dart';
import '../../core/utils/units.dart';
import '../../shared/widgets/glass_card.dart';
import '../../shared/widgets/section_header.dart';
import '../home/home_screen.dart' show openMoonScreen;
import '../shell/shell_controller.dart';
import '../premium/entitlement_controller.dart';
import '../premium/premium_gate.dart';
import 'forecast_controller.dart';
import 'forecast_labels.dart';
import 'widgets/day_selector.dart';
import 'widgets/hourly_strip.dart';
import 'widgets/solunar_card.dart';
import 'widgets/tide_chart.dart';

class ForecastScreen extends StatelessWidget {
  const ForecastScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<ForecastController>();
    final settings = context.watch<SettingsController>();
    final l = context.l10n;
    final p = context.palette;
    final textTheme = Theme.of(context).textTheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final place = controller.place;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: const [Colors.transparent, Colors.transparent],
            ),
          ),
          child: SafeArea(
            bottom: false,
            child: RefreshIndicator(
              color: p.accent,
              onRefresh: () => controller.load(force: true),
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.only(bottom: 32),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 12, 12, 8),
                    child: Row(
                      children: [
                        IconButton(
                          tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                          onPressed: () => context.read<ShellController>().go(AppTab.home),
                          icon: const BackButtonIcon(),
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(l.t(F.forecastTitle), style: textTheme.headlineSmall),
                              if (place != null)
                                Row(
                                  children: [
                                    Icon(
                                      controller.targetName != null ? Icons.place_rounded : Icons.my_location_rounded,
                                      size: 13,
                                      color: p.accent,
                                    ),
                                    const SizedBox(width: 4),
                                    Flexible(
                                      child: Text(
                                        [place.locality, place.countryName].whereType<String>().join(', '),
                                        style: textTheme.bodySmall,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                              if (controller.targetName != null)
                                TextButton.icon(
                                  style: TextButton.styleFrom(padding: EdgeInsets.zero, visualDensity: VisualDensity.compact),
                                  onPressed: controller.useMyLocation,
                                  icon: Icon(Icons.gps_fixed_rounded, size: 16, color: p.accent),
                                  label: Text(l.t(M.useMyLocation), style: TextStyle(color: p.accent)),
                                ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: l.t(F.navMoon),
                          onPressed: () => openMoonScreen(context),
                          icon: Icon(Icons.nightlight_round, color: p.accent),
                        ),
                        if (controller.isBusy)
                          SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2, color: p.accent))
                        else
                          IconButton(
                            onPressed: () => controller.load(force: true),
                            icon: Icon(Icons.refresh_rounded, color: p.accent),
                          ),
                      ],
                    ),
                  ),
                  ..._content(context, controller, settings),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _content(BuildContext context, ForecastController controller, SettingsController settings) {
    final l = context.l10n;
    final p = context.palette;
    final insight = controller.selected;
    final forecast = controller.forecast;

    if (insight == null || forecast == null) {
      if (controller.status == ForecastStatus.error) {
        return [
          Padding(
            padding: const EdgeInsets.all(16),
            child: _ForecastError(controller: controller),
          ),
        ];
      }
      return [
        Padding(
          padding: const EdgeInsets.all(24),
          child: Row(
            children: [
              SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2, color: p.accent)),
              const SizedBox(width: 12),
              Text(l.t(F.loadingForecast)),
            ],
          ),
        ),
      ];
    }

    final isToday = controller.isToday(insight);
    final now = forecast.spotNow;
    final nowMinute = SpotTime.minuteOfDay(now, insight.day.date);
    final index = controller.selectedIndex;

    return [
      DaySelector(
        insights: controller.insights,
        selected: index,
        onSelect: (i) {
          if (i > 0 && !context.read<EntitlementController>().isPremium) {
            showPaywall(context);
          } else {
            controller.select(i);
          }
        },
        settings: settings,
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SectionHeader(title: '${dayTitle(context, index, insight.day.date)} · ${dayMonth(context, insight.day.date)}'),
            _DaySummary(insight: insight, units: settings.formatter),
            SectionHeader(title: l.t(F.tides)),
            TideChartCard(
              key: ValueKey(insight.day.date),
              insight: insight,
              isToday: isToday,
              nowMinute: nowMinute,
              settings: settings,
            ),
            SectionHeader(title: l.t(F.solunar)),
            PremiumGate(
              feature: l.t(F.solunar),
              minHeight: 200,
              child: SolunarCard(insight: insight, nowMinute: isToday ? nowMinute : null),
            ),
            SectionHeader(title: l.t(F.hourByHour)),
          ],
        ),
      ),
      HourlyStrip(
        key: ValueKey('hours-${insight.day.date}'),
        insight: insight,
        settings: settings,
        startHour: isToday ? now.hour : 0,
      ),
    ];
  }
}

class _DaySummary extends StatelessWidget {
  const _DaySummary({required this.insight, required this.units});

  final DayInsight insight;
  final UnitFormatter units;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    final textTheme = Theme.of(context).textTheme;
    final day = insight.day;
    final act = insight.activity;
    final color = activityColor(p, act.level);
    final peak = act.peak;

    Widget stat(IconData icon, String value, String label, Color c) => Padding(
          padding: const EdgeInsetsDirectional.only(end: 14, bottom: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 16, color: c),
              const SizedBox(width: 5),
              Text(value, style: textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(width: 4),
              Text(label, style: textTheme.bodySmall?.copyWith(fontSize: 11)),
            ],
          ),
        );

    return GlassCard(
      glowColor: color,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(weatherIcon(day.weatherCode), size: 40, color: weatherIconColor(p, day.weatherCode)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${day.tempMax == null ? '—' : units.temp(day.tempMax!)} / ${day.tempMin == null ? '—' : units.temp(day.tempMin!)}',
                      style: textTheme.titleLarge,
                    ),
                    Text(
                      '${l.t(S.sunrise)} ${hmOrDash(context, day.sunrise)} · ${l.t(S.sunset)} ${hmOrDash(context, day.sunset)}',
                      style: textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text('${act.score}', style: textTheme.headlineMedium?.copyWith(color: color)),
                  Text(l.t(activityLabel(act.level)), style: textTheme.labelSmall?.copyWith(color: color)),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            children: [
              if (day.windMax != null) stat(Icons.air_rounded, units.speed(day.windMax!), l.t(F.windMax), p.accent),
              if (day.waveMax != null) stat(Icons.waves_rounded, units.height(day.waveMax!), l.t(S.waves), p.accent),
              if (day.uvMax != null) stat(Icons.wb_sunny_rounded, UnitFormatter.uv(day.uvMax!), l.t(F.uvMax), p.uv),
              if (day.precipProbabilityMax != null)
                stat(Icons.umbrella_rounded, UnitFormatter.percent(day.precipProbabilityMax!), l.t(F.rainChance), p.accent),
              if (peak != null)
                stat(Icons.set_meal_rounded, hm(context, peak.time), l.t(F.fishActivity), color),
            ],
          ),
        ],
      ),
    );
  }
}

class _ForecastError extends StatelessWidget {
  const _ForecastError({required this.controller});

  final ForecastController controller;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    final failure = controller.locationFailure;
    final message = switch (failure) {
      LocationFailure.serviceDisabled => l.t(S.locationOff),
      LocationFailure.deniedForever => l.t(S.locationDeniedForever),
      LocationFailure.denied => l.t(S.locationDenied),
      _ => l.t(S.loadError),
    };
    final opensSettings = failure == LocationFailure.serviceDisabled || failure == LocationFailure.deniedForever;

    return GlassCard(
      glowColor: p.alert,
      padding: const EdgeInsets.all(22),
      child: Column(
        children: [
          Icon(Icons.cloud_off_rounded, size: 42, color: p.alert),
          const SizedBox(height: 12),
          Text(message, textAlign: TextAlign.center),
          const SizedBox(height: 16),
          Wrap(
            spacing: 10,
            alignment: WrapAlignment.center,
            children: [
              if (opensSettings)
                FilledButton(
                  onPressed: () => failure == LocationFailure.serviceDisabled
                      ? controller.locationService.openLocationSettings()
                      : controller.locationService.openAppSettings(),
                  child: Text(l.t(S.openSettings)),
                ),
              OutlinedButton(onPressed: () => controller.load(force: true), child: Text(l.t(S.retry))),
            ],
          ),
        ],
      ),
    );
  }
}
