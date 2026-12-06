import 'package:flutter/material.dart';

import '../../core/localization/app_localizations.dart';
import '../../core/models/fishing_spot.dart';
import '../../core/theme/sonar_palette.dart';
import '../../core/utils/geo.dart';

M environmentLabel(WaterEnvironment e) => switch (e) {
      WaterEnvironment.ocean => M.envOcean,
      WaterEnvironment.sea => M.envSea,
      WaterEnvironment.beach => M.envBeach,
      WaterEnvironment.coastalCliffs => M.envCliffs,
      WaterEnvironment.harbor => M.envHarbor,
      WaterEnvironment.reef => M.envReef,
      WaterEnvironment.offshore => M.envOffshore,
      WaterEnvironment.river => M.envRiver,
      WaterEnvironment.stream => M.envStream,
      WaterEnvironment.lake => M.envLake,
      WaterEnvironment.reservoir => M.envReservoir,
      WaterEnvironment.dam => M.envDam,
    };

IconData environmentIcon(WaterEnvironment e) => switch (e) {
      WaterEnvironment.ocean => Icons.public_rounded,
      WaterEnvironment.sea => Icons.waves_rounded,
      WaterEnvironment.beach => Icons.beach_access_rounded,
      WaterEnvironment.coastalCliffs => Icons.terrain_rounded,
      WaterEnvironment.harbor => Icons.anchor_rounded,
      WaterEnvironment.reef => Icons.bubble_chart_rounded,
      WaterEnvironment.offshore => Icons.directions_boat_rounded,
      WaterEnvironment.river => Icons.water_rounded,
      WaterEnvironment.stream => Icons.timeline_rounded,
      WaterEnvironment.lake => Icons.water_drop_rounded,
      WaterEnvironment.reservoir => Icons.opacity_rounded,
      WaterEnvironment.dam => Icons.account_balance_rounded,
    };

M terrainLabel(TerrainType t) => switch (t) {
      TerrainType.rocky => M.terrainRocky,
      TerrainType.sandy => M.terrainSandy,
      TerrainType.mountainous => M.terrainMountain,
      TerrainType.mixed => M.terrainMixed,
    };

M terrainTip(TerrainType t) => switch (t) {
      TerrainType.rocky => M.tipRocky,
      TerrainType.sandy => M.tipSandy,
      TerrainType.mountainous => M.tipMountain,
      TerrainType.mixed => M.tipMixed,
    };

IconData terrainIcon(TerrainType t) => switch (t) {
      TerrainType.rocky => Icons.terrain_rounded,
      TerrainType.sandy => Icons.beach_access_rounded,
      TerrainType.mountainous => Icons.filter_hdr_rounded,
      TerrainType.mixed => Icons.anchor_rounded,
    };

Color terrainColor(SonarPalette p, TerrainType t) => switch (t) {
      TerrainType.rocky => p.alert,
      TerrainType.sandy => const Color(0xFFE9C46A),
      TerrainType.mountainous => p.uv,
      TerrainType.mixed => p.textSecondary,
    };

M waterLabel(WaterType w) => w == WaterType.saltwater ? M.saltwater : M.freshwater;

Color waterColor(SonarPalette p, WaterType w) => w == WaterType.saltwater ? p.accent : p.sonar;

M tierLabel(ProximityTier t) => switch (t) {
      ProximityTier.nearby => M.nearby,
      ProximityTier.regional => M.regional,
      ProximityTier.worldwide => M.worldwide,
    };

/// Small coloured badge used on cards, sheets and the pin form.
class SpotBadge extends StatelessWidget {
  const SpotBadge({super.key, required this.icon, required this.label, required this.color, this.dense = false});

  final IconData icon;
  final String label;
  final Color color;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: dense ? 7 : 9, vertical: dense ? 3 : 5),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        color: color.withValues(alpha: 0.13),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: dense ? 11 : 13, color: color),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: color,
                    letterSpacing: 0.2,
                    fontSize: dense ? 10 : 11,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Name to show for a spot: OSM name (Arabic when the UI is Arabic), or
/// "Jetty · Casablanca" style for unnamed jetties and beaches.
String spotTitle(AppLocalizations l, FishingSpot s) {
  final n = s.displayName(l.locale.languageCode);
  if (n.isNotEmpty) return n;
  final kind = l.t(environmentLabel(s.environment));
  return s.region == null ? kind : '$kind · ${s.region}';
}
