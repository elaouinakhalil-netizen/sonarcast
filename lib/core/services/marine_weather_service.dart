import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:http/http.dart' as http;

import '../models/marine_conditions.dart';
import 'cached_http_client.dart';

class MarineWeatherException implements Exception {
  const MarineWeatherException(this.message);

  final String message;

  @override
  String toString() => 'MarineWeatherException: $message';
}

/// Live weather + marine data from Open-Meteo (free, no API key).
/// Weather: https://open-meteo.com/en/docs
/// Marine:  https://open-meteo.com/en/docs/marine-weather-api
///
/// Phase 2 adds Stormglass / WorldTides providers behind the same layer for
/// minute-precise tide extremes.
class MarineWeatherService {
  MarineWeatherService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  static const _timeout = Duration(seconds: 15);

  /// [preferCache] returns the last saved copy at once (refreshed in the
  /// background) so the app can paint before GPS and network answer.
  Future<MarineConditions> fetch(double latitude, double longitude, {bool preferCache = false}) async {
    // ~1 km grid: nearby GPS fixes share one cached answer.
    final lat = latitude.toStringAsFixed(2);
    final lon = longitude.toStringAsFixed(2);

    final forecastUri = Uri.https('api.open-meteo.com', '/v1/forecast', {
      'latitude': lat,
      'longitude': lon,
      'current': 'temperature_2m,relative_humidity_2m,apparent_temperature,is_day,'
          'cloud_cover,pressure_msl,wind_speed_10m,wind_direction_10m,wind_gusts_10m',
      'hourly': 'temperature_2m,pressure_msl,wind_speed_10m,uv_index,cloud_cover',
      'daily': 'sunrise,sunset',
      'timezone': 'auto',
      'past_days': '1',
      'forecast_days': '3',
      'wind_speed_unit': 'kmh',
    });

    final marineUri = Uri.https('marine-api.open-meteo.com', '/v1/marine', {
      'latitude': lat,
      'longitude': lon,
      'current': 'wave_height,wave_period,wave_direction,sea_surface_temperature',
      'hourly': 'wave_height,sea_surface_temperature',
      'timezone': 'auto',
      'past_days': '1',
      'forecast_days': '3',
    });

    final headers = preferCache ? const {kPreferCacheHeader: '1'} : const <String, String>{};
    final forecastFuture = _getJson(forecastUri, headers);
    final marineFuture = _getJsonOrNull(marineUri, headers);
    final forecast = await forecastFuture;
    final marine = await marineFuture;
    return _parse(latitude, longitude, forecast, marine);
  }

  Future<Map<String, dynamic>> _getJson(Uri uri, [Map<String, String> headers = const {}]) async {
    final http.Response response;
    try {
      response = await _client.get(uri, headers: {...headers}).timeout(_timeout);
    } on TimeoutException {
      throw const MarineWeatherException('Request timed out');
    } catch (e) {
      throw MarineWeatherException('Network error: $e');
    }
    if (response.statusCode != 200) {
      throw MarineWeatherException('HTTP ${response.statusCode}');
    }
    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    if (decoded is! Map<String, dynamic>) {
      throw const MarineWeatherException('Unexpected payload');
    }
    return decoded;
  }

  /// Marine data is optional: inland spots legitimately have none.
  Future<Map<String, dynamic>?> _getJsonOrNull(Uri uri, [Map<String, String> headers = const {}]) async {
    try {
      return await _getJson(uri, headers);
    } catch (_) {
      return null;
    }
  }

