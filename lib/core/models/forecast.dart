import '../utils/spot_time.dart';
import 'tide.dart';

/// One forecast hour (raw metric units, spot-local time).
class ForecastHour {
  const ForecastHour({
    required this.time,
    required this.isDay,
    this.airTemp,
    this.apparentTemp,
    this.pressure,
    this.pressureTrend3h,
    this.windSpeed,
    this.windDirection,
    this.windGusts,
    this.uvIndex,
    this.cloudCover,
    this.precipProbability,
    this.weatherCode,
    this.waveHeight,
    this.wavePeriod,
    this.waveDirection,
    this.waterTemp,
  });

  final DateTime time;
  final bool isDay;
  final double? airTemp;
  final double? apparentTemp;
  final double? pressure;
  final double? pressureTrend3h;
  final double? windSpeed;
  final double? windDirection;
  final double? windGusts;
  final double? uvIndex;
  final double? cloudCover;
  final double? precipProbability;
  final int? weatherCode;
  final double? waveHeight;
  final double? wavePeriod;
  final double? waveDirection;
  final double? waterTemp;
}

class ForecastDay {
  const ForecastDay({
    required this.date,
    required this.hours,
    this.weatherCode,
    this.tempMax,
    this.tempMin,
    this.uvMax,
    this.windMax,
    this.precipProbabilityMax,
    this.sunrise,
    this.sunset,
  });

  /// Spot-local midnight.
  final DateTime date;
  final List<ForecastHour> hours;
  final int? weatherCode;
  final double? tempMax;
  final double? tempMin;
  final double? uvMax;
  final double? windMax;
  final double? precipProbabilityMax;
  final DateTime? sunrise;
  final DateTime? sunset;

  double? get waveMax {
    final values = hours.map((h) => h.waveHeight).whereType<double>();
    return values.isEmpty ? null : values.reduce((a, b) => a > b ? a : b);
  }

  ForecastHour? hourAt(int hour) {
    for (final h in hours) {
      if (h.time.hour == hour) return h;
    }
    return null;
  }

  /// Linear interpolation of a numeric field at minute-of-day [minute].
  double? interpolate(int minute, double? Function(ForecastHour h) pick) {
    final hA = hourAt((minute ~/ 60).clamp(0, 23).toInt());
    final hB = hourAt(((minute ~/ 60) + 1).clamp(0, 23).toInt());
    final a = hA == null ? null : pick(hA);
    final b = hB == null ? null : pick(hB);
    if (a == null) return b;
    if (b == null) return a;
    final f = (minute % 60) / 60.0;
    return a + (b - a) * f;
  }
}

class Forecast15 {
  const Forecast15({
    required this.latitude,
    required this.longitude,
    required this.utcOffsetSeconds,
    required this.fetchedAt,
    required this.days,
    this.stationTides,
    this.modelTides,
  });

  final double latitude;
  final double longitude;
  final int utcOffsetSeconds;
  final DateTime fetchedAt;
  final List<ForecastDay> days;

  /// Harbour-station predictions (WorldTides / Stormglass) when an API key is set.
  final TideSeries? stationTides;

  /// Global ocean-model tide from Open-Meteo (always available offshore/coastal).
  final TideSeries? modelTides;

  DateTime get spotNow => SpotTime.now(utcOffsetSeconds);

  /// Best tide series covering the whole of [day].
  TideSeries? tidesFor(DateTime day) {
    final from = SpotTime.dayOf(day);
    final to = from.add(const Duration(days: 1));
    final station = stationTides;
    if (station != null && station.covers(from, to)) return station;
    final model = modelTides;
    if (model != null && model.isUsable && model.heightAt(from.add(const Duration(hours: 12))) != null) {
      return model;
    }
    return null;
  }
}
