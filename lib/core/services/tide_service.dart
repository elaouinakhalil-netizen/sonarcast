import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/tide.dart';
import '../utils/spot_time.dart';

/// Station-grade tide predictions. Keys are injected at build time:
///
///   flutter run --dart-define=WORLDTIDES_KEY=xxxx
///   flutter run --dart-define=STORMGLASS_KEY=xxxx
///
/// Without a key the app falls back to Open-Meteo's global tide model
/// (see ForecastService), so tides still work out of the box.
class TideService {
  TideService({http.Client? client}) : _client = client ?? http.Client();

  static const worldTidesKey = String.fromEnvironment('WORLDTIDES_KEY');
  static const stormglassKey = String.fromEnvironment('STORMGLASS_KEY');
  static const _timeout = Duration(seconds: 15);

  final http.Client _client;

  bool get hasStationProvider => worldTidesKey.isNotEmpty || stormglassKey.isNotEmpty;

  /// Returns station predictions starting at [startUtc], or null if no
  /// provider is configured or every provider failed.
  Future<TideSeries?> fetchStation({
    required double latitude,
    required double longitude,
    required DateTime startUtc,
    required int days,
    required int utcOffsetSeconds,
  }) async {
    if (worldTidesKey.isNotEmpty) {
      try {
        return await _worldTides(latitude, longitude, startUtc, days, utcOffsetSeconds);
      } catch (_) {
        // Try the next provider.
      }
    }
    if (stormglassKey.isNotEmpty) {
      try {
        return await _stormglass(latitude, longitude, startUtc, days, utcOffsetSeconds);
      } catch (_) {
        // Fall back to the model tide.
      }
    }
    return null;
  }

  Future<TideSeries> _worldTides(double lat, double lon, DateTime startUtc, int days, int offset) async {
    final uri = Uri.https('www.worldtides.info', '/api/v3', {
      'heights': '',
      'extremes': '',
      'lat': lat.toStringAsFixed(4),
      'lon': lon.toStringAsFixed(4),
      'start': (startUtc.millisecondsSinceEpoch ~/ 1000).toString(),
      'length': (days * 86400).toString(),
      'step': '1800',
      'datum': 'MSL',
      'key': worldTidesKey,
    });
    final json = await _get(uri);
    if ((json['status'] as num?)?.toInt() != 200) {
      throw StateError('WorldTides: ${json['error'] ?? 'error'}');
    }
    DateTime spot(Object? dt) => SpotTime.fromUtc(
          DateTime.fromMillisecondsSinceEpoch((dt as num).toInt() * 1000, isUtc: true),
          offset,
        );
    final heights = (json['heights'] as List? ?? const [])
        .whereType<Map>()
        .map((h) => TidePoint(spot(h['dt']), (h['height'] as num).toDouble()))
        .toList();
    final extremes = (json['extremes'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => TideExtreme(
              time: spot(e['dt']),
              height: (e['height'] as num).toDouble(),
              type: '${e['type']}'.toLowerCase().startsWith('h') ? TideType.high : TideType.low,
            ))
        .toList();
    final station = json['station'];
    return TideSeries.fromSamples(
      samples: heights,
      extremes: extremes,
      source: station is String && station.isNotEmpty ? 'WorldTides · $station' : 'WorldTides',
      isModel: false,
    );
  }

  Future<TideSeries> _stormglass(double lat, double lon, DateTime startUtc, int days, int offset) async {
    final span = days > 10 ? 10 : days;
    final params = {
      'lat': lat.toStringAsFixed(4),
      'lng': lon.toStringAsFixed(4),
      'start': startUtc.toUtc().toIso8601String(),
      'end': startUtc.toUtc().add(Duration(days: span)).toIso8601String(),
    };
    final headers = {'Authorization': stormglassKey};
    final levelJson = await _get(Uri.https('api.stormglass.io', '/v2/tide/sea-level/point', params), headers);
    final extremeJson = await _get(Uri.https('api.stormglass.io', '/v2/tide/extremes/point', params), headers);

    DateTime spot(Object? iso) => SpotTime.fromUtc(DateTime.parse('$iso'), offset);
    final heights = (levelJson['data'] as List? ?? const [])
        .whereType<Map>()
        .where((d) => d['sg'] is num)
        .map((d) => TidePoint(spot(d['time']), (d['sg'] as num).toDouble()))
        .toList();
    final extremes = (extremeJson['data'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => TideExtreme(
              time: spot(e['time']),
              height: (e['height'] as num).toDouble(),
              type: '${e['type']}'.toLowerCase().startsWith('h') ? TideType.high : TideType.low,
            ))
        .toList();
    final meta = extremeJson['meta'];
    String? stationName;
    if (meta is Map && meta['station'] is Map) {
      final name = (meta['station'] as Map)['name'];
      if (name is String && name.isNotEmpty) stationName = name;
    }
    return TideSeries.fromSamples(
      samples: heights,
      extremes: extremes,
      source: stationName == null ? 'Stormglass' : 'Stormglass · $stationName',
      isModel: false,
    );
  }

  Future<Map<String, dynamic>> _get(Uri uri, [Map<String, String>? headers]) async {
    final response = await _client.get(uri, headers: headers).timeout(_timeout);
    if (response.statusCode != 200) throw StateError('HTTP ${response.statusCode}');
    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    if (decoded is! Map<String, dynamic>) throw StateError('Unexpected payload');
    return decoded;
  }
}
