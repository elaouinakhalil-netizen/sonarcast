import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/localization/app_localizations.dart';
import '../../core/services/location_service.dart';
import '../../core/settings/settings_controller.dart';
import '../../core/theme/sonar_palette.dart';
import '../../shared/widgets/glass_card.dart';
import '../../shared/widgets/section_header.dart';
import '../lunar/lunar_controller.dart';
import '../lunar/lunar_screen.dart';
import '../premium/premium_gate.dart';
import '../settings/settings_screen.dart';
import '../trip/gear_controller.dart';
import '../trip/gear_screen.dart';
import '../trip/trip_planner.dart';
import 'home_controller.dart';
import 'home_labels.dart';
import 'widgets/condition_grid.dart';
import 'widgets/detail_sheets.dart';
import 'widgets/feeding_status_bar.dart';
import 'widgets/hero_banner.dart';
import 'widgets/lure_card.dart';
import 'widgets/sonar_visualizer.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  S _greetingKey(int hour) {
    if (hour < 5) return S.greetingNight;
    if (hour < 12) return S.greetingMorning;
    if (hour < 17) return S.greetingAfternoon;
    if (hour < 21) return S.greetingEvening;
    return S.greetingNight;
  }

  void _openSettings(BuildContext context) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const SettingsScreen()));
  }

  @override
  Widget build(BuildContext context) {
    final home = context.watch<HomeController>();
    final l = context.l10n;
    final p = context.palette;
    final snapshot = home.snapshot;

    final hour = snapshot?.conditions.localNow.hour ?? DateTime.now().hour;
    final place = snapshot?.place;
    final locationText = place == null
        ? (snapshot == null ? l.t(S.locating) : l.t(S.unknownSpot))
        : [place.locality, place.countryName].whereType<String>().join(', ');

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        body: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [p.background, p.backgroundDeep],
            ),
          ),
          child: RefreshIndicator(
            color: p.accent,
            onRefresh: () => home.refresh(force: true),
            child: ListView(
              padding: EdgeInsets.zero,
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                HeroBanner(
                  greeting: l.t(_greetingKey(hour)),
                  location: locationText.isEmpty ? l.t(S.unknownSpot) : locationText,
                  onSettings: () => _openSettings(context),
                  onLocationTap: () => home.refresh(force: true),
                ),
                Padding(
                  padding: EdgeInsets.fromLTRB(16, 16, 16, 32 + MediaQuery.paddingOf(context).bottom),
                  child: _HomeBody(home: home),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _HomeBody extends StatelessWidget {
  const _HomeBody({required this.home});

  final HomeController home;

  @override
  Widget build(BuildContext context) {
    final snapshot = home.snapshot;
    if (snapshot == null) {
      if (home.status == HomeStatus.error) return _ErrorPanel(home: home);
      return const _LoadingPanel();
    }

    final l = context.l10n;
    final p = context.palette;
    final units = context.watch<SettingsController>().formatter;
    final textTheme = Theme.of(context).textTheme;
    final c = snapshot.conditions;
    final updated = DateFormat.Hm(Localizations.localeOf(context).languageCode).format(c.fetchedAt);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FeedingStatusBar(analysis: snapshot.feeding, onTap: () => showFeedingDetail(context)),
        if (home.hasNetworkError || home.locationFailure != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: _InlineWarning(home: home),
          ),
        const SizedBox(height: 12),
        const _TripRow(),
        SectionHeader(
          title: l.t(S.conditionsNow),
          trailing: home.isRefreshing
              ? SizedBox.square(dimension: 14, child: CircularProgressIndicator(strokeWidth: 2, color: p.accent))
              : Text(l.t(S.updatedAt, {'time': updated}), style: textTheme.bodySmall),
        ),
        ConditionGrid(
          snapshot: snapshot,
          units: units,
          onMetricTap: (metric) => showConditionDetail(context, metric),
          onMoonTap: () => openMoonScreen(context),
        ),
        if (!c.hasMarine)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Row(
              children: [
                Icon(Icons.landscape_rounded, size: 16, color: p.textSecondary),
                const SizedBox(width: 6),
                Expanded(child: Text(l.t(S.inlandNote), style: textTheme.bodySmall)),
              ],
            ),
          ),
        SectionHeader(title: l.t(S.sonarTitle), badge: PremiumBadge(label: l.t(S.premium))),
        PremiumGate(
          feature: l.t(S.sonarTitle),
          minHeight: 380,
          child: GlassCard(
          padding: const EdgeInsets.all(10),
          glowColor: p.accent,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 4, 6, 10),
                child: Text(l.t(S.sonarSubtitle), style: textTheme.bodySmall),
              ),
              SonarVisualizer(
                environment: snapshot.sonar,
                depthLabel: units.depth,
                onFishTap: (depth) => showSonarDetail(context, fishDepth: depth),
                onWaterTap: (depth) => showSonarDetail(context, tappedDepth: depth),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _LegendChip(
                    color: p.sonar,
                    label: '${l.t(S.activeZone)} ${units.depth(snapshot.sonar.zoneTop)}–${units.depth(snapshot.sonar.zoneBottom)}',
                    onTap: () => showSonarDetail(context),
                  ),
                  _LegendChip(
                    color: p.uv,
                    label: '${l.t(S.uvPenetration)} ${units.depth(snapshot.sonar.uvPenetrationDepth)}',
                    onTap: () => showConditionDetail(context, ConditionMetric.uv),
                  ),
                  _LegendChip(
                    color: p.accent,
                    label: '${l.t(S.clarity)}: ${l.t(clarityLabel(snapshot.clarity))}',
                    onTap: () => showSonarDetail(context),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 10, 6, 2),
                child: Row(
                  children: [
                    Icon(Icons.touch_app_rounded, size: 14, color: p.textSecondary),
                    const SizedBox(width: 6),
                    Expanded(child: Text(l.t(S.tapSonarHint), style: textTheme.bodySmall?.copyWith(fontSize: 11))),
                  ],
                ),
              ),
            ],
          ),
        ),
        ),
        SectionHeader(title: l.t(S.lureTitle)),
        LureCard(advice: snapshot.lure, onTap: () => showLureDetail(context)),
      ],
    );
  }
}

