import 'dart:math' as math;

import '../utils/spot_time.dart';
import 'moon_calculator.dart';

/// Moon position, illumination, rise/set and solunar periods.
///
/// Astronomy follows the well-known low-precision formulas used by SunCalc
/// (V. Agafonkin, BSD-2), based on "Astronomy Answers" by Dr. Louis Strous.
/// Accuracy: a few minutes for rise/set — plenty for fishing plans.

class MoonIllumination {
  const MoonIllumination({required this.fraction, required this.phase});

  /// Illuminated fraction of the disc (0 – 1).
  final double fraction;

  /// Synodic phase (0 = new, 0.25 = first quarter, 0.5 = full, 0.75 = last quarter).
  final double phase;

  MoonPhaseName get phaseName => MoonPhaseName.values[((phase * 8) + 0.5).floor() % 8];

  bool get isStrong => phase < 0.07 || phase > 0.93 || (phase - 0.5).abs() < 0.07;

  bool get isQuarter => (phase - 0.25).abs() < 0.06 || (phase - 0.75).abs() < 0.06;

  double get ageDays => phase * MoonCalculator.synodicMonth;
}

enum SolunarKind { major, minor }

class SolunarWindow {
  const SolunarWindow({required this.kind, required this.center, required this.start, required this.end});

  final SolunarKind kind;
  final DateTime center;
  final DateTime start;
  final DateTime end;

  bool contains(DateTime t) => !t.isBefore(start) && t.isBefore(end);
}

/// Moon facts for one spot-local day.
class LunarDay {
  const LunarDay({
    required this.date,
    required this.illumination,
    required this.distanceKm,
    this.rise,
    this.set,
    this.transit,
    this.underfoot,
    this.majors = const [],
    this.minors = const [],
  });

  final DateTime date;
  final MoonIllumination illumination;
  final double distanceKm;
  final DateTime? rise;
  final DateTime? set;
  final DateTime? transit;
  final DateTime? underfoot;
  final List<SolunarWindow> majors;
  final List<SolunarWindow> minors;

  List<SolunarWindow> get windows =>
      [...majors, ...minors]..sort((a, b) => a.start.compareTo(b.start));
}

abstract final class LunarEngine {
  static const _rad = math.pi / 180;
  static const _dayMs = 86400000;
  static const _j1970 = 2440588;
  static const _j2000 = 2451545;
  static const _e = _rad * 23.4397;

  static double _toDays(DateTime utc) =>
      utc.millisecondsSinceEpoch / _dayMs - 0.5 + _j1970 - _j2000;

  static double _rightAscension(double l, double b) =>
      math.atan2(math.sin(l) * math.cos(_e) - math.tan(b) * math.sin(_e), math.cos(l));

  static double _declination(double l, double b) =>
      math.asin(math.sin(b) * math.cos(_e) + math.cos(b) * math.sin(_e) * math.sin(l));

  static double _altitude(double h, double phi, double dec) =>
      math.asin(math.sin(phi) * math.sin(dec) + math.cos(phi) * math.cos(dec) * math.cos(h));

  static double _siderealTime(double d, double lw) => _rad * (280.16 + 360.9856235 * d) - lw;

  static double _refraction(double h) {
    final hh = h < 0 ? 0.0 : h;
    return 0.0002967 / math.tan(hh + 0.00312536 / (hh + 0.08901179));
  }

  static ({double dec, double ra}) _sunCoords(double d) {
    final m = _rad * (357.5291 + 0.98560028 * d);
    final c = _rad * (1.9148 * math.sin(m) + 0.02 * math.sin(2 * m) + 0.0003 * math.sin(3 * m));
    final l = m + c + _rad * 102.9372 + math.pi;
    return (dec: _declination(l, 0), ra: _rightAscension(l, 0));
  }

  static ({double ra, double dec, double dist}) _moonCoords(double d) {
    final l0 = _rad * (218.316 + 13.176396 * d);
    final m = _rad * (134.963 + 13.064993 * d);
    final f = _rad * (93.272 + 13.229350 * d);
    final l = l0 + _rad * 6.289 * math.sin(m);
    final b = _rad * 5.128 * math.sin(f);
    final dt = 385001 - 20905 * math.cos(m);
    return (ra: _rightAscension(l, b), dec: _declination(l, b), dist: dt);
  }

  /// Moon altitude above the horizon in radians (with refraction).
  static double altitude(DateTime utc, double latitude, double longitude) {
    final lw = _rad * -longitude;
    final phi = _rad * latitude;
    final d = _toDays(utc);
    final c = _moonCoords(d);
    final h = _siderealTime(d, lw) - c.ra;
    final alt = _altitude(h, phi, c.dec);
    return alt + _refraction(alt);
  }

  static double distanceKm(DateTime utc) => _moonCoords(_toDays(utc)).dist;

  static MoonIllumination illumination(DateTime utc) {
    final d = _toDays(utc);
    final s = _sunCoords(d);
    final m = _moonCoords(d);
    const sunDist = 149598000.0;
    final phi = math.acos(
      math.sin(s.dec) * math.sin(m.dec) + math.cos(s.dec) * math.cos(m.dec) * math.cos(s.ra - m.ra),
    );
    final inc = math.atan2(sunDist * math.sin(phi), m.dist - sunDist * math.cos(phi));
    final angle = math.atan2(
      math.cos(s.dec) * math.sin(s.ra - m.ra),
      math.sin(s.dec) * math.cos(m.dec) - math.cos(s.dec) * math.sin(m.dec) * math.cos(s.ra - m.ra),
    );
    return MoonIllumination(
      fraction: (1 + math.cos(inc)) / 2,
      phase: 0.5 + 0.5 * inc * (angle < 0 ? -1 : 1) / math.pi,
    );
  }

