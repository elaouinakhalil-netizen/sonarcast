import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/engine/activity_engine.dart';
import '../../core/engine/lunar_engine.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/models/fishing_spot.dart';
import '../../core/services/forecast_service.dart';
import '../../core/services/location_service.dart';
import '../../core/settings/settings_controller.dart';
import '../../core/theme/sonar_palette.dart';
import '../../core/utils/spot_time.dart';
import '../../core/utils/units.dart';
import '../../shared/widgets/glass_card.dart';
import '../../shared/widgets/glass_sheet.dart';
import '../map/spots_controller.dart';
import 'gear_controller.dart';
import 'gear_screen.dart';
import 'trip_advisor.dart';

/// "Start fishing trip": choose spot + departure, get a weather-aware briefing.
Future<void> showTripPlanner(BuildContext context, {FishingSpot? spot}) {
  return showGlassSheet(
    context,
    title: context.l10n.t(P.startTrip),
    builder: (ctx) => _TripPlanner(initialSpot: spot),
  );
}

class _TripPlanner extends StatefulWidget {
  const _TripPlanner({this.initialSpot});

  final FishingSpot? initialSpot;

  @override
  State<_TripPlanner> createState() => _TripPlannerState();
}

enum _Stage { form, loading, result, error }

class _TripPlannerState extends State<_TripPlanner> {
  String? _spotId;
  late DateTime _departure;
  _Stage _stage = _Stage.form;
  TripBriefing? _briefing;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _spotId = widget.initialSpot?.id;
    final now = DateTime.now();
    _departure = DateTime(now.year, now.month, now.day, now.hour + 1);
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _departure,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 14)),
    );
    if (picked != null) {
      setState(() => _departure = DateTime(picked.year, picked.month, picked.day, _departure.hour, _departure.minute));
    }
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(_departure));
    if (picked != null) {
      setState(() => _departure = DateTime(_departure.year, _departure.month, _departure.day, picked.hour, picked.minute));
    }
  }

  Future<void> _brief() async {
    final l = context.l10n;
    final spots = context.read<SpotsController>();
    final service = context.read<ForecastService>();
    final location = context.read<LocationService>();
    setState(() => _stage = _Stage.loading);

    try {
      final spot = _spotId == null ? null : spots.byId(_spotId!);
      double lat;
      double lon;
      if (spot != null) {
        lat = spot.latitude;
        lon = spot.longitude;
      } else {
        final loc = await location.current();
        if (!loc.ok) throw StateError(l.t(S.locationDenied));
        lat = loc.latitude!;
        lon = loc.longitude!;
      }
      final forecast = await service.fetch(lat, lon);
      // Departure is entered as the spot's wall-clock time.
      final dep = DateTime.utc(_departure.year, _departure.month, _departure.day, _departure.hour, _departure.minute);
      final day = forecast.days.where((d) => SpotTime.sameDay(d.date, dep)).firstOrNull;
      if (day == null) throw StateError(l.t(P.beyondForecast));
      final lunar = LunarEngine.day(
        day: day.date,
        utcOffsetSeconds: forecast.utcOffsetSeconds,
        latitude: lat,
        longitude: lon,
      );
      final tides = forecast.tidesFor(day.date);
      final activity = ActivityEngine.forDay(day: day, lunar: lunar, tides: tides);
      final briefing = TripAdvisor.brief(
        day: day,
        departure: dep,
        activity: activity,
        tides: tides,
        environment: spot?.environment,
        terrain: spot?.terrain,
      );
      if (briefing == null) throw StateError(l.t(P.beyondForecast));
      if (!mounted) return;
      setState(() {
        _briefing = briefing;
        _stage = _Stage.result;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorText = e is StateError ? e.message : l.t(P.briefingFailed);
        _stage = _Stage.error;
      });
    }
  }

  void _openChecklist() {
    final l = context.l10n;
    final gear = context.read<GearController>();
    final briefing = _briefing;
    if (briefing != null) {
      final added = gear.addSuggested(briefing.suggestedGear);
      if (added > 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l.t(P.addedToChecklist, {'n': '$added'})), behavior: SnackBarBehavior.floating),
        );
      }
    }
    final navigator = Navigator.of(context);
    navigator.pop();
    navigator.push(MaterialPageRoute<void>(builder: (_) => const GearScreen()));
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    final textTheme = Theme.of(context).textTheme;
    final spots = context.watch<SpotsController>();
    final units = context.watch<SettingsController>().formatter;
    final lang = Localizations.localeOf(context).languageCode;

    final options = <FishingSpot>[
      ...spots.mySpots,
      ...spots.entries.where((e) => !e.spot.isMine).take(10).map((e) => e.spot),
    ];
    if (widget.initialSpot != null && !options.any((s) => s.id == widget.initialSpot!.id)) {
      options.insert(0, widget.initialSpot!);
    }

    switch (_stage) {
      case _Stage.loading:
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 40),
          child: Column(
            children: [
              CircularProgressIndicator(color: p.accent),
              const SizedBox(height: 14),
              Text(l.t(P.loadingBriefing), style: textTheme.bodyMedium),
            ],
          ),
        );
      case _Stage.error:
        return Column(
          children: [
            Icon(Icons.cloud_off_rounded, size: 40, color: p.alert),
            const SizedBox(height: 10),
            Text(_errorText ?? l.t(P.briefingFailed), textAlign: TextAlign.center),
            const SizedBox(height: 14),
            OutlinedButton(onPressed: () => setState(() => _stage = _Stage.form), child: Text(l.t(S.retry))),
          ],
        );
      case _Stage.result:
        return _BriefingView(briefing: _briefing!, units: units, onChecklist: _openChecklist, onBack: () => setState(() => _stage = _Stage.form));
      case _Stage.form:
        break;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l.t(P.startTripBody), style: textTheme.bodyMedium?.copyWith(color: p.textSecondary)),
        const SizedBox(height: 16),
        Text(l.t(P.chooseSpot), style: textTheme.titleSmall),
        const SizedBox(height: 8),
        DropdownButtonFormField<String?>(
          value: _spotId,
          isExpanded: true,
          decoration: InputDecoration(
            filled: true,
            fillColor: p.glassFill,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
          ),
          items: [
            DropdownMenuItem<String?>(
              value: null,
              child: Row(children: [Icon(Icons.my_location_rounded, size: 18, color: p.accent), const SizedBox(width: 8), Text(l.t(P.myCurrentLocation))]),
            ),
            for (final s in options)
              DropdownMenuItem<String?>(
                value: s.id,
                child: Text(s.name, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: (v) => setState(() => _spotId = v),
        ),
        const SizedBox(height: 16),
        Text(l.t(P.departure), style: textTheme.titleSmall),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _pickDate,
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                icon: const Icon(Icons.event_rounded),
                label: Text(DateFormat.MMMEd(lang).format(_departure)),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _pickTime,
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                icon: const Icon(Icons.schedule_rounded),
                label: Text(DateFormat.Hm(lang).format(_departure)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        FilledButton.icon(
          onPressed: _brief,
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
          icon: const Icon(Icons.sailing_rounded),
          label: Text(l.t(P.getBriefing)),
        ),
      ],
    );
  }
}