class _LegendChip extends StatelessWidget {
  const _LegendChip({required this.color, required this.label, required this.onTap});

  final Color color;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          color: color.withValues(alpha: 0.12),
          border: Border.all(color: color.withValues(alpha: 0.5)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: color,
                boxShadow: [BoxShadow(color: color, blurRadius: 6)],
              ),
            ),
            const SizedBox(width: 6),
            Text(label, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: color, fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }
}

class _LoadingPanel extends StatefulWidget {
  const _LoadingPanel();

  @override
  State<_LoadingPanel> createState() => _LoadingPanelState();
}

class _LoadingPanelState extends State<_LoadingPanel> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..repeat(reverse: true);

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    return AnimatedBuilder(
      animation: _pulse,
      builder: (context, _) {
        final opacity = 0.35 + 0.4 * _pulse.value;
        Widget block(double height) => Opacity(
              opacity: opacity,
              child: Container(
                height: height,
                decoration: BoxDecoration(
                  color: p.glassFill,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: p.glassBorder),
                ),
              ),
            );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.radar, color: p.accent.withValues(alpha: opacity + 0.2)),
                const SizedBox(width: 8),
                Text(l.t(S.locating), style: Theme.of(context).textTheme.bodyMedium),
              ],
            ),
            const SizedBox(height: 14),
            block(64),
            const SizedBox(height: 14),
            Row(children: [Expanded(child: block(110)), const SizedBox(width: 12), Expanded(child: block(110))]),
            const SizedBox(height: 12),
            Row(children: [Expanded(child: block(110)), const SizedBox(width: 12), Expanded(child: block(110))]),
            const SizedBox(height: 14),
            block(300),
          ],
        );
      },
    );
  }
}

