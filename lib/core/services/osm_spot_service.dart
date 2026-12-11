import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/fishing_spot.dart';
import '../utils/geo.dart';

/// Discovers fishing places around any point on Earth from OpenStreetMap
/// (Overpass API): fishing spots, beaches, piers, breakwaters, marinas, capes,
/// rivers, lakes, lagoons, reservoirs and dams. This is what fills every
/// coastal and river city with spots, not only the curated featured list.
///
/// Data © OpenStreetMap contributors (ODbL). For production traffic, point
/// OVERPASS_URL at your own instance or a commercial Overpass provider:
///   --dart-define=OVERPASS_URL=https://your-overpass/api/interpreter
class OsmSpotService {
  OsmSpotService({http.Client? client}) : _client = client ?? http.Client();

  static const endpoint = String.fromEnvironment(
    'OVERPASS_URL',
    defaultValue: 'https://overpass-api.de/api/interpreter',
  );
  static const _ttl = Duration(hours: 12);
  static const _timeout = Duration(seconds: 60);

  final http.Client _client;
  final Map<String, (DateTime, List<FishingSpot>)> _cache = {};

  /// Spots within [radiusKm] of a point, nearest first (max [limit]).
  Future<List<FishingSpot>> near(
    double latitude,
    double longitude, {
    required String language,
    required String unnamedLabel,
    double radiusKm = 25,
    int limit = 60,
  }) async {
    final key = '${(latitude * 5).round()}:${(longitude * 5).round()}:$language';
    final cached = _cache[key];
    if (cached != null && DateTime.now().difference(cached.$1) < _ttl) return cached.$2;

    final r = (radiusKm * 1000).round();
    final at = '(around:$r,${latitude.toStringAsFixed(4)},${longitude.toStringAsFixed(4)})';
    final query = '''
[out:json][timeout:25];
(
  nwr["leisure"="fishing"]$at;
  nwr["natural"="beach"]["name"]$at;
  nwr["natural"="cape"]["name"]$at;
  nwr["man_made"~"^(pier|breakwater|groyne)\$"]["name"]$at;
  nwr["leisure"="marina"]["name"]$at;
  nwr["harbour"="yes"]["name"]$at;
  way["waterway"="river"]["name"]$at;
  nwr["waterway"="dam"]["name"]$at;
  nwr["natural"="water"]["water"~"^(lake|reservoir|lagoon|river)\$"]["name"]$at;
  nwr["landuse"="reservoir"]["name"]$at;
);
out center tags 400;
''';
    final response = await _client
        .post(
          Uri.parse(endpoint),
          headers: {
            'Content-Type': 'application/x-www-form-urlencoded',
            'User-Agent': 'SonarCast/1.0 (fishing app; Flutter)',
          },
          body: {'data': query},
        )
        .timeout(_timeout);
    if (response.statusCode != 200) throw StateError('Overpass HTTP ${response.statusCode}');
    final json = jsonDecode(utf8.decode(response.bodyBytes));
    final spots = parse(
      json is Map<String, dynamic> ? json : const {},
      language: language,
      unnamedLabel: unnamedLabel,
      latitude: latitude,
      longitude: longitude,
      limit: limit,
    );
    _cache[key] = (DateTime.now(), spots);
    return spots;
  }

