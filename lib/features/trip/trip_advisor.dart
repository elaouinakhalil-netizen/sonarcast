import 'dart:math' as math;

import '../../core/engine/activity_engine.dart';
import '../../core/models/fishing_spot.dart';
import '../../core/models/forecast.dart';
import '../../core/models/tide.dart';
import 'gear_controller.dart';

enum AdviceLevel { good, info, caution, danger }

enum AdviceKind { storm, windSevere, wavesSevere, heat, cold, wind, waves, rain, uv, night, tideRising, tideFalling, bestWindow, allGood }

class TripAdvice {
  const TripAdvice(this.kind, this.level, {this.values = const {}, this.times = const {}, this.gear = const []});

  final AdviceKind kind;
  final AdviceLevel level;

  /// Raw metric numbers (°C, km/h, m, %) formatted by the UI.
  final Map<String, double> values;
  final Map<String, DateTime> times;
  final List<GearPreset> gear;
}

class TripBriefing {
  const TripBriefing({
    required this.departure,
    required this.hour,
    required this.advices,
    this.extraGear = const [],
    this.activityScore,
    this.tideHeight,
  });

  final DateTime departure;
  final ForecastHour hour;
  final List<TripAdvice> advices;

  /// Gear implied by the spot itself (e.g. life jacket offshore).
  final List<GearPreset> extraGear;
  final int? activityScore;
  final double? tideHeight;

  List<GearPreset> get suggestedGear => {for (final a in advices) ...a.gear, ...extraGear}.toList();
}

/// Turns the forecast around a departure time into safety & comfort advice.
abstract final class TripAdvisor {
  static TripBriefing? brief({
    required ForecastDay day,
    required DateTime departure,
    required DayActivity activity,
    TideSeries? tides,
    WaterEnvironment? environment,
    TerrainType? terrain,
  }) {
    final hour = day.hourAt(departure.hour);
    if (hour == null) return null;

    // Look at the first four hours of the session.
    final window = day.hours.where((h) => h.time.hour >= departure.hour && h.time.hour < departure.hour + 4).toList();
    double maxOf(double? Function(ForecastHour) pick) =>
        window.map(pick).whereType<double>().fold<double>(0, math.max);
    double? minOf(double? Function(ForecastHour) pick) {
      final v = window.map(pick).whereType<double>();
      return v.isEmpty ? null : v.reduce(math.min);
    }

    final temp = hour.airTemp ?? 0;
    final feels = minOf((h) => h.apparentTemp) ?? temp;
    final feelsMax = maxOf((h) => h.apparentTemp);
    final uv = maxOf((h) => h.uvIndex);
    final wind = maxOf((h) => h.windSpeed);
    final gust = maxOf((h) => h.windGusts);
    final wave = maxOf((h) => h.waveHeight);
    final rain = maxOf((h) => h.precipProbability);
    final storm = window.any((h) => (h.weatherCode ?? 0) >= 95);

    final advices = <TripAdvice>[];

    if (storm) {
      advices.add(const TripAdvice(AdviceKind.storm, AdviceLevel.danger));
    }
    if (gust >= 55 || wind >= 45) {
      advices.add(TripAdvice(AdviceKind.windSevere, AdviceLevel.danger, values: {'wind': wind, 'gust': gust}, gear: const [GearPreset.windproof]));
    } else if (wind >= 30 || gust >= 40) {
      advices.add(TripAdvice(AdviceKind.wind, AdviceLevel.caution, values: {'wind': wind, 'gust': gust}, gear: const [GearPreset.windproof]));
    }
    if (wave >= 3) {
      advices.add(TripAdvice(AdviceKind.wavesSevere, AdviceLevel.danger, values: {'wave': wave}, gear: const [GearPreset.spikes, GearPreset.lifeJacket]));
    } else if (wave >= 2) {
      advices.add(TripAdvice(AdviceKind.waves, AdviceLevel.caution, values: {'wave': wave}, gear: const [GearPreset.spikes]));
    }
    if (feelsMax >= 30 || (temp >= 28 && uv >= 6)) {
      advices.add(TripAdvice(
        AdviceKind.heat,
        AdviceLevel.caution,
        values: {'temp': math.max(feelsMax, temp), 'uv': uv},
        gear: const [GearPreset.uvShirt, GearPreset.sunglasses, GearPreset.water, GearPreset.sunscreen],
      ));
    } else if (uv >= 6) {
      advices.add(TripAdvice(
        AdviceKind.uv,
        AdviceLevel.info,
        values: {'uv': uv},
        gear: const [GearPreset.sunscreen, GearPreset.sunglasses, GearPreset.uvShirt],
      ));
    }
    if (feels <= 12 || (temp <= 14 && wind >= 25)) {
      advices.add(TripAdvice(
        AdviceKind.cold,
        AdviceLevel.caution,
        values: {'temp': feels},
        gear: const [GearPreset.thermal, GearPreset.windproof],
      ));
    }
    if (rain >= 50) {
      advices.add(TripAdvice(AdviceKind.rain, AdviceLevel.info, values: {'p': rain}, gear: const [GearPreset.rainGear]));
    }

    final sunrise = day.sunrise;
    final sunset = day.sunset;
    final dark = (sunrise != null && departure.isBefore(sunrise.subtract(const Duration(minutes: 20)))) ||
        (sunset != null && departure.isAfter(sunset));
    if (dark) {
      advices.add(const TripAdvice(AdviceKind.night, AdviceLevel.info, gear: [GearPreset.headlamp, GearPreset.phone]));
    }

    double? tideHeight;
    if (tides != null) {
      tideHeight = tides.heightAt(departure);
      final rate = tides.rateAt(departure) ?? 0;
      final upcoming = tides.extremes.where((e) => e.time.isAfter(departure));
      final nextHigh = upcoming.where((e) => e.type == TideType.high).firstOrNull;
      final nextLow = upcoming.where((e) => e.type == TideType.low).firstOrNull;
      if (rate > 0 && nextHigh != null) {
        final onRocks = terrain == TerrainType.rocky || environment == WaterEnvironment.coastalCliffs;
        advices.add(TripAdvice(
          AdviceKind.tideRising,
          onRocks ? AdviceLevel.caution : AdviceLevel.info,
          times: {'time': nextHigh.time},
        ));
      } else if (rate <= 0 && nextLow != null) {
        advices.add(TripAdvice(AdviceKind.tideFalling, AdviceLevel.info, times: {'time': nextLow.time}));
      }
    }

    // Best bite window within ±4 h of departure.
    HourActivity? best;
    for (final h in activity.hours) {
      if ((h.time.hour - departure.hour).abs() > 4) continue;
      if (best == null || h.score > best.score) best = h;
    }
    if (best != null) {
      advices.add(TripAdvice(
        AdviceKind.bestWindow,
        AdviceLevel.good,
        values: {'score': best.score.toDouble()},
        times: {'time': best.time},
      ));
    }

    final hasRisk = advices.any((a) => a.level == AdviceLevel.caution || a.level == AdviceLevel.danger);
    if (!hasRisk) advices.add(const TripAdvice(AdviceKind.allGood, AdviceLevel.good));
    advices.sort((a, b) => b.level.index.compareTo(a.level.index));

    final boat = environment == WaterEnvironment.offshore || environment == WaterEnvironment.reef;
    return TripBriefing(
      departure: departure,
      hour: hour,
      advices: advices,
      extraGear: boat ? const [GearPreset.lifeJacket, GearPreset.cooler] : const [],
      activityScore: activity.hourAt(departure.hour)?.score,
      tideHeight: tideHeight,
    );
  }
}
