import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/atlas_morocco.dart';
import '../models/fishing_spot.dart';

/// World spot atlas.
///
/// Spots come from the Supabase table `atlas_spots`, filled from OpenStreetMap
/// by `tools/atlas/build_atlas.py` (see .github/workflows/atlas.yml). The app
/// loads them per 1° map tile as the user pans, and keeps what it loaded.
/// Without Supabase (or offline) it falls back to the bundled Morocco atlas.
class AtlasService {
  AtlasService({SupabaseClient? client}) : _client = client;

  final SupabaseClient? _client;

  static const _tileDeg = 1.0;
  static const _rowsPerTile = 400;
  static const _maxTilesPerLoad = 16;

  final Map<String, FishingSpot> _spots = {for (final s in atlasMorocco) s.id: s};
  final Set<String> _loadedTiles = {};
  final Set<String> _inFlight = {};

  bool get online => _client != null;
  Iterable<FishingSpot> get spots => _spots.values;
  int get count => _spots.length;

  /// Loads every 1° tile overlapping the box. Returns how many new spots arrived.
  Future<int> loadBox({required double south, required double west, required double north, required double east}) async {
    final client = _client;
    if (client == null) return 0;
    final tiles = <(int, int)>[];
    for (var y = (south / _tileDeg).floor(); y <= (north / _tileDeg).floor(); y++) {
      for (var x = (west / _tileDeg).floor(); x <= (east / _tileDeg).floor(); x++) {
        tiles.add((y, x));
      }
    }
    if (tiles.length > _maxTilesPerLoad) return 0; // zoomed out too far: wait for the user to zoom in
    var added = 0;
    await Future.wait([
      for (final (y, x) in tiles)
        () async {
          final key = '$y:$x';
          if (_loadedTiles.contains(key) || _inFlight.contains(key)) return;
          _inFlight.add(key);
          try {
            final rows = await client.rpc('atlas_in_box', params: {
              's': y * _tileDeg,
              'w': x * _tileDeg,
              'n': (y + 1) * _tileDeg,
              'e': (x + 1) * _tileDeg,
              'max_rows': _rowsPerTile,
            }) as List<dynamic>;
            for (final r in rows) {
              final s = fromRow(r as Map<String, dynamic>);
              if (s != null && _spots[s.id] == null) {
                _spots[s.id] = s;
                added++;
              }
            }
            _loadedTiles.add(key);
          } catch (e) {
            debugPrint('Atlas tile $key failed: $e');
          } finally {
            _inFlight.remove(key);
          }
        }(),
    ]);
    return added;
  }

  @visibleForTesting
  static FishingSpot? fromRow(Map<String, dynamic> r) {
    try {
      T byName<T extends Enum>(List<T> values, Object? name, T fallback) =>
          values.firstWhere((v) => v.name == name, orElse: () => fallback);
      return FishingSpot(
        id: r['id'] as String,
        name: (r['name'] as String?) ?? '',
        nameAr: r['name_ar'] as String?,
        region: r['region'] as String?,
        latitude: (r['lat'] as num).toDouble(),
        longitude: (r['lon'] as num).toDouble(),
        environment: byName(WaterEnvironment.values, r['env'], WaterEnvironment.sea),
        terrain: byName(TerrainType.values, r['terrain'], TerrainType.mixed),
        origin: SpotOrigin.atlas,
        species: (r['species'] as List?)?.whereType<String>().toList() ?? const [],
      );
    } catch (_) {
      return null;
    }
  }
}
