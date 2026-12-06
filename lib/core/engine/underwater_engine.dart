import 'dart:ui' show Color;

import '../models/marine_conditions.dart';
import 'feeding_engine.dart';

enum WaterClarity { clear, moderate, murky }

enum LureAdvice { natural, uvReactive, highVisibility, darkSilhouette }

/// Estimates water clarity from swell and wind (sediment stirred up).
abstract final class ClarityEstimator {
  static WaterClarity estimate(MarineConditions c) {
    final wave = c.waveHeight;
    if (wave == null) {
      return c.windSpeed > 30 ? WaterClarity.murky : WaterClarity.moderate;
    }
    if (wave >= 1.8 || c.windSpeed > 40) return WaterClarity.murky;
    if (wave >= 0.8 || c.windSpeed > 25) return WaterClarity.moderate;
    return WaterClarity.clear;
  }
}

/// Inputs for the Sonar / UV canvas.
class SonarEnvironment {
  const SonarEnvironment({
    required this.maxDepth,
    required this.uvPenetrationDepth,
    required this.zoneTop,
    required this.zoneBottom,
    required this.fishCount,
    required this.clarity,
    required this.uvIndex,
    required this.isDay,
    required this.feedingScore,
  });

  final double maxDepth;
  final double uvPenetrationDepth;
  final double zoneTop;
  final double zoneBottom;
  final int fishCount;
  final WaterClarity clarity;
  final double uvIndex;
  final bool isDay;
  final int feedingScore;

  factory SonarEnvironment.derive({
    required MarineConditions conditions,
    required WaterClarity clarity,
    required FeedingAnalysis feeding,
  }) {
    const maxDepth = 30.0;
    final c = conditions;

    final clarityFactor = switch (clarity) {
      WaterClarity.clear => 2.4,
      WaterClarity.moderate => 1.4,
      WaterClarity.murky => 0.6,
    };
    final cloudDamping = 1 - (c.cloudCover / 100) * 0.35;
    final uvDepth = c.isDay
        ? (c.uvIndex * clarityFactor * cloudDamping).clamp(1.5, 26.0).toDouble()
        : 0.4;

    double center;
    if (!c.isDay || feeding.isLowLight) {
      center = 4.0; // Low light: fish ride up to feed.
    } else {
      center = (uvDepth * 0.9 + 3).clamp(3.0, 20.0).toDouble();
    }
    final temp = c.waterTemp ?? c.airTemp;
    if (temp > 26) center += 3; // Seek cooler layers.
    if (temp < 12) center += 4; // Seek stable deeper water.
    center = center.clamp(3.0, maxDepth - 9).toDouble();

    final halfWidth = clarity == WaterClarity.murky ? 4.0 : 3.0;
    final top = (center - halfWidth).clamp(1.0, maxDepth - 8).toDouble();
    final bottom = (center + halfWidth).clamp(top + 2, maxDepth - 6).toDouble();

    return SonarEnvironment(
      maxDepth: maxDepth,
      uvPenetrationDepth: uvDepth,
      zoneTop: top,
      zoneBottom: bottom,
      fishCount: 3 + (feeding.score / 100 * 7).round(),
      clarity: clarity,
      uvIndex: c.uvIndex,
      isDay: c.isDay,
      feedingScore: feeding.score,
    );
  }
}

abstract final class LureAdvisor {
  static LureAdvice advise({
    required bool isDay,
    required bool lowLight,
    required double uvIndex,
    required WaterClarity clarity,
  }) {
    if (!isDay) return LureAdvice.darkSilhouette;
    if (clarity == WaterClarity.murky) return LureAdvice.highVisibility;
    if (lowLight || uvIndex < 3 || clarity == WaterClarity.moderate) return LureAdvice.uvReactive;
    return LureAdvice.natural;
  }

  static List<Color> swatches(LureAdvice advice) => switch (advice) {
        LureAdvice.natural => const [Color(0xFFC9D6DF), Color(0xFF6E8CA0), Color(0xFFE8E2D0)],
        LureAdvice.uvReactive => const [Color(0xFFB7FF00), Color(0xFFFF5FA2), Color(0xFFF2FFF8)],
        LureAdvice.highVisibility => const [Color(0xFFB7FF00), Color(0xFFFF7A00), Color(0xFFFFD400)],
        LureAdvice.darkSilhouette => const [Color(0xFF141414), Color(0xFF5B2A86), Color(0xFF2B1B4A)],
      };
}