  /// Full moon facts for spot-local [day]. Without coordinates only the
  /// phase/illumination are filled in.
  static LunarDay day({
    required DateTime day,
    required int utcOffsetSeconds,
    double? latitude,
    double? longitude,
  }) {
    final spotMidnight = SpotTime.dayOf(day);
    final midnightUtc = SpotTime.toUtc(spotMidnight, utcOffsetSeconds);
    final noonUtc = midnightUtc.add(const Duration(hours: 12));
    final illum = illumination(noonUtc);
    final dist = distanceKm(noonUtc);
    if (latitude == null || longitude == null) {
      return LunarDay(date: spotMidnight, illumination: illum, distanceKm: dist);
    }

    DateTime spot(DateTime utc) => SpotTime.fromUtc(utc, utcOffsetSeconds);
    DateTime at(double hours) => midnightUtc.add(Duration(seconds: (hours * 3600).round()));

    // Rise / set: quadratic interpolation over 2-hour windows.
    const hc = 0.133 * _rad;
    double alt(double hours) => altitude(at(hours), latitude, longitude) - hc;
    var h0 = alt(0);
    double? rise;
    double? set;
    for (var i = 1; i <= 24; i += 2) {
      final h1 = alt(i.toDouble());
      final h2 = alt(i + 1.0);
      final a = (h0 + h2) / 2 - h1;
      final b = (h2 - h0) / 2;
      final xe = -b / (2 * a);
      final ye = (a * xe + b) * xe + h1;
      final disc = b * b - 4 * a * h1;
      var roots = 0;
      var x1 = 0.0;
      var x2 = 0.0;
      if (disc >= 0 && a != 0) {
        final dx = math.sqrt(disc) / (a.abs() * 2);
        x1 = xe - dx;
        x2 = xe + dx;
        if (x1.abs() <= 1) roots++;
        if (x2.abs() <= 1) roots++;
        if (x1 < -1) x1 = x2;
      }
      if (roots == 1) {
        if (h0 < 0) {
          rise ??= i + x1;
        } else {
          set ??= i + x1;
        }
      } else if (roots == 2) {
        rise ??= i + (ye < 0 ? x2 : x1);
        set ??= i + (ye < 0 ? x1 : x2);
      }
      if (rise != null && set != null) break;
      h0 = h2;
    }

    // Upper / lower transit: altitude extremes sampled every 10 minutes.
    var maxI = 0;
    var minI = 0;
    var maxA = -10.0;
    var minA = 10.0;
    final samples = <double>[];
    for (var i = 0; i <= 144; i++) {
      final a = altitude(at(i / 6), latitude, longitude);
      samples.add(a);
      if (a > maxA) {
        maxA = a;
        maxI = i;
      }
      if (a < minA) {
        minA = a;
        minI = i;
      }
    }
    double refine(int i) {
      if (i <= 0 || i >= samples.length - 1) return i / 6;
      final y0 = samples[i - 1], y1 = samples[i], y2 = samples[i + 1];
      final denom = y0 - 2 * y1 + y2;
      final offset = denom == 0 ? 0.0 : 0.5 * (y0 - y2) / denom;
      return (i + offset.clamp(-1.0, 1.0)) / 6;
    }

    final transitH = refine(maxI);
    final underfootH = refine(minI);
    final transit = spot(at(transitH));
    final underfoot = spot(at(underfootH));

    SolunarWindow window(SolunarKind kind, DateTime center, Duration half) =>
        SolunarWindow(kind: kind, center: center, start: center.subtract(half), end: center.add(half));

    final majors = <SolunarWindow>[
      window(SolunarKind.major, transit, const Duration(hours: 1)),
      window(SolunarKind.major, underfoot, const Duration(hours: 1)),
    ]..sort((a, b) => a.center.compareTo(b.center));
    final riseTime = rise == null ? null : spot(at(rise));
    final setTime = set == null ? null : spot(at(set));
    final minors = <SolunarWindow>[
      if (riseTime != null) window(SolunarKind.minor, riseTime, const Duration(minutes: 30)),
      if (setTime != null) window(SolunarKind.minor, setTime, const Duration(minutes: 30)),
    ]..sort((a, b) => a.center.compareTo(b.center));

    return LunarDay(
      date: spotMidnight,
      illumination: illum,
      distanceKm: dist,
      rise: riseTime,
      set: setTime,
      transit: transit,
      underfoot: underfoot,
      majors: List.unmodifiable(majors),
      minors: List.unmodifiable(minors),
    );
  }

  /// Next UTC instant (hour precision) when the phase reaches [target]
  /// (0 = new moon, 0.5 = full moon).
  static DateTime nextPhase(DateTime fromUtc, double target) {
    var t = fromUtc.toUtc();
    var prev = illumination(t).phase;
    for (var i = 0; i < 24 * 32; i++) {
      final next = t.add(const Duration(hours: 1));
      final p = illumination(next).phase;
      final crossed = target == 0 ? (prev > 0.9 && p < 0.1) : (prev < target && p >= target);
      if (crossed) return next;
      prev = p;
      t = next;
    }
    return t;
  }
}
