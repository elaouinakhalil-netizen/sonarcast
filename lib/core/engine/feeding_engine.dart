import '../models/marine_conditions.dart';
import 'moon_calculator.dart';

enum FeedingTier { prime, good, fair, slow }

enum FeedingFactor {
  dawn,
  dusk,
  pressureFalling,
  pressureRising,
  pressureStable,
  moonStrong,
  windy,
  calmWind,
  overcast,
  midday,
}

class FeedingImpact {
  const FeedingImpact(this.factor, this.points);

  final FeedingFactor factor;
  final int points;
}

class FeedingAnalysis {
  const FeedingAnalysis({required this.score, required this.tier, required this.impacts});

  /// 0 – 100.
  final int score;
  final FeedingTier tier;
  final List<FeedingImpact> impacts;

  bool get isLowLight => impacts.any((i) => i.factor == FeedingFactor.dawn || i.factor == FeedingFactor.dusk);

  /// The two factors that best explain the current tier, for the status bar.
  List<FeedingFactor> get highlights {
    final positive = tier == FeedingTier.prime || tier == FeedingTier.good;
    final sorted = impacts.where((i) => positive ? i.points > 0 : i.points < 0).toList()
      ..sort((a, b) => positive ? b.points.compareTo(a.points) : a.points.compareTo(b.points));
    return sorted.take(2).map((i) => i.factor).toList(growable: false);
  }
}

/// Heuristic bite model combining light, barometric trend, moon phase, wind and cloud.
/// Phase 2 refines this with solunar major/minor periods and tide movement.
abstract final class FeedingEngine {
  static FeedingAnalysis analyze({required MarineConditions conditions, required MoonInfo moon}) {
    final c = conditions;
    var score = 42;
    final impacts = <FeedingImpact>[];

    void add(FeedingFactor factor, int points) {
      impacts.add(FeedingImpact(factor, points));
      score += points;
    }

    final now = c.localNow;
    final sunrise = c.sunrise;
    final sunset = c.sunset;
    if (sunrise != null && now.difference(sunrise).inMinutes.abs() <= 90) {
      add(FeedingFactor.dawn, 20);
    } else if (sunset != null && now.difference(sunset).inMinutes.abs() <= 90) {
      add(FeedingFactor.dusk, 20);
    } else if (c.isDay && c.uvIndex >= 4 && c.cloudCover < 50) {
      add(FeedingFactor.midday, -10);
    }

    final trend = c.pressureTrend3h;
    if (trend <= -0.8 && trend >= -4.0) {
      add(FeedingFactor.pressureFalling, 15);
    } else if (trend > 1.5) {
      add(FeedingFactor.pressureRising, -8);
    } else if (trend.abs() < 0.8) {
      add(FeedingFactor.pressureStable, 5);
    }

    if (moon.isStrong) add(FeedingFactor.moonStrong, 6);

    if (c.windSpeed > 35 || c.windGusts > 50) {
      add(FeedingFactor.windy, -15);
    } else if (c.windSpeed >= 5 && c.windSpeed <= 22) {
      add(FeedingFactor.calmWind, 6);
    }

    if (c.isDay && c.cloudCover >= 60) add(FeedingFactor.overcast, 6);

    final clamped = score.clamp(0, 100).toInt();
    final tier = clamped >= 75
        ? FeedingTier.prime
        : clamped >= 58
            ? FeedingTier.good
            : clamped >= 40
                ? FeedingTier.fair
                : FeedingTier.slow;

    return FeedingAnalysis(score: clamped, tier: tier, impacts: List.unmodifiable(impacts));
  }
}
