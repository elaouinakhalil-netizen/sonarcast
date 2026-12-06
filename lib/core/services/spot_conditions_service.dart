import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/fishing_spot.dart';
import '../models/marine_conditions.dart';
import '../models/tide.dart';
import '../utils/spot_time.dart';
import 'marine_weather_service.dart';

typedef _Extra = ({double? tideNow, double? tideRate, TideExtreme? nextHigh, TideExtreme? nextLow, double? discharge, double? dischargeMean});

/// Live snapshot for any coordinate: weather + marine, tides (saltwater)
/// or river discharge (freshwater, Open-Meteo GloFAS flood API).
class SpotSnapshot {
  const SpotSnapshot({
    required this.conditions,
    this.tideNow,
    this.tideRate,
    this.nextHigh,
    this.nextLow,
    this.riverDischarge,
    this.riverDischargeMean,
  });

  final MarineConditions conditions;
  final double? tideNow;
  final double? tideRate;
  final TideExtreme? nextHigh;
  final TideExtreme? nextLow;

  /// m³/s today, and the long-term mean for the same day.
  final double? riverDischarge;
  final double? riverDischargeMean;
}

class SpotConditionsService {
  SpotConditionsService({http.Client? client, MarineWeatherService? weather})
      : _client = client ?? http.Client(),
        _weather = weather ?? MarineWeatherService(client: client);

  final http.Client _client;
  final MarineWeatherService _weather;
  final Map<String, (DateTime, SpotSnapshot)> _cache = {};
  static const _ttl = Duration(minutes: 15);
  static const _timeout = Duration(seconds: 15);

  Future<SpotSnapshot> fetch(double latitude, double longitude, WaterType waterType) async {
    final key = '${latitude.toStringAsFixed(3)},${longitude.toStringAsFixed(3)},${waterType.name}';
    final cached = _cache[key];
    if (cached != null && DateTime.now().difference(cached.$1) < _ttl) return cached.$2;

    final weatherFuture = _weather.fetch(latitude, longitude);
    final extraFuture = waterType == WaterType.saltwater
        ? _tides(latitude, longitude)
        : _river(latitude, longitude);
    final conditions = await weatherFuture;
    final extra = await extraFuture;

    final snapshot = SpotSnapshot(
      conditions: conditions,
      tideNow: extra.tideNow,
      tideRate: extra.tideRate,
      nextHigh: extra.nextHigh,
      nextLow: extra.nextLow,
      riverDischarge: extra.discharge,
      riverDischargeMean: extra.dischargeMean,
    );
    _cache[key] = (DateTime.now(), snapshot);
    return snapshot;
  }

  Future<_Extra> _tides(double lat, double lon) async {
    const none = (tideNow: null, tideRate: null, nextHigh: null, nextLow: null, discharge: null, dischargeMean: null);
    try {
      final json = await _get(Uri.https('marine-api.open-meteo.com', '/v1/marine', {
        'latitude': lat.toStringAsFixed(4),
        'longitude': lon.toStringAsFixed(4),
        'hourly': 'sea_level_height_msl',
        'timezone': 'auto',
        'past_days': '1',
        'forecast_days': '3',
      }));
      final offset = (json['utc_offset_seconds'] as num?)?.toInt() ?? 0;
      final hourly = json['hourly'];
      if (hourly is! Map) return none;
      final times = (hourly['time'] as List? ?? const []).map((e) => '$e').toList();
      final levels = (hourly['sea_level_height_msl'] as List? ?? const []);
      final samples = <TidePoint>[
        for (var i = 0; i < times.length && i < levels.length; i++)
          if (levels[i] is num) TidePoint(SpotTime.parse(times[i]), (levels[i] as num).toDouble()),
      ];
      if (samples.length < 6) return none;
      final series = TideSeries.fromSamples(samples: samples, source: 'Open-Meteo', isModel: true);
      final now = SpotTime.now(offset);
      TideExtreme? next(TideType type) {
        for (final e in series.extremes) {
          if (e.type == type && e.time.isAfter(now)) return e;
        }
        return null;
      }

      return (
        tideNow: series.heightAt(now),
        tideRate: series.rateAt(now),
        nextHigh: next(TideType.high),
        nextLow: next(TideType.low),
        discharge: null,
        dischargeMean: null,
      );
    } catch (_) {
      return none;
    }
  }

  Future<_Extra> _river(double lat, double lon) async {
    const none = (tideNow: null, tideRate: null, nextHigh: null, nextLow: null, discharge: null, dischargeMean: null);
    try {
      final json = await _get(Uri.https('flood-api.open-meteo.com', '/v1/flood', {
        'latitude': lat.toStringAsFixed(4),
        'longitude': lon.toStringAsFixed(4),
        'daily': 'river_discharge,river_discharge_mean',
        'forecast_days': '1',
      }));
      final daily = json['daily'];
      if (daily is! Map) return none;
      double? first(Object? list) {
        if (list is List && list.isNotEmpty && list.first is num) return (list.first as num).toDouble();
        return null;
      }

      return (
        tideNow: null,
        tideRate: null,
        nextHigh: null,
        nextLow: null,
        discharge: first(daily['river_discharge']),
        dischargeMean: first(daily['river_discharge_mean']),
      );
    } catch (_) {
      return none;
    }
  }

  Future<Map<String, dynamic>> _get(Uri uri) async {
    final response = await _client.get(uri).timeout(_timeout);
    if (response.statusCode != 200) throw StateError('HTTP ${response.statusCode}');
    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    if (decoded is! Map<String, dynamic>) throw StateError('Unexpected payload');
    return decoded;
  }
}
