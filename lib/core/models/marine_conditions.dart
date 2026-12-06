/// One hourly forecast sample (raw metric units: °C, hPa, km/h, m).
class HourlyPoint {
  const HourlyPoint({
    required this.time,
    this.airTemp,
    this.pressure,
    this.windSpeed,
    this.uvIndex,
    this.cloudCover,
    this.waveHeight,
    this.waterTemp,
  });

  final DateTime time;
  final double? airTemp;
  final double? pressure;
  final double? windSpeed;
  final double? uvIndex;
  final double? cloudCover;
  final double? waveHeight;
  final double? waterTemp;
}

/// Snapshot of live weather + marine conditions for one coordinate.
/// All times are local wall-clock time of the spot (Open-Meteo `timezone=auto`).
class MarineConditions {
  const MarineConditions({
    required this.latitude,
    required this.longitude,
    required this.fetchedAt,
    required this.localNow,
    required this.airTemp,
    required this.apparentTemp,
    required this.humidity,
    required this.pressure,
    required this.pressureTrend3h,
    required this.windSpeed,
    required this.windDirection,
    required this.windGusts,
    required this.cloudCover,
    required this.isDay,
    required this.uvIndex,
    required this.next24h,
    this.waveHeight,
    this.wavePeriod,
    this.waveDirection,
    this.waterTemp,
    this.sunrise,
    this.sunset,
  });

  final double latitude;
  final double longitude;
  final DateTime fetchedAt;
  final DateTime localNow;

  final double airTemp;
  final double apparentTemp;
  final double humidity;
  final double pressure;

  /// Pressure change over the last 3 hours in hPa (negative = falling).
  final double pressureTrend3h;
  final double windSpeed;
  final double windDirection;
  final double windGusts;
  final double cloudCover;
  final bool isDay;
  final double uvIndex;

  final double? waveHeight;
  final double? wavePeriod;
  final double? waveDirection;
  final double? waterTemp;

  final DateTime? sunrise;
  final DateTime? sunset;

  final List<HourlyPoint> next24h;

  /// False for inland lakes/rivers where the marine model returns no data.
  bool get hasMarine => waveHeight != null || waterTemp != null;
}
