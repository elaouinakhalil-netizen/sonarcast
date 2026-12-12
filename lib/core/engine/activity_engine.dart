import 'dart:math' as math;

import '../models/forecast.dart';
import '../models/tide.dart';
import 'lunar_engine.dart';

enum ActivityLevel { excellent, good, fair, poor }

enum ActivityReason {
  majorPeriod,
  minorPeriod,
  dawn,
  dusk,
  strongMoon,
  movingTide,
  slackTide,
  pressureFalling,
  pressureRising,
  strongWind,
  brightMidday,
  roughSea,
  goodSurf,
  glassySea,
}

class HourActivity {
  const HourActivity({required this.time, required this.score, required this.level, required this.reasons});

  final DateTime time;
  final int score;
  final ActivityLevel level;
  final List<(ActivityReason, int)> reasons;
}

class DayActivity {
  const DayActivity({required this.score, required this.level, required this.hours});

  final int score;
  final ActivityLevel level;
  final List<HourActivity> hours;

  HourActivity? hourAt(int hour) {
    for (final h in hours) {
      if (h.time.hour == hour) return h;
    }
    return null;
  }

  /// Best two-hour stretch of the day.
  HourActivity? get peak {
    if (hours.isEmpty) return null;
    return hours.reduce((a, b) => b.score > a.score ? b : a);
  }
}

/// Fish activity prediction combining solunar periods, light, moon phase,
/// tidal flow, barometric trend and wind.
abstract final class ActivityEngine {
  static ActivityLevel levelFor(int score) => score >= 75
      ? ActivityLevel.excellent
      : score >= 55
          ? ActivityLevel.good
          : score >= 40
              ? ActivityLevel.fair
              : ActivityLevel.poor;

  static DayActivity forDay({required ForecastDay day, required LunarDay lunar, TideSeries? tides}) {
    // Peak tidal flow of the day, to normalise current strength.
    var maxRate = 0.0;
    if (tides != null) {
      for (var m = 0; m < 24 * 60; m += 20) {
        final r = tides.rateAt(day.date.add(Duration(minutes: m)));
        if (r != null) maxRate = math.max(maxRate, r.abs());
      }
    }

    final result = <HourActivity>[];
    for (final hour in day.hours) {
      final t = hour.time.add(const Duration(minutes: 30));
      final reasons = <(ActivityReason, int)>[];
      // Calibrated so that one good factor alone gives "fair": "good" and
      // "excellent" need several factors lining up (light + solunar + tide).
      var score = 30;
      void add(ActivityReason r, int p) {
        reasons.add((r, p));
        score += p;
      }

      if (lunar.majors.any((w) => w.contains(t))) {
        add(ActivityReason.majorPeriod, 18);
      } else if (lunar.minors.any((w) => w.contains(t))) {
        add(ActivityReason.minorPeriod, 9);
      }

      final sunrise = day.sunrise;
      final sunset = day.sunset;
      if (sunrise != null && t.difference(sunrise).inMinutes.abs() <= 75) {
        add(ActivityReason.dawn, 18);
      } else if (sunset != null && t.difference(sunset).inMinutes.abs() <= 75) {
        add(ActivityReason.dusk, 18);
      } else if (hour.isDay && (hour.uvIndex ?? 0) >= 4 && (hour.cloudCover ?? 0) < 50) {
        // Bright sun on clear, shallow coastal water pushes fish deep or into cover.
        add(ActivityReason.brightMidday, -10);
      }

      if (lunar.illumination.isStrong) add(ActivityReason.strongMoon, 5);

      if (tides != null && maxRate > 0.01) {
        final rate = tides.rateAt(t);
        if (rate != null) {
          final flow = rate.abs() / maxRate;
          if (flow > 0.55) {
            add(ActivityReason.movingTide, 14);
          } else if (flow < 0.15) {
            add(ActivityReason.slackTide, -6);
          }
        }
      }

      final trend = hour.pressureTrend3h;
      if (trend != null) {
        if (trend <= -0.8 && trend >= -4) {
          add(ActivityReason.pressureFalling, 10);
        } else if (trend > 1.5) {
          add(ActivityReason.pressureRising, -8);
        }
      }

      if ((hour.windSpeed ?? 0) > 35 || (hour.windGusts ?? 0) > 50) {
        add(ActivityReason.strongWind, -15);
      }

      // Sea state matters a lot from the shore.
      final waves = hour.waveHeight;
      if (waves != null) {
        if (waves > 2.5) {
          add(ActivityReason.roughSea, -14);
        } else if (waves >= 0.5 && waves <= 1.5) {
          add(ActivityReason.goodSurf, 6);
        } else if (waves < 0.25 && hour.isDay) {
          add(ActivityReason.glassySea, -5);
        }
      }

      final clamped = score.clamp(0, 100).toInt();
      result.add(HourActivity(
        time: hour.time,
        score: clamped,
        level: levelFor(clamped),
        reasons: List.unmodifiable(reasons),
      ));
    }

    if (result.isEmpty) {
      return const DayActivity(score: 0, level: ActivityLevel.poor, hours: []);
    }
    final scores = result.map((h) => h.score).toList()..sort((a, b) => b.compareTo(a));
    final top = scores.take(4).reduce((a, b) => a + b) / math.min(4, scores.length);
    final mean = scores.reduce((a, b) => a + b) / scores.length;
    final dayScore = (top * 0.6 + mean * 0.4).round();
    return DayActivity(score: dayScore, level: levelFor(dayScore), hours: List.unmodifiable(result));
  }
}
