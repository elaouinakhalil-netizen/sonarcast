import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/forecast.dart';
import '../models/tide.dart';
import '../utils/spot_time.dart';
import 'cached_http_client.dart';
import 'tide_service.dart';

class ForecastException implements Exception {
  const ForecastException(this.message);

  final String message;

  @override
  String toString() => 'ForecastException: $message';
}

/// 15-day hourly weather + marine outlook (Open-Meteo) plus tides.
class ForecastService {
  ForecastService({http.Client? client, TideService? tideService})
      : _client = client ?? http.Client(),
        _tides = tideService ?? TideService(client: client);

  final http.Client _client;
  final TideService _tides;
  static const _timeout = Duration(seconds: 20);

  /// [preferCache] returns the last saved forecast at once (refreshed in the
  /// background), so the screen fills before GPS and network answer.
  Future<Forecast15> fetch(double latitude, double longitude, {int days = 15, bool preferCache = false}) async {
    // ~1 km grid: weather models are coarser than that, and nearby fixes then
    // share one cached answer instead of downloading again.
    final lat = latitude.toStringAsFixed(2);
    final lon = longitude.toStringAsFixed(2);
    final headers = preferCache ? const {kPreferCacheHeader: '1'} : const <String, String>{};

    final forecastUri = Uri.https('api.open-meteo.com', '/v1/forecast', {
      'latitude': lat,
      'longitude': lon,
      'hourly': 'temperature_2m,apparent_temperature,pressure_msl,wind_speed_10m,wind_direction_10m,'
          'wind_gusts_10m,uv_index,cloud_cover,precipitation_probability,weather_code,is_day',
      'daily': 'weather_code,temperature_2m_max,temperature_2m_min,uv_index_max,wind_speed_10m_max,'
          'precipitation_probability_max,sunrise,sunset',
      'timezone': 'auto',
      'past_days': '1',
      'forecast_days': '$days',
      'wind_speed_unit': 'kmh',
    });
    final marineUri = Uri.https('marine-api.open-meteo.com', '/v1/marine', {
      'latitude': lat,
      'longitude': lon,
      'hourly': 'wave_height,wave_period,wave_direction,sea_surface_temperature,sea_level_height_msl',
      'timezone': 'auto',
      'past_days': '1',
      'forecast_days': '$days',
    });

    final forecastFuture = _getJson(forecastUri, headers);
    final marineFuture = _getJsonOrNull(marineUri, headers);
    final forecast = await forecastFuture;
    final marine = await marineFuture;

    final offset = (forecast['utc_offset_seconds'] as num?)?.toInt() ?? 0;
    final hourly = _map(forecast['hourly']);
    final daily = _map(forecast['daily']);
    if (hourly == null || daily == null) throw const ForecastException('Missing sections');

    final times = _strings(hourly['time']);
    final temp = _doubles(hourly['temperature_2m']);
    final apparent = _doubles(hourly['apparent_temperature']);
    final pressure = _doubles(hourly['pressure_msl']);
    final wind = _doubles(hourly['wind_speed_10m']);
    final windDir = _doubles(hourly['wind_direction_10m']);
    final gusts = _doubles(hourly['wind_gusts_10m']);
    final uv = _doubles(hourly['uv_index']);
    final cloud = _doubles(hourly['cloud_cover']);
    final precip = _doubles(hourly['precipitation_probability']);
    final code = _doubles(hourly['weather_code']);
    final isDay = _doubles(hourly['is_day']);

    final mHourly = _map(marine?['hourly']);
    final mTimes = mHourly == null ? const <String>[] : _strings(mHourly['time']);
    final mIndex = <String, int>{for (var i = 0; i < mTimes.length; i++) mTimes[i]: i};
    final wave = mHourly == null ? const <double?>[] : _doubles(mHourly['wave_height']);
    final wavePeriod = mHourly == null ? const <double?>[] : _doubles(mHourly['wave_period']);
    final waveDir = mHourly == null ? const <double?>[] : _doubles(mHourly['wave_direction']);
    final sst = mHourly == null ? const <double?>[] : _doubles(mHourly['sea_surface_temperature']);
    final seaLevel = mHourly == null ? const <double?>[] : _doubles(mHourly['sea_level_height_msl']);

    final hours = <ForecastHour>[];
    for (var i = 0; i < times.length; i++) {
      final mi = mIndex[times[i]];
      final p = _at(pressure, i);
      final p3 = _at(pressure, i - 3);
      hours.add(ForecastHour(
        time: SpotTime.parse(times[i]),
        isDay: (_at(isDay, i) ?? 1) >= 1,
        airTemp: _at(temp, i),
        apparentTemp: _at(apparent, i),
        pressure: p,
        pressureTrend3h: (p != null && p3 != null) ? p - p3 : null,
        windSpeed: _at(wind, i),
        windDirection: _at(windDir, i),
        windGusts: _at(gusts, i),
        uvIndex: _at(uv, i),
        cloudCover: _at(cloud, i),
        precipProbability: _at(precip, i),
        weatherCode: _at(code, i)?.round(),
        waveHeight: mi == null ? null : _at(wave, mi),
        wavePeriod: mi == null ? null : _at(wavePeriod, mi),
        waveDirection: mi == null ? null : _at(waveDir, mi),
        waterTemp: mi == null ? null : _at(sst, mi),
      ));
    }

    final today = SpotTime.dayOf(SpotTime.now(offset));
    final dDates = _strings(daily['time']);
    final dCode = _doubles(daily['weather_code']);
    final dMax = _doubles(daily['temperature_2m_max']);
    final dMin = _doubles(daily['temperature_2m_min']);
    final dUv = _doubles(daily['uv_index_max']);
    final dWind = _doubles(daily['wind_speed_10m_max']);
    final dPrecip = _doubles(daily['precipitation_probability_max']);
    final dSunrise = _strings(daily['sunrise']);
    final dSunset = _strings(daily['sunset']);

    final days15 = <ForecastDay>[];
    for (var i = 0; i < dDates.length; i++) {
      final date = SpotTime.parse(dDates[i]);
      if (date.isBefore(today)) continue;
      days15.add(ForecastDay(
        date: date,
        hours: hours.where((h) => SpotTime.sameDay(h.time, date)).toList(growable: false),
        weatherCode: _at(dCode, i)?.round(),
        tempMax: _at(dMax, i),
        tempMin: _at(dMin, i),
        uvMax: _at(dUv, i),
        windMax: _at(dWind, i),
        precipProbabilityMax: _at(dPrecip, i),
        sunrise: i < dSunrise.length ? _tryParse(dSunrise[i]) : null,
        sunset: i < dSunset.length ? _tryParse(dSunset[i]) : null,
      ));
      if (days15.length == days) break;
    }
    if (days15.isEmpty) throw const ForecastException('No forecast days');

    // Open-Meteo global tide model (sea level incl. tides, relative to MSL).
    TideSeries? model;
    final levelSamples = <TidePoint>[
      for (var i = 0; i < mTimes.length && i < seaLevel.length; i++)
        if (seaLevel[i] != null) TidePoint(SpotTime.parse(mTimes[i]), seaLevel[i]!),
    ];
    if (levelSamples.length >= 6) {
      model = TideSeries.fromSamples(samples: levelSamples, source: 'Open-Meteo', isModel: true);
    }

    // Harbour-station predictions when a provider key is configured.
    TideSeries? station;
    if (_tides.hasStationProvider && model != null) {
      station = await _tides.fetchStation(
        latitude: latitude,
        longitude: longitude,
        startUtc: SpotTime.toUtc(today, offset),
        days: 7,
        utcOffsetSeconds: offset,
      );
    }

    return Forecast15(
      latitude: latitude,
      longitude: longitude,
      utcOffsetSeconds: offset,
      fetchedAt: DateTime.now(),
      days: List.unmodifiable(days15),
      stationTides: station,
      modelTides: model,
    );
  }

