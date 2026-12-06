import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/localization/app_localizations.dart';
import '../../../core/models/fishing_spot.dart';
import '../../../core/services/spot_conditions_service.dart';
import '../../../core/settings/settings_controller.dart';
import '../../../core/theme/sonar_palette.dart';
import '../../../core/utils/geo.dart';
import '../../../shared/widgets/glass_card.dart';
import '../../../shared/widgets/glass_sheet.dart';
import '../../forecast/forecast_controller.dart';
import '../../shell/shell_controller.dart';
import '../spot_labels.dart';
import '../../premium/entitlement_controller.dart';
import '../../premium/premium_gate.dart';
import '../spots_controller.dart';
import '../../trip/trip_planner.dart';
import 'live_panel.dart';

Future<void> showSpotDetail(BuildContext context, FishingSpot spot) {
  return showGlassSheet(context, title: spotTitle(context.l10n, spot), builder: (ctx) => _SpotDetailBody(spotId: spot.id, initial: spot));
}

class _SpotDetailBody extends StatefulWidget {
  const _SpotDetailBody({required this.spotId, required this.initial});

  final String spotId;
  final FishingSpot initial;

  @override
  State<_SpotDetailBody> createState() => _SpotDetailBodyState();
}

class _SpotDetailBodyState extends State<_SpotDetailBody> {
  late final Future<SpotSnapshot> _live = context
      .read<SpotsController>()
      .snapshot(widget.initial.latitude, widget.initial.longitude, widget.initial.waterType);

  /// Free plan: live conditions for the user's own spots and the 3 nearest.
  bool _liveAllowed(SpotsController spots, FishingSpot spot) {
    if (context.read<EntitlementController>().isPremium || spot.isMine) return true;
    if (!spots.hasPosition) return true;
    final nearest = spots.allSpots.toList()
      ..sort((a, b) => spots.distanceTo(a.latitude, a.longitude)!.compareTo(spots.distanceTo(b.latitude, b.longitude)!));
    return nearest.take(EntitlementController.freeLiveSpots).any((s) => s.id == spot.id);
  }

