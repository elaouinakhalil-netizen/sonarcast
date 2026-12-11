import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/localization/app_localizations.dart';
import '../../core/models/fishing_spot.dart';
import '../../core/settings/settings_controller.dart';
import '../../core/theme/sonar_palette.dart';
import '../../core/utils/geo.dart';
import '../../core/utils/units.dart';
import '../../shared/widgets/glass_card.dart';
import '../premium/entitlement_controller.dart';
import '../premium/premium_gate.dart';
import 'spot_labels.dart';
import 'spots_controller.dart';
import 'widgets/drop_pin_sheet.dart';
import 'widgets/spot_detail_sheet.dart';
import 'widgets/spot_marker.dart';

/// Satellite imagery + labels (Esri World Imagery / Reference layers). For a
/// published app, create an ArcGIS Location Platform key (or use another
/// imagery provider) and pass the URLs with --dart-define:
///   --dart-define=MAP_TILES_SAT=https://.../{z}/{y}/{x}?token=KEY
const _tilesSat = String.fromEnvironment(
  'MAP_TILES_SAT',
  defaultValue: 'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}',
);
const _tilesSatRoads = String.fromEnvironment(
  'MAP_TILES_SAT_ROADS',
  defaultValue: 'https://server.arcgisonline.com/ArcGIS/rest/services/Reference/World_Transportation/MapServer/tile/{z}/{y}/{x}',
);
const _tilesSatLabels = String.fromEnvironment(
  'MAP_TILES_SAT_LABELS',
  defaultValue: 'https://server.arcgisonline.com/ArcGIS/rest/services/Reference/World_Boundaries_and_Places/MapServer/tile/{z}/{y}/{x}',
);

/// Street basemaps (CARTO over OpenStreetMap data); override with your own key, e.g.
///   --dart-define=MAP_TILES_DARK=https://api.maptiler.com/maps/streets-v2-dark/{z}/{x}/{y}.png?key=KEY
const _tilesDark = String.fromEnvironment(
  'MAP_TILES_DARK',
  defaultValue: 'https://{s}.basemaps.cartocdn.com/dark_all/{z}/{x}/{y}.png',
);
const _tilesLight = String.fromEnvironment(
  'MAP_TILES_LIGHT',
  defaultValue: 'https://{s}.basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}.png',
);

class MapScreen extends StatefulWidget {
  const MapScreen({super.key});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  final _map = MapController();
  final _sheet = DraggableScrollableController();
  LatLng? _pending;
  bool _centeredOnUser = false;
  Timer? _discoverDebounce;
  bool _satellite = true;

  /// Loads OpenStreetMap spots around a point (user position or map centre).
  void _discover(double lat, double lon) {
    final l = context.l10n;
    context.read<SpotsController>().discoverNear(
          lat,
          lon,
          language: l.locale.languageCode,
          unnamedLabel: l.t(M.unnamedSpot),
        );
  }

  void _onCameraMoved(MapCamera camera, bool hasGesture) {
    if (!hasGesture) return;
    _discoverDebounce?.cancel();
    _discoverDebounce = Timer(const Duration(milliseconds: 350), () {
      if (!mounted) return;
      setState(() {}); // re-pick the pins for the new view
      final spots = context.read<SpotsController>();
      spots.setMapCenter(camera.center.latitude, camera.center.longitude);
      if (camera.zoom >= 7) {
        final b = camera.visibleBounds;
        spots.loadAtlasBox(south: b.south, west: b.west, north: b.north, east: b.east);
      }
      if (camera.zoom >= 8.5) _discover(camera.center.latitude, camera.center.longitude);
    });
  }

