import 'package:flutter/foundation.dart';

import '../../core/services/atlas_service.dart';
import '../../core/data/featured_spots.dart';
import '../../core/models/fishing_spot.dart';
import '../../core/services/location_service.dart';
import '../../core/services/osm_spot_service.dart';
import '../../core/services/spot_conditions_service.dart';
import '../../core/services/spot_store.dart';
import '../../core/utils/geo.dart';
import '../premium/entitlement_controller.dart';

enum SpotFilter { all, saltwater, freshwater, mine }

class SpotEntry {
  const SpotEntry(this.spot, this.distanceKm);

  final FishingSpot spot;

  /// Null until the user's position is known.
  final double? distanceKm;

  ProximityTier get tier => distanceKm == null ? ProximityTier.worldwide : Geo.tierFor(distanceKm!);
}

/// Featured + personal spots, filtering and proximity-first sorting.
class SpotsController extends ChangeNotifier {
  SpotsController({
    required LocationService locationService,
    required SpotStore store,
    required SpotConditionsService conditionsService,
    OsmSpotService? osmService,
    AtlasService? atlasService,
  })  : _location = locationService,
        _store = store,
        _conditions = conditionsService,
        _osm = osmService ?? OsmSpotService(),
        _atlas = atlasService ?? AtlasService() {
    _mine = store.load();
    _saved = store.loadSaved();
  }

  final LocationService _location;
  final SpotStore _store;
  final SpotConditionsService _conditions;
  final OsmSpotService _osm;
  final AtlasService _atlas;
  bool _atlasLoading = false;
  bool get isLoadingAtlas => _atlasLoading;

  /// Loads world-atlas spots for the visible map area (no-op without Supabase).
  Future<void> loadAtlasBox({required double south, required double west, required double north, required double east}) async {
    if (!_atlas.online) return;
    _atlasLoading = true;
    notifyListeners();
    try {
      final added = await _atlas.loadBox(south: south, west: west, north: north, east: east);
      if (added > 0) _atlasMemoKey = null;
    } finally {
      _atlasLoading = false;
      notifyListeners();
    }
  }

  final Map<String, FishingSpot> _discovered = {};
  bool _discovering = false;
  String? _lastDiscoveryKey;
  int _lastFoundCount = 0;

  List<FishingSpot> _mine = const [];
  List<FishingSpot> _saved = const [];
  SpotFilter _filter = SpotFilter.all;
  TerrainType? _terrain;
  double? _lat;
  double? _lon;
  bool _locating = false;
  bool _located = false;
  String? _selectedId;

  SpotFilter get filter => _filter;
  TerrainType? get terrainFilter => _terrain;
  double? get userLatitude => _lat;
  double? get userLongitude => _lon;
  bool get hasPosition => _lat != null && _lon != null;
  bool get isLocating => _locating;
  List<FishingSpot> get mySpots => List.unmodifiable(_mine);
  String? get selectedId => _selectedId;

  List<FishingSpot> get allSpots {
    final seen = <String>{};
    return [
      for (final s in [..._mine, ..._saved, ...featuredSpots, ...unlockedAtlas, ..._discovered.values])
        if (seen.add(s.id)) s,
    ];
  }

  /// Wipes the user's pins and saved spots (account & data deletion).
  Future<void> clearPersonalData() async {
    _mine = const [];
    _saved = const [];
    _selectedId = null;
    notifyListeners();
    await _store.save(const []);
    await _store.saveSaved(const []);
  }

  /// Spots the user bookmarked (one tap on "Save" in the spot sheet).
  List<FishingSpot> get savedSpots => List.unmodifiable(_saved);
  bool isSaved(String id) => _saved.any((s) => s.id == id);

  /// Saves or un-saves a spot. Returns true when it is now saved.
  Future<bool> toggleSaved(FishingSpot spot) async {
    final now = !isSaved(spot.id);
    _saved = now ? [spot, ..._saved] : _saved.where((s) => s.id != spot.id).toList();
    notifyListeners();
    await _store.saveSaved(_saved);
    return now;
  }

  // ---- Spot atlas (bundled country database) & Premium split ----
  bool _premium = false;
  double? _refLat;
  double? _refLon;

  /// Called by the app whenever the entitlement changes.
  void setPremium(bool value) {
    if (value == _premium) return;
    _premium = value;
    notifyListeners();
  }

  /// Map centre after the user pans (debounced by the map screen).
  void setMapCenter(double latitude, double longitude) {
    _refLat = latitude;
    _refLon = longitude;
    notifyListeners();
  }

  (double, double)? get _ref {
    if (_refLat != null && _refLon != null) return (_refLat!, _refLon!);
    if (_lat != null && _lon != null) return (_lat!, _lon!);
    return null;
  }

  String? _atlasMemoKey;
  List<FishingSpot> _atlasMemo = const [];

  /// Atlas spots within 300 km of the reference point, nearest first (memoised).
  List<FishingSpot> _atlasByDistance() {
    final ref = _ref;
    if (ref == null) return const [];
    final key = '${ref.$1.toStringAsFixed(3)}:${ref.$2.toStringAsFixed(3)}:${_atlas.count}';
    if (key == _atlasMemoKey) return _atlasMemo;
    final withD = [
      for (final s in _atlas.spots)
        if ((s.latitude - ref.$1).abs() < 3 && (s.longitude - ref.$2).abs() < 4)
          (s, Geo.distanceKm(ref.$1, ref.$2, s.latitude, s.longitude)),
    ]..sort((a, b) => a.$2.compareTo(b.$2));
    _atlasMemo = [for (final (s, d) in withD) if (d <= 300) s];
    _atlasMemoKey = key;
    return _atlasMemo;
  }

