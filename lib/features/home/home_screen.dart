import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/localization/app_localizations.dart';
import '../../core/services/location_service.dart';
import '../../core/settings/settings_controller.dart';
import '../../core/theme/sonar_palette.dart';
import '../../core/engine/lunar_engine.dart';
import '../../core/models/tide.dart';
import '../../shared/widgets/app_background.dart';
import '../../shared/widgets/glass_card.dart';
import '../../shared/widgets/section_header.dart';
import '../forecast/forecast_controller.dart';
import '../forecast/forecast_labels.dart';
import '../lunar/lunar_controller.dart';
import '../lunar/lunar_screen.dart';
import '../settings/settings_screen.dart';
import '../trip/gear_controller.dart';
import '../trip/gear_screen.dart';
import '../trip/trip_planner.dart';
import 'home_controller.dart';
import 'home_labels.dart';
import 'widgets/condition_grid.dart';
import 'widgets/detail_sheets.dart';
import 'widgets/lure_card.dart';
import 'widgets/sonar_visualizer.dart';
import '../premium/premium_gate.dart';
import '../shell/shell_controller.dart';
import '../map/spot_labels.dart';
import '../map/spots_controller.dart';
import '../map/widgets/spot_marker.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'dart:async';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  S _greetingKey(int hour) {
    if (hour < 5) return S.greetingNight;
    if (hour < 12) return S.greetingMorning;
    if (hour < 17) return S.greetingAfternoon;
    if (hour < 21) return S.greetingEvening;
    return S.greetingNight;
  }

  @override
  Widget build(BuildContext context) {
    final home = context.watch<HomeController>();
    final forecast = context.watch<ForecastController>();
    final l = context.l10n;
    final p = context.palette;
    final textTheme = Theme.of(context).textTheme;
    final snapshot = home.snapshot;

    final hour = snapshot?.conditions.localNow.hour ?? DateTime.now().hour;
    final place = snapshot?.place;
    final locationText = place == null
        ? (snapshot == null ? l.t(S.locating) : l.t(S.unknownSpot))
        : [place.locality, place.countryName].whereType<String>().join(', ');
    final lang = Localizations.localeOf(context).languageCode;
    final date = DateFormat.MMMMEEEEd(lang).format(DateTime.now());

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: Theme.of(context).brightness == Brightness.dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          bottom: false,
          child: RefreshIndicator(
            color: p.accent,
            onRefresh: () async {
              await Future.wait([home.refresh(force: true), forecast.load(force: true)]);
            },
            child: ListView(
              padding: EdgeInsets.fromLTRB(18, 10, 18, 32 + MediaQuery.paddingOf(context).bottom),
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                // Header: greeting, place and date, settings.
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(l.t(_greetingKey(hour)), style: textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                          const SizedBox(height: 2),
                          InkWell(
                            onTap: () => home.refresh(force: true),
                            borderRadius: BorderRadius.circular(8),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.place_rounded, size: 14, color: p.accent),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    '${locationText.isEmpty ? l.t(S.unknownSpot) : locationText} · $date',
                                    style: textTheme.bodySmall,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (home.isRefreshing)
                      Padding(
                        padding: const EdgeInsetsDirectional.only(end: 6),
                        child: SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2, color: p.accent)),
                      ),
                    IconButton(
                      tooltip: l.t(S.settings),
                      onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const SettingsScreen())),
                      icon: Icon(Icons.settings_outlined, color: p.textSecondary),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _HomeBody(home: home, forecast: forecast),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Simple, calm home: a compact verdict, today's best times, then the
/// details (water, weather, moon, sun) as easy rows that open more.
class _HomeBody extends StatelessWidget {
  const _HomeBody({required this.home, required this.forecast});

  final HomeController home;
  final ForecastController forecast;

  @override
  Widget build(BuildContext context) {
    final snapshot = home.snapshot;
    if (snapshot == null) {
      if (home.status == HomeStatus.error) return _ErrorPanel(home: home);
      return const _LoadingPanel();
    }

    final l = context.l10n;
    final p = context.palette;
    final units = context.watch<SettingsController>().formatter;
    final textTheme = Theme.of(context).textTheme;
    final c = snapshot.conditions;
    final shell = context.read<ShellController>();
    final today = forecast.insights.isEmpty ? null : forecast.insights.first;
    final now = DateTime.now();

    void openTides() => shell.go(AppTab.tides);

    // Day verdict: today's activity when the forecast is ready, else "now".
    final score = today?.activity.score ?? snapshot.feeding.score;
    final verdict = today != null ? l.t(activityLabel(today.activity.level)) : l.t(feedingTierLabel(snapshot.feeding.tier));
    final scoreColor = score >= 75
        ? p.sonar
        : score >= 58
            ? p.accent
            : score >= 42
                ? p.alert
                : p.danger;

    // Best windows of the day: runs of good hours, or the two best hours.
    final windows = <(DateTime, DateTime, int)>[];
    if (today != null) {
      final hours = today.activity.hours;
      DateTime? start;
      var best = 0;
      for (var i = 0; i < hours.length; i++) {
        final h = hours[i];
        final good = h.score >= 58;
        if (good) {
          start ??= h.time;
          if (h.score > best) best = h.score;
        }
        final last = i == hours.length - 1;
        if (start != null && (!good || last)) {
          windows.add((start, good && last ? h.time.add(const Duration(hours: 1)) : h.time, best));
          start = null;
          best = 0;
        }
      }
      if (windows.isEmpty && hours.isNotEmpty) {
        final sorted = List.of(hours)..sort((a, b) => b.score.compareTo(a.score));
        for (final h in sorted.take(2)) {
          windows.add((h.time, h.time.add(const Duration(hours: 1)), h.score));
        }
        windows.sort((a, b) => a.$1.compareTo(b.$1));
      }
    }
    final bestWindow = windows.isEmpty ? null : (List.of(windows)..sort((a, b) => b.$3.compareTo(a.$3))).first;

    // Next tide turn.
    TideExtreme? nextTide;
    final tides = today?.tides;
    if (tides != null) {
      for (final e in tides.extremes) {
        if (e.time.isAfter(now)) {
          nextTide = e;
          break;
        }
      }
    }

    final lunar = today?.lunar;
    final day = today?.day;
    SolunarWindow? nextSolunar;
    var nextIsMajor = false;
    if (lunar != null) {
      for (final w in [...lunar.majors, ...lunar.minors]..sort((a, b) => a.start.compareTo(b.start))) {
        if (w.end.isAfter(now)) {
          nextSolunar = w;
          nextIsMajor = lunar.majors.contains(w);
          break;
        }
      }
    }

    String t(DateTime d) => hm(context, d);
    final trend = c.pressureTrend3h;
    final trendText = trend <= -0.8
        ? l.t(S.trendFalling)
        : trend >= 0.8
            ? l.t(S.trendRising)
            : l.t(S.trendSteady);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Compact verdict.
        GlassCard(
          onTap: () => showFeedingDetail(context),
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              SizedBox.square(
                dimension: 56,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    CircularProgressIndicator(
                      value: score / 100,
                      strokeWidth: 5,
                      color: scoreColor,
                      backgroundColor: p.glassFillStrong,
                      strokeCap: StrokeCap.round,
                    ),
                    Text('$score', style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(verdict, style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 2),
                    Text(
                      bestWindow != null
                          ? '${l.t(F.bestToday)}: ${t(bestWindow.$1)} – ${t(bestWindow.$2)}'
                          : l.t(F.loadingForecast),
                      style: textTheme.bodySmall,
                    ),
                    if (bestWindow != null && bestWindow.$2.isAfter(now)) ...[
                      const SizedBox(height: 4),
                      _Countdown(start: bestWindow.$1, end: bestWindow.$2),
                    ],
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: p.textSecondary),
            ],
          ),
        ),
        if (home.hasNetworkError || home.locationFailure != null)
          Padding(padding: const EdgeInsets.only(top: 10), child: _InlineWarning(home: home)),

        // 2. Best times today.
        if (windows.isNotEmpty) ...[
          SectionHeader(title: l.t(F.bestToday)),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final w in windows)
                ActionChip(
                  onPressed: openTides,
                  avatar: Icon(Icons.set_meal_rounded, size: 16, color: w == bestWindow ? const Color(0xFF2A1A00) : p.accent),
                  label: Text('${t(w.$1)} – ${t(w.$2)}'),
                  backgroundColor: w == bestWindow ? p.alert : null,
                  side: w == bestWindow ? BorderSide(color: p.alert) : null,
                  labelStyle: textTheme.labelLarge?.copyWith(
                    color: w == bestWindow ? const Color(0xFF2A1A00) : p.textPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
            ],
          ),
        ],

        // Nearby spots on a small map: one tap opens the full map.
        SectionHeader(
          title: l.t(F.nearbySpots),
          trailing: TextButton(onPressed: () => shell.go(AppTab.map), child: Text('${l.t(F.openMap)} ›')),
        ),
        const _NearbyMapCard(),

        // 3. Water and weather.
        SectionHeader(
          title: l.t(S.conditionsNow),
          trailing: Text(l.t(S.updatedAt, {'time': t(c.fetchedAt)}), style: textTheme.bodySmall),
        ),
        _RowsCard(rows: [
          _InfoRow(
            icon: Icons.waves_rounded,
            color: p.accent,
            label: l.t(F.tides),
            value: nextTide == null
                ? (tides == null ? '—' : l.t(F.slack))
                : '${l.t(nextTide.type == TideType.high ? F.highTide : F.lowTide)} ${t(nextTide.time)}',
            sub: nextTide == null ? null : units.height(nextTide.height),
            onTap: openTides,
          ),
          _InfoRow(
            icon: Icons.air_rounded,
            color: p.sonar,
            label: l.t(S.wind),
            value: units.speed(c.windSpeed),
            sub: '${l.t(S.gusts)} ${units.speed(c.windGusts)}',
            onTap: () => showConditionDetail(context, ConditionMetric.wind),
          ),
          if (c.waveHeight != null)
            _InfoRow(
              icon: Icons.tsunami_rounded,
              color: p.accent,
              label: l.t(S.waves),
              value: units.height(c.waveHeight!),
              sub: c.wavePeriod == null ? null : '${c.wavePeriod!.round()} s',
              onTap: () => showConditionDetail(context, ConditionMetric.waves),
            ),
          _InfoRow(
            icon: Icons.thermostat_rounded,
            color: p.alert,
            label: c.waterTemp != null ? l.t(S.waterTemp) : l.t(S.airTemp),
            value: units.temp(c.waterTemp ?? c.airTemp),
            sub: c.waterTemp != null ? '${l.t(S.airTemp)} ${units.temp(c.airTemp)}' : null,
            onTap: () => showConditionDetail(context, c.waterTemp != null ? ConditionMetric.waterTemp : ConditionMetric.airTemp),
          ),
          _InfoRow(
            icon: Icons.speed_rounded,
            color: p.uv,
            label: l.t(S.pressure),
            value: units.pressure(c.pressure),
            sub: trendText,
            onTap: () => showConditionDetail(context, ConditionMetric.pressure),
          ),
        ]),
        if (!c.hasMarine)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(l.t(S.inlandNote), style: textTheme.bodySmall),
          ),

        // Underwater view: where the fish likely sit and how deep UV light
        // reaches right now, with what the estimate is based on.
        SectionHeader(title: l.t(S.sonarTitle), badge: PremiumBadge(label: l.t(S.premium))),
        PremiumGate(
          feature: l.t(S.sonarTitle),
          minHeight: 360,
          child: GlassCard(
            padding: const EdgeInsets.fromLTRB(12, 14, 12, 12),
            glowColor: p.accent,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(color: p.sonar.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(10)),
                      child: Icon(Icons.radar_rounded, size: 20, color: p.sonar),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l.t(F.fishZone, {
                              'a': units.depth(snapshot.sonar.zoneTop),
                              'b': units.depth(snapshot.sonar.zoneBottom),
                            }),
                            style: textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
                          ),
                          Text(l.t(S.sonarSubtitle), style: textTheme.bodySmall?.copyWith(fontSize: 11)),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: SonarVisualizer(
                    environment: snapshot.sonar,
                    depthLabel: units.depth,
                    height: 260,
                    onFishTap: (depth) => showSonarDetail(context, fishDepth: depth),
                    onWaterTap: (depth) => showSonarDetail(context, tappedDepth: depth),
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _SonarChip(
                      color: p.sonar,
                      icon: Icons.set_meal_rounded,
                      label: '${l.t(S.activeZone)} ${units.depth(snapshot.sonar.zoneTop)}–${units.depth(snapshot.sonar.zoneBottom)}',
                      onTap: () => showSonarDetail(context),
                    ),
                    _SonarChip(
                      color: p.uv,
                      icon: Icons.wb_sunny_outlined,
                      label: '${l.t(S.uvPenetration)} ${units.depth(snapshot.sonar.uvPenetrationDepth)}',
                      onTap: () => showConditionDetail(context, ConditionMetric.uv),
                    ),
                    _SonarChip(
                      color: p.accent,
                      icon: Icons.water_drop_outlined,
                      label: '${l.t(S.clarity)}: ${l.t(clarityLabel(snapshot.clarity))}',
                      onTap: () => showSonarDetail(context),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.info_outline_rounded, size: 14, color: p.textSecondary),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        l.t(F.sonarBasis, {
                          'w': c.waterTemp == null ? '—' : units.temp(c.waterTemp!),
                          'uv': c.uvIndex.toStringAsFixed(0),
                        }),
                        style: textTheme.bodySmall?.copyWith(fontSize: 11),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),

        // 4. Moon and sun.
        SectionHeader(title: '${l.t(S.moon)} · ${l.t(F.solunar)}'),
        _RowsCard(rows: [
          _InfoRow(
            icon: Icons.nightlight_round,
            color: p.alert,
            label: l.t(moonPhaseLabel(snapshot.moon.phase)),
            value: '${(snapshot.moon.illumination * 100).round()}%',
            sub: l.t(S.illumination),
            onTap: () => openMoonScreen(context),
          ),
          if (lunar != null)
            _InfoRow(
              icon: Icons.brightness_3_rounded,
              color: p.textSecondary,
              label: '${l.t(F.moonrise)} / ${l.t(F.moonset)}',
              value: '${lunar.rise == null ? '—' : t(lunar.rise!)} / ${lunar.set == null ? '—' : t(lunar.set!)}',
              onTap: () => openMoonScreen(context),
            ),
          if (nextSolunar != null)
            _InfoRow(
              icon: Icons.bolt_rounded,
              color: p.sonar,
              label: l.t(nextIsMajor ? F.major : F.minor),
              value: '${t(nextSolunar.start)} – ${t(nextSolunar.end)}',
              sub: l.t(F.solunar),
              onTap: () => openMoonScreen(context),
            ),
          if (day?.sunrise != null || day?.sunset != null)
            _InfoRow(
              icon: Icons.wb_twilight_rounded,
              color: p.alert,
              label: '${l.t(S.sunrise)} / ${l.t(S.sunset)}',
              value: '${day?.sunrise == null ? '—' : t(day!.sunrise!)} / ${day?.sunset == null ? '—' : t(day!.sunset!)}',
              onTap: openTides,
            ),
        ]),

        // 5. Lure.
        SectionHeader(title: l.t(S.lureTitle)),
        LureCard(advice: snapshot.lure, onTap: () => showLureDetail(context)),

        // 6. Next days.
        if (forecast.insights.length > 1) ...[
          SectionHeader(title: l.t(F.nextDays)),
          Row(
            children: [
              for (var i = 1; i < forecast.insights.length && i <= 3; i++) ...[
                if (i > 1) const SizedBox(width: 8),
                Expanded(
                  child: GlassCard(
                    onTap: () {
                      forecast.select(i);
                      openTides();
                    },
                    padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                    child: Column(
                      children: [
                        Text(
                          DateFormat.E(Localizations.localeOf(context).languageCode).format(forecast.insights[i].day.date),
                          style: textTheme.bodySmall,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${forecast.insights[i].activity.score}',
                          style: textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800, color: p.accent),
                        ),
                        Text(
                          l.t(activityLabel(forecast.insights[i].activity.level)),
                          style: textTheme.bodySmall?.copyWith(fontSize: 11),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],

        // 7. Trip tools.
        const SizedBox(height: 22),
        const _TripRow(),
        if (context.watch<SettingsController>().background == BackgroundChoice.photo)
          Padding(
            padding: const EdgeInsets.only(top: 18),
            child: Text(
              kDefaultBackgroundCredit,
              textAlign: TextAlign.center,
              style: textTheme.bodySmall?.copyWith(fontSize: 10, color: p.textSecondary.withValues(alpha: 0.8)),
            ),
          ),
      ],
    );
  }
}

/// A card holding several [_InfoRow]s separated by thin lines.
class _RowsCard extends StatelessWidget {
  const _RowsCard({required this.rows});

  final List<Widget> rows;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return GlassCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) Divider(height: 1, thickness: 0.6, indent: 52, color: p.glassBorder),
            rows[i],
          ],
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.icon, required this.color, required this.label, required this.value, this.sub, this.onTap});

  final IconData icon;
  final Color color;
  final String label;
  final String value;
  final String? sub;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final textTheme = Theme.of(context).textTheme;
    return InkWell(
      onTap: onTap == null
          ? null
          : () {
              HapticFeedback.selectionClick();
              onTap!();
            },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(color: color.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(9)),
              child: Icon(icon, size: 17, color: color),
            ),
            const SizedBox(width: 12),
            Expanded(child: Text(label, style: textTheme.bodyMedium, maxLines: 1, overflow: TextOverflow.ellipsis)),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(value, style: textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700)),
                if (sub != null) Text(sub!, style: textTheme.bodySmall?.copyWith(fontSize: 11)),
              ],
            ),
            if (onTap != null) ...[
              const SizedBox(width: 4),
              Icon(Icons.chevron_right_rounded, size: 18, color: p.textSecondary),
            ],
          ],
        ),
      ),
    );
  }
}