class _ErrorPanel extends StatelessWidget {
  const _ErrorPanel({required this.home});

  final HomeController home;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    final textTheme = Theme.of(context).textTheme;
    final failure = home.locationFailure;

    final (IconData icon, String message, String action, Future<void> Function() onAction) = switch (failure) {
      LocationFailure.serviceDisabled => (
          Icons.location_off_rounded,
          l.t(S.locationOff),
          l.t(S.openSettings),
          () async {
            await home.locationService.openLocationSettings();
          },
        ),
      LocationFailure.deniedForever => (
          Icons.lock_outline_rounded,
          l.t(S.locationDeniedForever),
          l.t(S.openSettings),
          () async {
            await home.locationService.openAppSettings();
          },
        ),
      LocationFailure.denied => (
          Icons.location_searching_rounded,
          l.t(S.locationDenied),
          l.t(S.retry),
          () => home.refresh(force: true),
        ),
      _ => (
          Icons.cloud_off_rounded,
          l.t(S.loadError),
          l.t(S.retry),
          () => home.refresh(force: true),
        ),
    };

    return GlassCard(
      glowColor: p.alert,
      padding: const EdgeInsets.all(22),
      child: Column(
        children: [
          Icon(icon, size: 44, color: p.alert),
          const SizedBox(height: 14),
          Text(message, textAlign: TextAlign.center, style: textTheme.bodyMedium),
          const SizedBox(height: 18),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            alignment: WrapAlignment.center,
            children: [
              FilledButton.icon(
                onPressed: onAction,
                icon: const Icon(Icons.arrow_forward_rounded),
                label: Text(action),
              ),
              if (failure == LocationFailure.serviceDisabled || failure == LocationFailure.deniedForever)
                OutlinedButton(
                  onPressed: () => home.refresh(force: true),
                  child: Text(l.t(S.retry)),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _InlineWarning extends StatelessWidget {
  const _InlineWarning({required this.home});

  final HomeController home;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    final message = home.locationFailure != null ? l.t(S.locationDenied) : l.t(S.loadError);
    return GlassCard(
      onTap: () => home.refresh(force: true),
      radius: 14,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      glowColor: p.alert,
      child: Row(
        children: [
          Icon(Icons.warning_amber_rounded, color: p.alert, size: 18),
          const SizedBox(width: 10),
          Expanded(child: Text(message, style: Theme.of(context).textTheme.bodySmall)),
          Icon(Icons.refresh_rounded, color: p.alert, size: 18),
        ],
      ),
    );
  }
}

void openMoonScreen(BuildContext context) {
  context.read<LunarController>().ensureLoaded();
  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const LunarScreen()));
}

class _TripRow extends StatelessWidget {
  const _TripRow();

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    final textTheme = Theme.of(context).textTheme;
    final gear = context.watch<GearController>();

    Widget tile({required IconData icon, required Color color, required String title, required String sub, required VoidCallback onTap}) =>
        Expanded(
          child: GlassCard(
            onTap: onTap,
            glowColor: color,
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, color: color),
                const SizedBox(height: 8),
                Text(title, style: textTheme.titleSmall, maxLines: 2),
                const SizedBox(height: 2),
                Text(sub, style: textTheme.bodySmall?.copyWith(fontSize: 11), maxLines: 2, overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
        );

    return Row(
      children: [
        tile(
          icon: Icons.sailing_rounded,
          color: p.accent,
          title: l.t(P.startTrip),
          sub: l.t(P.startTripShort),
          onTap: () => showTripPlanner(context),
        ),
        const SizedBox(width: 12),
        tile(
          icon: Icons.checklist_rounded,
          color: p.sonar,
          title: l.t(P.gearTitle),
          sub: l.t(P.packed, {'a': '${gear.packedCount}', 'b': '${gear.items.length}'}),
          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const GearScreen())),
        ),
      ],
    );
  }
}