  /// Pure parser (unit-tested): Overpass JSON → classified, de-duplicated spots.
  static List<FishingSpot> parse(
    Map<String, dynamic> json, {
    required String language,
    required String unnamedLabel,
    required double latitude,
    required double longitude,
    int limit = 60,
  }) {
    final elements = json['elements'];
    if (elements is! List) return const [];
    final result = <FishingSpot>[];
    final riversSeen = <String, int>{};

    for (final raw in elements) {
      if (raw is! Map) continue;
      final el = raw.map((k, v) => MapEntry('$k', v));
      final tags = (el['tags'] as Map?)?.map((k, v) => MapEntry('$k', '$v')) ?? const <String, String>{};
      final center = el['center'] as Map?;
      final lat = (el['lat'] ?? center?['lat']) as num?;
      final lon = (el['lon'] ?? center?['lon']) as num?;
      if (lat == null || lon == null) continue;
      final kind = classify(tags);
      if (kind == null) continue;
      final name = (tags['name:$language'] ?? tags['name'] ?? '').trim();

      final spot = FishingSpot(
        id: 'osm_${el['type']}_${el['id']}',
        name: name.isEmpty ? unnamedLabel : name,
        latitude: lat.toDouble(),
        longitude: lon.toDouble(),
        environment: kind.$1,
        terrain: kind.$2,
        origin: SpotOrigin.discovered,
        region: 'OpenStreetMap',
      );

      // A river is mapped as many segments: keep the one nearest to the user.
      if (kind.$1 == WaterEnvironment.river && name.isNotEmpty) {
        final existing = riversSeen[name];
        if (existing != null) {
          final old = result[existing];
          final dOld = Geo.distanceKm(latitude, longitude, old.latitude, old.longitude);
          final dNew = Geo.distanceKm(latitude, longitude, spot.latitude, spot.longitude);
          if (dNew < dOld) result[existing] = spot;
          continue;
        }
        riversSeen[name] = result.length;
      }
      result.add(spot);
    }

    // Drop near-duplicates (same place mapped as node + area).
    final unique = <FishingSpot>[];
    for (final s in result) {
      final dup = unique.any((u) =>
          Geo.distanceKm(u.latitude, u.longitude, s.latitude, s.longitude) < 0.3 &&
          (u.name == s.name || u.environment == s.environment));
      if (!dup) unique.add(s);
    }
    unique.sort((a, b) => Geo.distanceKm(latitude, longitude, a.latitude, a.longitude)
        .compareTo(Geo.distanceKm(latitude, longitude, b.latitude, b.longitude)));
    return unique.take(limit).toList(growable: false);
  }

  /// OSM tags → (environment, terrain), or null when not a fishing place.
  static (WaterEnvironment, TerrainType)? classify(Map<String, String> t) {
    const hardSurfaces = {'pebbles', 'pebblestone', 'shingle', 'gravel', 'rocks', 'rock', 'stone'};
    if (t['waterway'] == 'dam') return (WaterEnvironment.dam, TerrainType.mixed);
    if (t['natural'] == 'beach') {
      return (WaterEnvironment.beach, hardSurfaces.contains(t['surface']) ? TerrainType.rocky : TerrainType.sandy);
    }
    if (t['natural'] == 'cape') return (WaterEnvironment.coastalCliffs, TerrainType.rocky);
    final manMade = t['man_made'];
    if (manMade == 'breakwater' || manMade == 'groyne') return (WaterEnvironment.harbor, TerrainType.rocky);
    if (manMade == 'pier') return (WaterEnvironment.harbor, TerrainType.mixed);
    if (t['leisure'] == 'marina' || t['harbour'] == 'yes') return (WaterEnvironment.harbor, TerrainType.mixed);
    if (t['waterway'] == 'river') return (WaterEnvironment.river, TerrainType.mixed);
    final water = t['water'];
    if (t['natural'] == 'water') {
      switch (water) {
        case 'reservoir':
          return (WaterEnvironment.reservoir, TerrainType.mixed);
        case 'lagoon':
          return (WaterEnvironment.sea, TerrainType.sandy);
        case 'river':
          return (WaterEnvironment.river, TerrainType.mixed);
        case 'lake':
          return (WaterEnvironment.lake, TerrainType.mixed);
      }
    }
    if (t['landuse'] == 'reservoir') return (WaterEnvironment.reservoir, TerrainType.mixed);
    if (t['leisure'] == 'fishing') {
      if (water == 'river' || t['waterway'] != null) return (WaterEnvironment.river, TerrainType.mixed);
      if (water == 'reservoir') return (WaterEnvironment.reservoir, TerrainType.mixed);
      if (t['natural'] == 'coastline' || t['fishing'] == 'sea') return (WaterEnvironment.sea, TerrainType.mixed);
      return (WaterEnvironment.lake, TerrainType.mixed);
    }
    return null;
  }
}