class _LoadingPanel extends StatefulWidget {
  const _LoadingPanel();

  @override
  State<_LoadingPanel> createState() => _LoadingPanelState();
}

class _LoadingPanelState extends State<_LoadingPanel> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..repeat(reverse: true);

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    return AnimatedBuilder(
      animation: _pulse,
      builder: (context, _) {
        final opacity = 0.35 + 0.4 * _pulse.value;
        Widget block(double height) => Opacity(
              opacity: opacity,
              child: Container(
                height: height,
                decoration: BoxDecoration(
                  color: p.glassFill,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: p.glassBorder),
                ),
              ),
            );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.radar, color: p.accent.withValues(alpha: opacity + 0.2)),
                const SizedBox(width: 8),
                Text(l.t(S.locating), style: Theme.of(context).textTheme.bodyMedium),
              ],
            ),
            const SizedBox(height: 14),
            block(64),
            const SizedBox(height: 14),
            Row(children: [Expanded(child: block(110)), const SizedBox(width: 12), Expanded(child: block(110))]),
            const SizedBox(height: 12),
            Row(children: [Expanded(child: block(110)), const SizedBox(width: 12), Expanded(child: block(110))]),
            const SizedBox(height: 14),
            block(300),
          ],
        );
      },
    );
  }
}

