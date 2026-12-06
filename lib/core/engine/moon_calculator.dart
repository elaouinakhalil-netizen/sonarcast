import 'dart:math' as math;

enum MoonPhaseName {
  newMoon,
  waxingCrescent,
  firstQuarter,
  waxingGibbous,
  fullMoon,
  waningGibbous,
  lastQuarter,
  waningCrescent,
}

class MoonInfo {
  const MoonInfo({
    required this.ageDays,
    required this.fraction,
    required this.illumination,
    required this.phase,
  });

  /// Days since the last new moon (0 – 29.53).
  final double ageDays;

  /// Position in the synodic cycle (0 = new, 0.5 = full).
  final double fraction;

  /// Illuminated fraction of the disc (0 – 1).
  final double illumination;
  final MoonPhaseName phase;

  bool get isWaxing => fraction < 0.5;

  /// New or full moon ±~2 days: strongest tides and feeding activity.
  bool get isStrong => fraction < 0.07 || fraction > 0.93 || (fraction - 0.5).abs() < 0.07;
}

/// Mean synodic-month moon phase model (accuracy ≈ ±0.5 day), fully offline.
abstract final class MoonCalculator {
  static const double synodicMonth = 29.530588853;
  static final DateTime _referenceNewMoon = DateTime.utc(2000, 1, 6, 18, 14);

  static MoonInfo at(DateTime time) {
    final days = time.toUtc().difference(_referenceNewMoon).inSeconds / 86400.0;
    var fraction = (days / synodicMonth) % 1.0;
    if (fraction < 0) fraction += 1.0;
    final illumination = (1 - math.cos(2 * math.pi * fraction)) / 2;
    final index = ((fraction * 8) + 0.5).floor() % 8;
    return MoonInfo(
      ageDays: fraction * synodicMonth,
      fraction: fraction,
      illumination: illumination,
      phase: MoonPhaseName.values[index],
    );
  }
}