  /// Turn-by-turn directions in the navigation app the angler prefers.
  Future<void> _directions(FishingSpot spot, _NavApp app) async {
    final lat = spot.latitude, lon = spot.longitude;
    final uri = switch (app) {
      _NavApp.google => Uri.parse('https://www.google.com/maps/dir/?api=1&destination=$lat,$lon'),
      _NavApp.waze => Uri.parse('https://waze.com/ul?ll=$lat,$lon&navigate=yes'),
      _NavApp.apple => Uri.parse('https://maps.apple.com/?daddr=$lat,$lon&dirflg=d'),
    };
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<void> _openForecast(FishingSpot spot) async {
    final forecast = context.read<ForecastController>();
    final shell = context.read<ShellController>();
    Navigator.of(context).pop();
    shell.go(AppTab.tides);
    await forecast.loadFor(latitude: spot.latitude, longitude: spot.longitude, name: spot.name);
  }

  Future<void> _delete(FishingSpot spot) async {
    final l = context.l10n;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l.t(M.deleteSpot)),
        content: Text(l.t(M.deleteConfirm)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l.t(M.cancel))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(l.t(M.deleteSpot))),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await context.read<SpotsController>().deleteSpot(spot.id);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    final textTheme = Theme.of(context).textTheme;
    final spots = context.watch<SpotsController>();
    final units = context.watch<SettingsController>().formatter;
    final spot = spots.byId(widget.spotId) ?? widget.initial;
    final distance = spots.distanceTo(spot.latitude, spot.longitude);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (spot.region != null) Text(spot.region!, style: textTheme.bodyMedium?.copyWith(color: p.textSecondary)),
        const SizedBox(height: 4),
        Row(
          children: [
            Icon(Icons.place_rounded, size: 14, color: p.textSecondary),
            const SizedBox(width: 4),
            Expanded(child: Text(Geo.formatCoordinates(spot.latitude, spot.longitude), style: textTheme.bodySmall)),
            if (distance != null)
              Text(l.t(M.away, {'d': units.distance(distance)}), style: textTheme.labelMedium?.copyWith(color: p.accent)),
          ],
        ),
        if (!spot.isMine) ...[
          const SizedBox(height: 12),
          _SaveButton(spot: spot, saved: spots.isSaved(spot.id)),
        ],
        const SizedBox(height: 12),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            SpotBadge(
              icon: spot.waterType == WaterType.saltwater ? Icons.waves_rounded : Icons.water_drop_rounded,
              label: l.t(waterLabel(spot.waterType)),
              color: waterColor(p, spot.waterType),
            ),
            SpotBadge(icon: environmentIcon(spot.environment), label: l.t(environmentLabel(spot.environment)), color: p.textPrimary),
            SpotBadge(icon: terrainIcon(spot.terrain), label: l.t(terrainLabel(spot.terrain)), color: terrainColor(p, spot.terrain)),
            if (spot.isMine)
              SpotBadge(
                icon: spot.visibility == SpotVisibility.private ? Icons.lock_rounded : Icons.public_rounded,
                label: l.t(spot.visibility == SpotVisibility.private ? M.private : M.public),
                color: spot.visibility == SpotVisibility.private ? p.alert : p.uv,
              )
            else if (spot.origin == SpotOrigin.discovered || spot.origin == SpotOrigin.atlas)
              SpotBadge(icon: Icons.travel_explore_rounded, label: l.t(M.discovered), color: p.sonar)
            else
              SpotBadge(icon: Icons.star_rounded, label: l.t(M.featured), color: p.alert),
          ],
        ),
        const SizedBox(height: 12),
        GlassCard(
          padding: const EdgeInsets.all(12),
          glowColor: terrainColor(p, spot.terrain),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                spot.terrain == TerrainType.rocky ? Icons.warning_amber_rounded : Icons.tips_and_updates_rounded,
                color: terrainColor(p, spot.terrain),
                size: 20,
              ),
              const SizedBox(width: 10),
              Expanded(child: Text(l.t(terrainTip(spot.terrain)), style: textTheme.bodyMedium)),
            ],
          ),
        ),
        if (spot.species.isNotEmpty) ...[
          const SizedBox(height: 14),
          Text(l.t(M.species), style: textTheme.titleSmall),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final s in spot.species) SpotBadge(icon: Icons.set_meal_rounded, label: s, color: p.sonar),
            ],
          ),
        ],
        if (spot.notes != null) ...[
          const SizedBox(height: 14),
          Text(l.t(M.notes), style: textTheme.titleSmall),
          const SizedBox(height: 4),
          Text(spot.notes!, style: textTheme.bodyMedium),
        ],
        const SizedBox(height: 14),
        if (_liveAllowed(spots, spot))
          LivePanel(future: _live, waterType: spot.waterType, units: units)
        else
          PremiumGate(
            feature: l.t(P.featLive),
            minHeight: 170,
            child: LivePanel(future: _live, waterType: spot.waterType, units: units),
          ),
        if (!_liveAllowed(spots, spot))
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              l.t(P.freeLiveLimit, {'n': '${EntitlementController.freeLiveSpots}'}),
              style: textTheme.bodySmall?.copyWith(fontSize: 11),
            ),
          ),
        const SizedBox(height: 16),
        Text(l.t(M.directions), style: textTheme.titleSmall),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: () => _directions(spot, _NavApp.google),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                  backgroundColor: const Color(0xFF1A73E8),
                  foregroundColor: Colors.white,
                ),
                icon: const Icon(Icons.map_rounded),
                label: const Text('Google Maps'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton.icon(
                onPressed: () => _directions(spot, _NavApp.waze),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                  backgroundColor: const Color(0xFF33CCFF),
                  foregroundColor: Colors.black,
                ),
                icon: const Icon(Icons.navigation_rounded),
                label: const Text('Waze'),
              ),
            ),
          ],
        ),
        if (!kIsWeb && Platform.isIOS)
          TextButton.icon(
            onPressed: () => _directions(spot, _NavApp.apple),
            icon: const Icon(Icons.navigation_outlined),
            label: const Text('Apple Maps'),
          ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () => _openForecast(spot),
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          icon: const Icon(Icons.waves_rounded),
          label: Text(l.t(M.openForecast)),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () {
            Navigator.of(context).pop();
            showTripPlanner(context, spot: spot);
          },
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          icon: const Icon(Icons.sailing_rounded),
          label: Text(l.t(P.startTrip)),
        ),
        if (spot.isMine) ...[
          const SizedBox(height: 14),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: spot.visibility == SpotVisibility.public,
            onChanged: (pub) => spots.updateSpot(
              spot.copyWith(visibility: pub ? SpotVisibility.public : SpotVisibility.private),
            ),
            title: Text(l.t(M.public)),
            subtitle: Text(
              l.t(spot.visibility == SpotVisibility.public ? M.publicBody : M.privateBody),
              style: textTheme.bodySmall,
            ),
          ),
          TextButton.icon(
            onPressed: () => _delete(spot),
            style: TextButton.styleFrom(foregroundColor: p.danger),
            icon: const Icon(Icons.delete_outline_rounded),
            label: Text(l.t(M.deleteSpot)),
          ),
        ],
      ],
    );
  }
}

enum _NavApp { google, waze, apple }

/// One tap to keep a spot in "My spots" (works for featured, atlas and discovered spots).
class _SaveButton extends StatelessWidget {
  const _SaveButton({required this.spot, required this.saved});

  final FishingSpot spot;
  final bool saved;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    return SizedBox(
      width: double.infinity,
      child: FilledButton.icon(
        onPressed: () async {
          HapticFeedback.lightImpact();
          final now = await context.read<SpotsController>().toggleSaved(spot);
          if (!context.mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(l.t(now ? P.savedToMine : P.removedFromMine)),
            behavior: SnackBarBehavior.floating,
          ));
        },
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(48),
          backgroundColor: saved ? p.alert : p.accent,
          foregroundColor: Colors.black,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        ),
        icon: Icon(saved ? Icons.bookmark_rounded : Icons.bookmark_add_rounded),
        label: Text(l.t(saved ? P.savedSpot : P.saveSpot), style: const TextStyle(fontWeight: FontWeight.w800)),
      ),
    );
  }
}