class _ErrorPanel extends StatelessWidget {
  const _ErrorPanel({required this.home});

  final HomeController home;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    final textTheme = Theme.of(context).textTheme;
    final failure = home.locationFailure;

    final (IconData icon, String message, String action, Future<void> Function() onAction) = switch (failure) {
      LocationFailure.serviceDisabled => (
          Icons.location_off_rounded,
          l.t(S.locationOff),
          l.t(S.openSettings),
          () async {
            await home.locationService.openLocationSettings();
          },
        ),
      LocationFailure.deniedForever => (
          Icons.lock_outline_rounded,
          l.t(S.locationDeniedForever),
          l.t(S.openSettings),
          () async {
            await home.locationService.openAppSettings();
          },
        ),
      LocationFailure.denied => (
          Icons.location_searching_rounded,
          l.t(S.locationDenied),
          l.t(S.retry),
          () => home.refresh(force: true),
        ),
      _ => (
          Icons.cloud_off_rounded,
          l.t(S.loadError),
          l.t(S.retry),
          () => home.refresh(force: true),
        ),
    };

    return GlassCard(
      glowColor: p.alert,
      padding: const EdgeInsets.all(22),
      child: Column(
        children: [
          Icon(icon, size: 44, color: p.alert),
          const SizedBox(height: 14),
          Text(message, textAlign: TextAlign.center, style: textTheme.bodyMedium),
          const SizedBox(height: 18),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            alignment: WrapAlignment.center,
            children: [
              FilledButton.icon(
                onPressed: onAction,
                icon: const Icon(Icons.arrow_forward_rounded),
                label: Text(action),
              ),
              if (failure == LocationFailure.serviceDisabled || failure == LocationFailure.deniedForever)
                OutlinedButton(
                  onPressed: () => home.refresh(force: true),
                  child: Text(l.t(S.retry)),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _InlineWarning extends StatelessWidget {
  const _InlineWarning({required this.home});

  final HomeController home;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    final message = home.locationFailure != null ? l.t(S.locationDenied) : l.t(S.loadError);
    return GlassCard(
      onTap: () => home.refresh(force: true),
      radius: 14,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      glowColor: p.alert,
      child: Row(
        children: [
          Icon(Icons.warning_amber_rounded, color: p.alert, size: 18),
          const SizedBox(width: 10),
          Expanded(child: Text(message, style: Theme.of(context).textTheme.bodySmall)),
          Icon(Icons.refresh_rounded, color: p.alert, size: 18),
        ],
      ),
    );
  }
}

void openMoonScreen(BuildContext context) {
  context.read<LunarController>().ensureLoaded();
  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const LunarScreen()));
}

class _TripRow extends StatelessWidget {
  const _TripRow();

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    final textTheme = Theme.of(context).textTheme;
    final gear = context.watch<GearController>();

    Widget tile({required IconData icon, required Color color, required String title, required String sub, required VoidCallback onTap}) =>
        Expanded(
          child: GlassCard(
            onTap: onTap,
            glowColor: color,
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, color: color),
                const SizedBox(height: 8),
                Text(title, style: textTheme.titleSmall, maxLines: 2),
                const SizedBox(height: 2),
                Text(sub, style: textTheme.bodySmall?.copyWith(fontSize: 11), maxLines: 2, overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
        );

    return Row(
      children: [
        tile(
          icon: Icons.sailing_rounded,
          color: p.accent,
          title: l.t(P.startTrip),
          sub: l.t(P.startTripShort),
          onTap: () => showTripPlanner(context),
        ),
        const SizedBox(width: 12),
        tile(
          icon: Icons.checklist_rounded,
          color: p.sonar,
          title: l.t(P.gearTitle),
          sub: l.t(P.packed, {'a': '${gear.packedCount}', 'b': '${gear.items.length}'}),
          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const GearScreen())),
        ),
      ],
    );
  }
}

class _SonarChip extends StatelessWidget {
  const _SonarChip({required this.color, required this.icon, required this.label, required this.onTap});

