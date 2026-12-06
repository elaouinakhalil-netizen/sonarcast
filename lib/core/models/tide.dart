import 'dart:math' as math;

enum TideType { high, low }

class TidePoint {
  const TidePoint(this.time, this.height);

  /// Spot-local time (see SpotTime).
  final DateTime time;

  /// Metres relative to mean sea level.
  final double height;
}

class TideExtreme {
  const TideExtreme({required this.time, required this.height, required this.type});

  final DateTime time;
  final double height;
  final TideType type;
}

/// Continuous tide curve built from samples (hourly model or 30-min station
/// predictions) with cubic Hermite interpolation, giving minute precision.
class TideSeries {
  TideSeries._(this.samples, this._x, this._m, this.source, this.isModel, List<TideExtreme>? provided) {
    if (provided != null && provided.isNotEmpty) {
      extremes = List.unmodifiable(List.of(provided)..sort((a, b) => a.time.compareTo(b.time)));
    } else {
      extremes = List.unmodifiable(_detectExtremes());
    }
  }

  factory TideSeries.fromSamples({
    required List<TidePoint> samples,
    List<TideExtreme>? extremes,
    required String source,
    required bool isModel,
  }) {
    final sorted = List.of(samples)..sort((a, b) => a.time.compareTo(b.time));
    final clean = <TidePoint>[];
    for (final p in sorted) {
      if (clean.isEmpty || p.time.isAfter(clean.last.time)) clean.add(p);
    }
    final x = [for (final p in clean) _hours(p.time)];
    final m = List<double>.filled(clean.length, 0);
    for (var i = 0; i < clean.length; i++) {
      if (clean.length < 2) break;
      if (i == 0) {
        m[i] = (clean[1].height - clean[0].height) / (x[1] - x[0]);
      } else if (i == clean.length - 1) {
        m[i] = (clean[i].height - clean[i - 1].height) / (x[i] - x[i - 1]);
      } else {
        m[i] = (clean[i + 1].height - clean[i - 1].height) / (x[i + 1] - x[i - 1]);
      }
    }
    return TideSeries._(List.unmodifiable(clean), x, m, source, isModel, extremes);
  }

  final List<TidePoint> samples;
  final List<double> _x;
  final List<double> _m;
  final String source;

  /// True for gridded ocean-model tides (not harbour station predictions).
  final bool isModel;
  late final List<TideExtreme> extremes;

  static double _hours(DateTime t) => t.millisecondsSinceEpoch / 3.6e6;

  static DateTime _fromHours(double h) =>
      DateTime.fromMillisecondsSinceEpoch((h * 3.6e6).round(), isUtc: true);

  bool get isUsable => samples.length >= 2;

  DateTime get start => samples.first.time;
  DateTime get end => samples.last.time;

  bool covers(DateTime from, DateTime to) =>
      isUsable && !from.isBefore(start) && !to.isAfter(end);

  int _segment(double x) {
    var lo = 0;
    var hi = _x.length - 2;
    while (lo < hi) {
      final mid = (lo + hi + 1) >> 1;
      if (_x[mid] <= x) {
        lo = mid;
      } else {
        hi = mid - 1;
      }
    }
    return lo;
  }

  double _hermite(int k, double x) {
    final x0 = _x[k], x1 = _x[k + 1];
    final dt = x1 - x0;
    final s = (x - x0) / dt;
    final s2 = s * s, s3 = s2 * s;
    return (2 * s3 - 3 * s2 + 1) * samples[k].height +
        (s3 - 2 * s2 + s) * dt * _m[k] +
        (-2 * s3 + 3 * s2) * samples[k + 1].height +
        (s3 - s2) * dt * _m[k + 1];
  }

  double _hermiteSlope(int k, double x) {
    final x0 = _x[k], x1 = _x[k + 1];
    final dt = x1 - x0;
    final s = (x - x0) / dt;
    final s2 = s * s;
    return ((6 * s2 - 6 * s) * samples[k].height +
            (3 * s2 - 4 * s + 1) * dt * _m[k] +
            (-6 * s2 + 6 * s) * samples[k + 1].height +
            (3 * s2 - 2 * s) * dt * _m[k + 1]) /
        dt;
  }

  /// Height in metres at [t], or null outside the covered range.
  double? heightAt(DateTime t) {
    if (!isUsable) return null;
    final x = _hours(t);
    if (x < _x.first || x > _x.last) return null;
    return _hermite(_segment(math.min(x, _x.last - 1e-9)), x);
  }

  /// Rate of change in metres per hour (positive = rising).
  double? rateAt(DateTime t) {
    if (!isUsable) return null;
    final x = _hours(t);
    if (x < _x.first || x > _x.last) return null;
    return _hermiteSlope(_segment(math.min(x, _x.last - 1e-9)), x);
  }

  List<TideExtreme> extremesBetween(DateTime from, DateTime to) =>
      extremes.where((e) => !e.time.isBefore(from) && e.time.isBefore(to)).toList(growable: false);

  /// Scans the curve minute by minute for turning points.
  List<TideExtreme> _detectExtremes() {
    if (!isUsable) return const [];
    final candidates = <TideExtreme>[];
    final startX = _x.first;
    final totalMinutes = ((_x.last - startX) * 60).floor();
    var seg = 0;
    double? prev2;
    double? prev1;
    for (var i = 0; i <= totalMinutes; i++) {
      final x = startX + i / 60.0;
      while (seg < _x.length - 2 && x >= _x[seg + 1]) {
        seg++;
      }
      final h = _hermite(seg, x);
      if (prev2 != null && prev1 != null) {
        final t = _fromHours(startX + (i - 1) / 60.0);
        if (prev1 > prev2 && prev1 >= h) {
          candidates.add(TideExtreme(time: t, height: prev1, type: TideType.high));
        } else if (prev1 < prev2 && prev1 <= h) {
          candidates.add(TideExtreme(time: t, height: prev1, type: TideType.low));
        }
      }
      prev2 = prev1;
      prev1 = h;
    }

    // Keep alternating highs/lows and drop wobbles smaller than 3 cm.
    final cleaned = <TideExtreme>[];
    for (final c in candidates) {
      if (cleaned.isEmpty) {
        cleaned.add(c);
        continue;
      }
      final last = cleaned.last;
      if (last.type == c.type) {
        final better = c.type == TideType.high ? c.height > last.height : c.height < last.height;
        if (better) cleaned[cleaned.length - 1] = c;
      } else if ((last.height - c.height).abs() < 0.03) {
        cleaned.removeLast();
      } else {
        cleaned.add(c);
      }
    }
    return cleaned;
  }
}