class _BriefingView extends StatelessWidget {
  const _BriefingView({required this.briefing, required this.units, required this.onChecklist, required this.onBack});

  final TripBriefing briefing;
  final UnitFormatter units;
  final VoidCallback onChecklist;
  final VoidCallback onBack;

  (IconData, Color) _style(SonarPalette p, TripAdvice a) {
    final color = switch (a.level) {
      AdviceLevel.danger => p.danger,
      AdviceLevel.caution => p.alert,
      AdviceLevel.info => p.accent,
      AdviceLevel.good => p.sonar,
    };
    final icon = switch (a.kind) {
      AdviceKind.storm => Icons.thunderstorm_rounded,
      AdviceKind.windSevere || AdviceKind.wind => Icons.air_rounded,
      AdviceKind.wavesSevere || AdviceKind.waves => Icons.waves_rounded,
      AdviceKind.heat => Icons.local_fire_department_rounded,
      AdviceKind.uv => Icons.wb_sunny_rounded,
      AdviceKind.cold => Icons.ac_unit_rounded,
      AdviceKind.rain => Icons.umbrella_rounded,
      AdviceKind.night => Icons.flashlight_on_rounded,
      AdviceKind.tideRising => Icons.north_rounded,
      AdviceKind.tideFalling => Icons.south_rounded,
      AdviceKind.bestWindow => Icons.set_meal_rounded,
      AdviceKind.allGood => Icons.check_circle_rounded,
    };
    return (icon, color);
  }