  final Color color;
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          color: color.withValues(alpha: 0.12),
          border: Border.all(color: color.withValues(alpha: 0.45)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 6),
            Text(label, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: color, fontWeight: FontWeight.w700)),
          ],
        ),
      ),
    );
  }
}

/// "2 h 10 min until the best time", or "Best time is now, until 19:30".
/// Ticks every minute so the screen always shows when to go.
class _Countdown extends StatefulWidget {
  const _Countdown({required this.start, required this.end});

  final DateTime start;
  final DateTime end;

  @override
  State<_Countdown> createState() => _CountdownState();
}

class _CountdownState extends State<_Countdown> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    final now = DateTime.now();
    if (now.isAfter(widget.end)) return const SizedBox.shrink();
    final live = !now.isBefore(widget.start);
    final String text;
    if (live) {
      text = l.t(F.bestNow, {'end': hm(context, widget.end)});
    } else {
      final left = widget.start.difference(now);
      final h = left.inHours;
      final m = left.inMinutes % 60;
      text = l.t(F.countdownTo, {'t': h > 0 ? '${h}h ${m.toString().padLeft(2, '0')}min' : '${m}min'});
    }
    return Row(
      children: [
        Icon(live ? Icons.bolt_rounded : Icons.schedule_rounded, size: 15, color: p.alert),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            text,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(color: p.alert, fontWeight: FontWeight.w800),
          ),
        ),
      ],
    );
  }
}