  MarineConditions _parse(
    double latitude,
    double longitude,
    Map<String, dynamic> forecast,
    Map<String, dynamic>? marine,
  ) {
    final current = _map(forecast['current']);
    final hourly = _map(forecast['hourly']);
    final daily = _map(forecast['daily']);
    if (current == null || hourly == null) {
      throw const MarineWeatherException('Missing forecast sections');
    }

    final nowString = current['time'] as String;
    final localNow = DateTime.parse(nowString);

    final times = _strings(hourly['time']);
    final hTemp = _doubles(hourly['temperature_2m']);
    final hPressure = _doubles(hourly['pressure_msl']);
    final hWind = _doubles(hourly['wind_speed_10m']);
    final hUv = _doubles(hourly['uv_index']);
    final hCloud = _doubles(hourly['cloud_cover']);

    final mCurrent = _map(marine?['current']);
    final mHourly = _map(marine?['hourly']);
    final mTimes = mHourly == null ? const <String>[] : _strings(mHourly['time']);
    final mWave = mHourly == null ? const <double?>[] : _doubles(mHourly['wave_height']);
    final mSst = mHourly == null ? const <double?>[] : _doubles(mHourly['sea_surface_temperature']);
    final marineIndex = <String, int>{for (var i = 0; i < mTimes.length; i++) mTimes[i]: i};

    // Index of the hourly slot containing "now".
    var idx = 0;
    for (var i = 0; i < times.length; i++) {
      if (!DateTime.parse(times[i]).isAfter(localNow)) idx = i;
    }

    final pressureNow = _num(current['pressure_msl']) ?? _at(hPressure, idx) ?? 1013.0;
    final pressure3hAgo = _at(hPressure, idx - 3);
    final trend = pressure3hAgo == null ? 0.0 : pressureNow - pressure3hAgo;

    // Interpolate UV between the two surrounding hours for a smooth reading.
    final uvA = _at(hUv, idx) ?? 0.0;
    final uvB = _at(hUv, idx + 1) ?? uvA;
    final slotStart = idx < times.length ? DateTime.parse(times[idx]) : localNow;
    final frac = (localNow.difference(slotStart).inMinutes / 60.0).clamp(0.0, 1.0);
    final uv = math.max(0.0, uvA + (uvB - uvA) * frac);

    DateTime? sunrise;
    DateTime? sunset;
    if (daily != null) {
      final dates = _strings(daily['time']);
      final di = dates.indexOf(nowString.substring(0, 10));
      if (di >= 0) {
        final sr = _strings(daily['sunrise']);
        final ss = _strings(daily['sunset']);
        if (di < sr.length) sunrise = DateTime.tryParse(sr[di]);
        if (di < ss.length) sunset = DateTime.tryParse(ss[di]);
      }
    }

    final next = <HourlyPoint>[];
    final end = math.min(idx + 25, times.length);
    for (var i = idx; i < end; i++) {
      final mi = marineIndex[times[i]];
      next.add(HourlyPoint(
        time: DateTime.parse(times[i]),
        airTemp: _at(hTemp, i),
        pressure: _at(hPressure, i),
        windSpeed: _at(hWind, i),
        uvIndex: _at(hUv, i),
        cloudCover: _at(hCloud, i),
        waveHeight: mi == null ? null : _at(mWave, mi),
        waterTemp: mi == null ? null : _at(mSst, mi),
      ));
    }

    return MarineConditions(
      latitude: latitude,
      longitude: longitude,
      fetchedAt: DateTime.now(),
      localNow: localNow,
      airTemp: _num(current['temperature_2m']) ?? _at(hTemp, idx) ?? 0,
      apparentTemp: _num(current['apparent_temperature']) ?? _num(current['temperature_2m']) ?? 0,
      humidity: _num(current['relative_humidity_2m']) ?? 0,
      pressure: pressureNow,
      pressureTrend3h: trend,
      windSpeed: _num(current['wind_speed_10m']) ?? _at(hWind, idx) ?? 0,
      windDirection: _num(current['wind_direction_10m']) ?? 0,
      windGusts: _num(current['wind_gusts_10m']) ?? 0,
      cloudCover: _num(current['cloud_cover']) ?? _at(hCloud, idx) ?? 0,
      isDay: (_num(current['is_day']) ?? 1) >= 1,
      uvIndex: uv,
      waveHeight: _num(mCurrent?['wave_height']),
      wavePeriod: _num(mCurrent?['wave_period']),
      waveDirection: _num(mCurrent?['wave_direction']),
      waterTemp: _num(mCurrent?['sea_surface_temperature']),
      sunrise: sunrise,
      sunset: sunset,
      next24h: next,
    );
  }

  static Map<String, dynamic>? _map(Object? v) =>
      v is Map ? v.map((key, value) => MapEntry(key.toString(), value)) : null;

  static List<String> _strings(Object? v) =>
      v is List ? v.map((e) => e.toString()).toList(growable: false) : const [];

  static List<double?> _doubles(Object? v) =>
      v is List ? v.map((e) => e is num ? e.toDouble() : null).toList(growable: false) : const [];

  static double? _num(Object? v) => v is num ? v.toDouble() : null;

  static double? _at(List<double?> list, int i) => (i >= 0 && i < list.length) ? list[i] : null;
}