  /// Atlas spots shown on the map: all of them for Premium, the nearest few for free users.
  List<FishingSpot> get unlockedAtlas {
    if (_premium) return _atlasByDistance();
    return _atlasByDistance().take(EntitlementController.freeAtlasSpots).toList(growable: false);
  }

  /// Atlas spots within [lockedRadiusKm] that Premium would unlock (shown as locked pins).
  static const lockedRadiusKm = 80.0;
  List<FishingSpot> get lockedAtlasNearby {
    if (_premium) return const [];
    final ref = _ref;
    if (ref == null) return const [];
    final sorted = _atlasByDistance();
    return [
      for (final s in sorted.skip(EntitlementController.freeAtlasSpots))
        if (Geo.distanceKm(ref.$1, ref.$2, s.latitude, s.longitude) <= lockedRadiusKm) s,
    ];
  }
  bool get isDiscovering => _discovering;
  int get discoveredCount => _discovered.length;

  /// New spots added by the last discovery run (for a short notice).
  int get lastFoundCount => _lastFoundCount;

  /// Loads OpenStreetMap fishing places around a point (user or map centre).
  Future<void> discoverNear(double latitude, double longitude, {required String language, required String unnamedLabel}) async {
    final key = '${(latitude * 5).round()}:${(longitude * 5).round()}';
    if (_discovering || key == _lastDiscoveryKey) return;
    _discovering = true;
    _lastDiscoveryKey = key;
    notifyListeners();
    try {
      final found = await _osm.near(latitude, longitude, language: language, unnamedLabel: unnamedLabel);
      final known = [..._mine, ...featuredSpots, ..._atlas.spots];
      var added = 0;
      for (final s in found) {
        if (_discovered.containsKey(s.id)) continue;
        final clash = known.any((k) => Geo.distanceKm(k.latitude, k.longitude, s.latitude, s.longitude) < 0.4);
        if (clash) continue;
        _discovered[s.id] = s;
        added++;
      }
      _lastFoundCount = added;
    } catch (e) {
      debugPrint('Spot discovery failed: $e');
      _lastDiscoveryKey = null;
      _lastFoundCount = 0;
    } finally {
      _discovering = false;
      notifyListeners();
    }
  }

  Future<void> ensureLocated({bool force = false}) async {
    if ((_located && !force) || _locating) return;
    _locating = true;
    notifyListeners();
    try {
      final loc = await _location.current(forceRefresh: force);
      if (loc.ok) {
        _lat = loc.latitude;
        _lon = loc.longitude;
        _located = true;
      }
    } finally {
      _locating = false;
      notifyListeners();
    }
  }

  void setFilter(SpotFilter filter) {
    if (filter == _filter) return;
    _filter = filter;
    notifyListeners();
  }

  void setTerrain(TerrainType? terrain) {
    _terrain = terrain == _terrain ? null : terrain;
    notifyListeners();
  }

  void select(String? id) {
    _selectedId = id;
    notifyListeners();
  }

  double? distanceTo(double lat, double lon) {
    final ulat = _lat, ulon = _lon;
    return (ulat == null || ulon == null) ? null : Geo.distanceKm(ulat, ulon, lat, lon);
  }

  bool _matches(FishingSpot s) {
    final byWater = switch (_filter) {
      SpotFilter.all => true,
      SpotFilter.saltwater => s.waterType == WaterType.saltwater,
      SpotFilter.freshwater => s.waterType == WaterType.freshwater,
      SpotFilter.mine => s.isMine || isSaved(s.id),
    };
    return byWater && (_terrain == null || s.terrain == _terrain);
  }

  /// Filtered spots, closest first (alphabetical until GPS resolves).
  List<SpotEntry> get entries {
    final list = [
      for (final s in allSpots)
        if (_matches(s)) SpotEntry(s, distanceTo(s.latitude, s.longitude)),
    ];
    list.sort((a, b) {
      final da = a.distanceKm, db = b.distanceKm;
      if (da != null && db != null) return da.compareTo(db);
      return a.spot.name.compareTo(b.spot.name);
    });
    return list;
  }

  Map<ProximityTier, List<SpotEntry>> get grouped {
    final map = <ProximityTier, List<SpotEntry>>{for (final t in ProximityTier.values) t: []};
    for (final e in entries) {
      map[e.tier]!.add(e);
    }
    return map;
  }

  FishingSpot? byId(String id) {
    for (final s in allSpots) {
      if (s.id == id) return s;
    }
    return null;
  }

  Future<FishingSpot> addSpot({
    required String name,
    required double latitude,
    required double longitude,
    required WaterEnvironment environment,
    required TerrainType terrain,
    required SpotVisibility visibility,
    String? notes,
  }) async {
    final spot = FishingSpot(
      id: 'm_${DateTime.now().microsecondsSinceEpoch}',
      name: name.trim(),
      latitude: latitude,
      longitude: longitude,
      environment: environment,
      terrain: terrain,
      origin: SpotOrigin.mine,
      visibility: visibility,
      notes: (notes == null || notes.trim().isEmpty) ? null : notes.trim(),
      createdAt: DateTime.now(),
    );
    _mine = [spot, ..._mine];
    _selectedId = spot.id;
    notifyListeners();
    await _store.save(_mine);
    return spot;
  }

  Future<void> updateSpot(FishingSpot spot) async {
    _mine = [for (final s in _mine) s.id == spot.id ? spot : s];
    notifyListeners();
    await _store.save(_mine);
  }

  Future<void> deleteSpot(String id) async {
    _mine = _mine.where((s) => s.id != id).toList();
    if (_selectedId == id) _selectedId = null;
    notifyListeners();
    await _store.save(_mine);
  }

  Future<SpotSnapshot> snapshot(double latitude, double longitude, WaterType waterType) =>
      _conditions.fetch(latitude, longitude, waterType);
}