/// A small, still map with the closest spots, then the nearest one by name.
class _NearbyMapCard extends StatelessWidget {
  const _NearbyMapCard();

  static const _tiles = String.fromEnvironment(
    'MAP_TILES_SAT',
    defaultValue: 'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}',
  );

  @override
  Widget build(BuildContext context) {
    final spots = context.watch<SpotsController>();
    final shell = context.read<ShellController>();
    final l = context.l10n;
    final p = context.palette;
    final units = context.watch<SettingsController>().formatter;
    final textTheme = Theme.of(context).textTheme;

    void openMap([String? id]) {
      if (id != null) spots.select(id);
      shell.go(AppTab.map);
    }

    if (!spots.hasPosition) {
      return GlassCard(
        onTap: openMap,
        child: Row(
          children: [
            Icon(Icons.map_rounded, color: p.accent),
            const SizedBox(width: 12),
            Expanded(child: Text(l.t(F.openMap), style: textTheme.bodyMedium)),
            if (spots.isLocating) SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2, color: p.accent)),
          ],
        ),
      );
    }

    final me = LatLng(spots.userLatitude!, spots.userLongitude!);
    final nearby = spots.entries.where((e) => e.distanceKm != null && e.distanceKm! <= 60).take(3).toList();

    return GlassCard(
      padding: EdgeInsets.zero,
      onTap: openMap,
      child: Column(
        children: [
          ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
            child: SizedBox(
              height: 150,
              child: IgnorePointer(
                child: FlutterMap(
                  options: MapOptions(
                    initialCenter: me,
                    initialZoom: nearby.isEmpty ? 11 : 10.5,
                    interactionOptions: const InteractionOptions(flags: InteractiveFlag.none),
                  ),
                  children: [
                    TileLayer(urlTemplate: _tiles, userAgentPackageName: 'com.sonarcast.app', maxZoom: 19),
                    MarkerLayer(markers: [
                      for (final e in nearby)
                        Marker(
                          point: LatLng(e.spot.latitude, e.spot.longitude),
                          width: SpotMarker.width,
                          height: SpotMarker.height,
                          alignment: Alignment.topCenter,
                          child: SpotMarker(spot: e.spot),
                        ),
                      Marker(
                        point: me,
                        width: 22,
                        height: 22,
                        child: Container(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.white,
                            border: Border.all(color: p.accent, width: 4),
                            boxShadow: [BoxShadow(color: p.accent.withValues(alpha: 0.6), blurRadius: 10)],
                          ),
                        ),
                      ),
                    ]),
                  ],
                ),
              ),
            ),
          ),
          for (var i = 0; i < nearby.length; i++) ...[
            if (i > 0) Divider(height: 1, thickness: 0.6, indent: 16, endIndent: 16, color: p.glassBorder),
            InkWell(
              onTap: () => openMap(nearby[i].spot.id),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                child: Row(
                  children: [
                    Icon(Icons.place_rounded, size: 18, color: p.alert),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        spotTitle(l, nearby[i].spot),
                        style: textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${units.distance(nearby[i].distanceKm!)} · ${l.t(terrainLabel(nearby[i].spot.terrain))}',
                      style: textTheme.bodySmall,
                    ),
                    Icon(Icons.chevron_right_rounded, size: 18, color: p.textSecondary),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