  /// Markers only for what's on screen (plus a margin), so thousands of atlas
  /// spots stay smooth. Mine and featured spots are always kept.
  List<SpotEntry> _inView(List<SpotEntry> all) {
    LatLngBounds? b;
    try {
      b = _map.camera.visibleBounds;
    } catch (_) {
      return all.take(400).toList();
    }
    final dLat = (b.north - b.south) * 0.25, dLon = (b.east - b.west) * 0.25;
    final south = b.south - dLat, north = b.north + dLat, west = b.west - dLon, east = b.east + dLon;
    // When zoomed out, keep one pin per small screen cell so the map stays
    // light and smooth; zooming in reveals the rest.
    final cellLat = (north - south) / 18, cellLon = (east - west) / 12;
    final usedCells = <int>{};
    final out = <SpotEntry>[];
    for (final e in all) {
      final s = e.spot;
      final inside = s.latitude >= south && s.latitude <= north && s.longitude >= west && s.longitude <= east;
      if (s.isMine) {
        out.add(e);
        continue;
      }
      if (!inside) continue;
      final cell = ((s.latitude - south) / cellLat).floor() * 1000 + ((s.longitude - west) / cellLon).floor();
      if (all.length > 150 && !usedCells.add(cell)) continue;
      out.add(e);
      if (out.length >= 260) break;
    }
    return out;
  }

  void _centerOnUser(SpotsController spots) {
    final lat = spots.userLatitude, lon = spots.userLongitude;
    if (lat == null || lon == null) return;
    _map.move(LatLng(lat, lon), 9);
  }

  Future<void> _locate() async {
    final spots = context.read<SpotsController>();
    await spots.ensureLocated(force: true);
    if (mounted) _centerOnUser(spots);
  }