  Future<Map<String, dynamic>> _getJson(Uri uri, [Map<String, String> headers = const {}]) async {
    final http.Response response;
    try {
      response = await _client.get(uri, headers: {...headers}).timeout(_timeout);
    } on TimeoutException {
      throw const ForecastException('Request timed out');
    } catch (e) {
      throw ForecastException('Network error: $e');
    }
    if (response.statusCode != 200) throw ForecastException('HTTP ${response.statusCode}');
    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    if (decoded is! Map<String, dynamic>) throw const ForecastException('Unexpected payload');
    return decoded;
  }

  Future<Map<String, dynamic>?> _getJsonOrNull(Uri uri, [Map<String, String> headers = const {}]) async {
    try {
      return await _getJson(uri, headers);
    } catch (_) {
      return null;
    }
  }

  static DateTime? _tryParse(String v) {
    try {
      return SpotTime.parse(v);
    } catch (_) {
      return null;
    }
  }

  static Map<String, dynamic>? _map(Object? v) =>
      v is Map ? v.map((key, value) => MapEntry(key.toString(), value)) : null;

  static List<String> _strings(Object? v) =>
      v is List ? v.map((e) => '$e').toList(growable: false) : const [];

  static List<double?> _doubles(Object? v) =>
      v is List ? v.map((e) => e is num ? e.toDouble() : null).toList(growable: false) : const [];

  static double? _at(List<double?> list, int i) => (i >= 0 && i < list.length) ? list[i] : null;
}