  String _text(AppLocalizations l, BuildContext context, TripAdvice a) {
    String v(String k) => (a.values[k] ?? 0).toString();
    String time(String k) => a.times[k] == null ? '—' : DateFormat.Hm(l.locale.languageCode).format(a.times[k]!);
    return switch (a.kind) {
      AdviceKind.storm => l.t(P.adviceStorm),
      AdviceKind.windSevere => l.t(P.adviceWindSevere, {'gust': units.speed(a.values['gust'] ?? 0)}),
      AdviceKind.wind => l.t(P.adviceWind, {'wind': units.speed(a.values['wind'] ?? 0), 'gust': units.speed(a.values['gust'] ?? 0)}),
      AdviceKind.wavesSevere => l.t(P.adviceWavesSevere, {'wave': units.height(a.values['wave'] ?? 0)}),
      AdviceKind.waves => l.t(P.adviceWaves, {'wave': units.height(a.values['wave'] ?? 0)}),
      AdviceKind.heat => l.t(P.adviceHeat, {'temp': units.temp(a.values['temp'] ?? 0)}),
      AdviceKind.uv => l.t(P.adviceUv, {'uv': UnitFormatter.uv(a.values['uv'] ?? 0)}),
      AdviceKind.cold => l.t(P.adviceCold, {'temp': units.temp(a.values['temp'] ?? 0)}),
      AdviceKind.rain => l.t(P.adviceRain, {'p': (a.values['p'] ?? 0).round().toString()}),
      AdviceKind.night => l.t(P.adviceNight),
      AdviceKind.tideRising => l.t(P.adviceTideRising, {'time': time('time')}),
      AdviceKind.tideFalling => l.t(P.adviceTideFalling, {'time': time('time')}),
      AdviceKind.bestWindow => l.t(P.adviceBestWindow, {'time': time('time'), 'score': v('score').split('.').first}),
      AdviceKind.allGood => l.t(P.adviceAllGood),
    };
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    final textTheme = Theme.of(context).textTheme;
    final h = briefing.hour;
    final lang = l.locale.languageCode;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(Icons.sailing_rounded, color: p.accent),
            const SizedBox(width: 8),
            Text(l.t(P.briefingTitle), style: textTheme.titleMedium),
            const Spacer(),
            Text(DateFormat.MMMEd(lang).add_Hm().format(briefing.departure), style: textTheme.bodySmall),
          ],
        ),
        const SizedBox(height: 10),
        GlassCard(
          padding: const EdgeInsets.all(12),
          child: Wrap(
            spacing: 14,
            runSpacing: 6,
            children: [
              Text(l.t(P.conditionsAtDeparture), style: textTheme.labelLarge?.copyWith(color: p.accent)),
              if (h.airTemp != null) Text('🌡 ${units.temp(h.airTemp!)}'),
              if (h.windSpeed != null) Text('🌬 ${units.speed(h.windSpeed!)}'),
              if (h.waveHeight != null) Text('〰 ${units.height(h.waveHeight!)}'),
              if (h.uvIndex != null) Text('☀ UV ${UnitFormatter.uv(h.uvIndex!)}'),
              if (h.precipProbability != null) Text('☂ ${h.precipProbability!.round()}%'),
              if (briefing.tideHeight != null) Text('↕ ${units.height(briefing.tideHeight!)}'),
              if (briefing.activityScore != null) Text('🐟 ${briefing.activityScore}/100'),
            ],
          ),
        ),
        const SizedBox(height: 10),
        for (final a in briefing.advices)
          Builder(builder: (context) {
            final (icon, color) = _style(p, a);
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  color: color.withValues(alpha: 0.12),
                  border: Border.all(color: color.withValues(alpha: 0.6)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(icon, color: color),
                    const SizedBox(width: 10),
                    Expanded(child: Text(_text(l, context, a), style: textTheme.bodyMedium)),
                  ],
                ),
              ),
            );
          }),
        const SizedBox(height: 8),
        FilledButton.icon(
          onPressed: onChecklist,
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          icon: const Icon(Icons.checklist_rounded),
          label: Text(l.t(P.openChecklist)),
        ),
        TextButton(onPressed: onBack, child: Text(l.t(P.changeTrip))),
      ],
    );
  }
}