  /// One tap: GPS position → name it → saved in My spots.
  Future<void> _saveHere() async {
    final spots = context.read<SpotsController>();
    await spots.ensureLocated(force: true);
    if (!mounted) return;
    final lat = spots.userLatitude, lon = spots.userLongitude;
    if (lat == null || lon == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.t(M.locateMe)), behavior: SnackBarBehavior.floating),
      );
      return;
    }
    _map.move(LatLng(lat, lon), 15);
    await _dropPin(LatLng(lat, lon));
  }

  Future<void> _dropPin(LatLng point) async {
    final premium = context.read<EntitlementController>().isPremium;
    final mine = context.read<SpotsController>().mySpots.length;
    if (!premium && mine >= EntitlementController.freeCustomSpots) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(context.l10n.t(P.freeLimitSpots, {'n': '${EntitlementController.freeCustomSpots}'})),
          behavior: SnackBarBehavior.floating,
        ),
      );
      await showPaywall(context);
      return;
    }
    HapticFeedback.mediumImpact();
    setState(() => _pending = point);
    final saved = await showDropPinSheet(context, latitude: point.latitude, longitude: point.longitude);
    if (!mounted) return;
    setState(() => _pending = null);
    if (saved != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.t(M.spotSaved)), behavior: SnackBarBehavior.floating),
      );
    }
  }

  void _openSpot(FishingSpot spot, {bool move = true}) {
    final spots = context.read<SpotsController>();
    spots.select(spot.id);
    if (move) _map.move(LatLng(spot.latitude, spot.longitude), _map.camera.zoom < 8 ? 9 : _map.camera.zoom);
    showSpotDetail(context, spot);
  }

  @override
  void dispose() {
    _discoverDebounce?.cancel();
    _sheet.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final spots = context.watch<SpotsController>();
    final settings = context.watch<SettingsController>();
    final l = context.l10n;
    final p = context.palette;
    final dark = Theme.of(context).brightness == Brightness.dark;

    // Centre on the user once their position arrives.
    if (!_centeredOnUser && spots.hasPosition) {
      _centeredOnUser = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _centerOnUser(spots);
        _discover(spots.userLatitude!, spots.userLongitude!);
      });
    }

    final entries = _inView(spots.entries);
    final locked = spots.lockedAtlasNearby.take(150).toList();
    final markers = <Marker>[
      for (final s in locked)
        Marker(
          point: LatLng(s.latitude, s.longitude),
          width: 30,
          height: 30,
          child: GestureDetector(
            onTap: () => showPaywall(context),
            child: Tooltip(message: l.t(P.lockedSpot), child: _LockedPin(color: p.alert)),
          ),
        ),
      for (final e in entries.reversed)
        Marker(
          point: LatLng(e.spot.latitude, e.spot.longitude),
          width: SpotMarker.width,
          height: SpotMarker.height,
          alignment: Alignment.topCenter,
          child: GestureDetector(
            onTap: () => _openSpot(e.spot, move: false),
            child: SpotMarker(spot: e.spot, selected: spots.selectedId == e.spot.id),
          ),
        ),
      if (spots.hasPosition)
        Marker(
          point: LatLng(spots.userLatitude!, spots.userLongitude!),
          width: 48,
          height: 48,
          child: const UserLocationDot(),
        ),
      if (_pending != null)
        Marker(
          point: _pending!,
          width: SpotMarker.width,
          height: SpotMarker.height,
          alignment: Alignment.topCenter,
          child: const PendingPin(),
        ),
    ];

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Scaffold(
        body: Stack(
          children: [
            FlutterMap(
              mapController: _map,
              options: MapOptions(
                initialCenter: const LatLng(25, 0),
                initialZoom: 2.4,
                minZoom: 2,
                maxZoom: 18,
                backgroundColor: p.backgroundDeep,
                interactionOptions: const InteractionOptions(
                  flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                ),
                onLongPress: (_, point) => _dropPin(point),
                onPositionChanged: _onCameraMoved,
                onTap: (_, __) => spots.select(null),
              ),
              children: [
                if (_satellite) ...[
                  TileLayer(urlTemplate: _tilesSat, userAgentPackageName: 'com.sonarcast.app', maxZoom: 19),
                  if (_tilesSatRoads.isNotEmpty)
                    TileLayer(urlTemplate: _tilesSatRoads, userAgentPackageName: 'com.sonarcast.app', maxZoom: 19),
                  if (_tilesSatLabels.isNotEmpty)
                    TileLayer(urlTemplate: _tilesSatLabels, userAgentPackageName: 'com.sonarcast.app', maxZoom: 19),
                ] else
                  TileLayer(
                    urlTemplate: dark ? _tilesDark : _tilesLight,
                    subdomains: const ['a', 'b', 'c', 'd'],
                    userAgentPackageName: 'com.sonarcast.app',
                    maxZoom: 19,
                  ),
                MarkerLayer(markers: markers),
              ],
            ),
            // Top: title, filters, attribution
            SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    GlassCard(
                      strong: true,
                      radius: 18,
                      padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
                      child: Row(
                        children: [
                          Icon(Icons.travel_explore_rounded, color: p.accent),
                          const SizedBox(width: 10),
                          Expanded(child: Text(l.t(M.mapTitle), style: Theme.of(context).textTheme.titleMedium)),
                          IconButton(
                            tooltip: _satellite ? l.t(P.layerMap) : l.t(P.layerSatellite),
                            onPressed: () => setState(() => _satellite = !_satellite),
                            icon: Icon(_satellite ? Icons.map_rounded : Icons.satellite_alt_rounded, color: p.accent),
                          ),
                          if (spots.isLocating)
                            Padding(
                              padding: const EdgeInsets.all(10),
                              child: SizedBox.square(
                                dimension: 18,
                                child: CircularProgressIndicator(strokeWidth: 2, color: p.accent),
                              ),
                            )
                          else
                            IconButton(
                              tooltip: l.t(M.locateMe),
                              onPressed: _locate,
                              icon: Icon(Icons.my_location_rounded, color: p.accent),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    _FilterRow(spots: spots),
                    const SizedBox(height: 6),
                    _TerrainRow(spots: spots),
                    if (locked.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      _UnlockBanner(count: locked.length),
                    ],
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: GestureDetector(
                        onTap: () => launchUrl(
                          Uri.parse('https://www.openstreetmap.org/copyright'),
                          mode: LaunchMode.externalApplication,
                        ),
                        child: Container(
                          margin: const EdgeInsets.only(top: 6),
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: p.background.withValues(alpha: 0.7),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            _satellite ? '© Esri, Maxar · © OpenStreetMap' : '© OpenStreetMap · © CARTO',
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 10),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            // "Save where I am" – the quickest way to keep a spot.
            PositionedDirectional(
              end: 14,
              bottom: MediaQuery.sizeOf(context).height * 0.3 + 14,
              child: FloatingActionButton.extended(
                heroTag: 'saveHere',
                onPressed: _saveHere,
                backgroundColor: p.alert,
                foregroundColor: Colors.black,
                icon: const Icon(Icons.add_location_alt_rounded),
                label: Text(l.t(P.saveHere), style: const TextStyle(fontWeight: FontWeight.w800)),
              ),
            ),
            // Bottom: proximity-sorted spot list
            DraggableScrollableSheet(
              controller: _sheet,
              initialChildSize: 0.3,
              minChildSize: 0.14,
              maxChildSize: 0.86,
              snap: true,
              snapSizes: const [0.14, 0.3, 0.86],
              builder: (context, scroll) => _SpotList(
                scroll: scroll,
                spots: spots,
                settings: settings,
                onOpen: (s) => _openSpot(s),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FilterRow extends StatelessWidget {
  const _FilterRow({required this.spots});

  final SpotsController spots;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    final items = <(SpotFilter, String, IconData, Color)>[
      (SpotFilter.all, l.t(M.filterAll), Icons.layers_rounded, p.textPrimary),
      (SpotFilter.saltwater, l.t(M.saltwater), Icons.waves_rounded, p.accent),
      (SpotFilter.freshwater, l.t(M.freshwater), Icons.water_drop_rounded, p.sonar),
      (SpotFilter.mine, l.t(M.mySpots), Icons.push_pin_rounded, p.alert),
    ];
    return SizedBox(
      height: 38,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          for (final (f, label, icon, color) in items)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 6),
              child: FilterChip(
                selected: spots.filter == f,
                onSelected: (_) => spots.setFilter(f),
                showCheckmark: false,
                avatar: Icon(icon, size: 16, color: color),
                label: Text(label),
                backgroundColor: p.background.withValues(alpha: 0.85),
                selectedColor: color.withValues(alpha: 0.25),
                side: BorderSide(color: spots.filter == f ? color : p.glassBorder),
              ),
            ),
        ],
      ),
    );
  }
}

class _TerrainRow extends StatelessWidget {
  const _TerrainRow({required this.spots});

  final SpotsController spots;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    return SizedBox(
      height: 34,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          for (final t in TerrainType.values)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 6),
              child: FilterChip(
                visualDensity: VisualDensity.compact,
                selected: spots.terrainFilter == t,
                onSelected: (_) => spots.setTerrain(t),
                showCheckmark: false,
                avatar: Icon(terrainIcon(t), size: 14, color: terrainColor(p, t)),
                label: Text(l.t(terrainLabel(t)), style: const TextStyle(fontSize: 12)),
                backgroundColor: p.background.withValues(alpha: 0.85),
                selectedColor: terrainColor(p, t).withValues(alpha: 0.25),
                side: BorderSide(color: spots.terrainFilter == t ? terrainColor(p, t) : p.glassBorder),
              ),
            ),
        ],
      ),
    );
  }
}

class _SpotList extends StatelessWidget {
  const _SpotList({required this.scroll, required this.spots, required this.settings, required this.onOpen});

  final ScrollController scroll;
  final SpotsController spots;
  final SettingsController settings;
  final ValueChanged<FishingSpot> onOpen;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    final textTheme = Theme.of(context).textTheme;
    final units = settings.formatter;
    final groups = spots.grouped;
    final hasAny = groups.values.any((g) => g.isNotEmpty);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: p.background.withValues(alpha: 0.97),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        border: Border(top: BorderSide(color: p.accent.withValues(alpha: 0.45))),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.35), blurRadius: 24)],
      ),
      child: CustomScrollView(
        controller: scroll,
        slivers: [
          SliverToBoxAdapter(
            child: Column(
              children: [
                const SizedBox(height: 10),
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(color: p.textSecondary.withValues(alpha: 0.5), borderRadius: BorderRadius.circular(2)),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                  child: Row(
                    children: [
                      Icon(Icons.touch_app_rounded, size: 16, color: p.alert),
                      const SizedBox(width: 8),
                      Expanded(child: Text(l.t(M.longPressHint), style: textTheme.bodySmall)),
                    ],
                  ),
                ),
                if (spots.isDiscovering || spots.lastFoundCount > 0)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 2, 16, 4),
                    child: Row(
                      children: [
                        if (spots.isDiscovering)
                          SizedBox.square(dimension: 12, child: CircularProgressIndicator(strokeWidth: 1.6, color: p.accent))
                        else
                          Icon(Icons.travel_explore_rounded, size: 14, color: p.sonar),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            spots.isDiscovering
                                ? l.t(M.searchingNearby)
                                : l.t(M.spotsFound, {'n': '${spots.lastFoundCount}'}),
                            style: textTheme.bodySmall?.copyWith(color: spots.isDiscovering ? p.accent : p.sonar),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          if (!hasAny)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Center(child: Text(l.t(M.noSpots), style: textTheme.bodyMedium)),
              ),
            ),
          for (final tier in ProximityTier.values)
            if (groups[tier]!.isNotEmpty) ...[
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 6),
                  child: Row(
                    children: [
                      Text(
                        l.t(tierLabel(tier)),
                        style: textTheme.labelLarge?.copyWith(color: p.accent, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(width: 8),
                      Text('${groups[tier]!.length}', style: textTheme.bodySmall),
                      if (tier != ProximityTier.worldwide && spots.hasPosition) ...[
                        const Spacer(),
                        Text(
                          '≤ ${units.distance(tier == ProximityTier.nearby ? Geo.nearbyKm : Geo.regionalKm)}',
                          style: textTheme.bodySmall,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              SliverList.builder(
                itemCount: groups[tier]!.length,
                itemBuilder: (context, i) {
                  final e = groups[tier]![i];
                  return _SpotTile(entry: e, units: units, onTap: () => onOpen(e.spot));
                },
              ),
            ],
          const SliverToBoxAdapter(child: SizedBox(height: 24)),
        ],
      ),
    );
  }
}

class _SpotTile extends StatelessWidget {
  const _SpotTile({required this.entry, required this.units, required this.onTap});

  final SpotEntry entry;
  final UnitFormatter units;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    final textTheme = Theme.of(context).textTheme;
    final s = entry.spot;
    final color = waterColor(p, s.waterType);
    final km = entry.distanceKm;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: GlassCard(
        onTap: onTap,
        radius: 16,
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: color.withValues(alpha: 0.14),
                border: Border.all(
                  color: s.isMine ? (s.visibility == SpotVisibility.private ? p.alert : p.uv) : color.withValues(alpha: 0.6),
                  width: s.isMine ? 2 : 1,
                ),
              ),
              child: Icon(environmentIcon(s.environment), color: color, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(spotTitle(l, s), style: textTheme.titleSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                      ),
                      if (s.isMine) ...[
                        const SizedBox(width: 6),
                        Icon(
                          s.visibility == SpotVisibility.private ? Icons.lock_rounded : Icons.public_rounded,
                          size: 13,
                          color: s.visibility == SpotVisibility.private ? p.alert : p.uv,
                        ),
                      ],
                    ],
                  ),
                  if (s.region != null)
                    Text(s.region!, style: textTheme.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    children: [
                      SpotBadge(dense: true, icon: environmentIcon(s.environment), label: l.t(environmentLabel(s.environment)), color: color),
                      SpotBadge(dense: true, icon: terrainIcon(s.terrain), label: l.t(terrainLabel(s.terrain)), color: terrainColor(p, s.terrain)),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (km != null)
              Text(units.distance(km), style: textTheme.labelLarge?.copyWith(color: p.accent, fontWeight: FontWeight.w800)),
          ],
        ),
      ),
    );
  }
}

/// Small padlock pin for atlas spots that Premium unlocks.
class _LockedPin extends StatelessWidget {
  const _LockedPin({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.black.withValues(alpha: 0.55),
        border: Border.all(color: color, width: 1.5),
        boxShadow: [BoxShadow(color: color.withValues(alpha: 0.45), blurRadius: 10)],
      ),
      child: Center(child: Icon(Icons.lock_rounded, size: 15, color: color)),
    );
  }
}

/// "N more spots in this area with Premium" call to action above the map.
class _UnlockBanner extends StatelessWidget {
  const _UnlockBanner({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    return GlassCard(
      strong: true,
      radius: 16,
      glowColor: p.alert,
      padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
      child: Row(
        children: [
          Icon(Icons.lock_rounded, color: p.alert, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(l.t(P.lockedSpots, {'n': '$count'}), style: Theme.of(context).textTheme.bodySmall, maxLines: 2),
          ),
          TextButton(
            onPressed: () => showPaywall(context),
            style: TextButton.styleFrom(foregroundColor: p.alert),
            child: Text(l.t(P.unlockSpots), style: const TextStyle(fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
  }
}
