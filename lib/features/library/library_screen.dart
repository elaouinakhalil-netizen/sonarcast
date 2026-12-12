import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/localization/app_localizations.dart';
import '../../core/models/species.dart';
import '../../core/theme/sonar_palette.dart';
import '../../shared/widgets/species_photo.dart';
import '../../shared/widgets/glass_card.dart';
import '../../shared/widgets/glass_sheet.dart';
import '../../shared/widgets/section_header.dart';
import '../premium/premium_gate.dart';
import 'library_controller.dart';

Color speciesWaterColor(SonarPalette p, SpeciesWater w) => switch (w) {
      SpeciesWater.saltwater => p.accent,
      SpeciesWater.freshwater => p.sonar,
      SpeciesWater.both => p.uv,
    };

Enum speciesWaterLabel(SpeciesWater w) => switch (w) {
      SpeciesWater.saltwater => M.saltwater,
      SpeciesWater.freshwater => M.freshwater,
      SpeciesWater.both => P.bothWaters,
    };

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    final textTheme = Theme.of(context).textTheme;
    final dark = Theme.of(context).brightness == Brightness.dark;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: const [Colors.transparent, Colors.transparent],
            ),
          ),
          child: SafeArea(
            bottom: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 10),
                  child: Text(l.t(P.libTitle), style: textTheme.headlineSmall),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: SegmentedButton<int>(
                    showSelectedIcon: false,
                    segments: [
                      ButtonSegment(value: 0, icon: const Icon(Icons.set_meal_rounded), label: Text(l.t(P.fishTab))),
                      ButtonSegment(value: 1, icon: const Icon(Icons.phishing_rounded), label: Text(l.t(P.baitsTab))),
                    ],
                    selected: {_tab},
                    onSelectionChanged: (s) => setState(() => _tab = s.first),
                  ),
                ),
                const SizedBox(height: 8),
                Expanded(child: _tab == 0 ? const _SpeciesList() : const _BaitList()),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SpeciesList extends StatelessWidget {
  const _SpeciesList();

  @override
  Widget build(BuildContext context) {
    final c = context.watch<LibraryController>();
    final l = context.l10n;
    final p = context.palette;
    final textTheme = Theme.of(context).textTheme;
    final list = c.species;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
      children: [
        TextField(
          onChanged: c.setQuery,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            prefixIcon: Icon(Icons.search_rounded, color: p.accent),
            hintText: l.t(P.searchSpecies),
            filled: true,
            fillColor: p.glassFill,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: p.glassBorder)),
            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: p.glassBorder)),
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final (w, label, color) in [
              (LibraryWater.all, l.t(M.filterAll), p.textPrimary),
              (LibraryWater.saltwater, l.t(M.saltwater), p.accent),
              (LibraryWater.freshwater, l.t(M.freshwater), p.sonar),
            ])
              FilterChip(
                selected: c.water == w,
                showCheckmark: false,
                label: Text(label),
                onSelected: (_) => c.setWater(w),
                selectedColor: color.withValues(alpha: 0.22),
                side: BorderSide(color: c.water == w ? color : p.glassBorder),
              ),
            FilterChip(
              selected: c.inSeasonOnly,
              showCheckmark: false,
              avatar: Icon(Icons.event_available_rounded, size: 16, color: p.alert),
              label: Text(l.t(P.inSeasonOnly)),
              onSelected: (_) => c.toggleInSeason(),
              selectedColor: p.alert.withValues(alpha: 0.22),
              side: BorderSide(color: c.inSeasonOnly ? p.alert : p.glassBorder),
            ),
          ],
        ),
        if (c.southern)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('↻ ${l.t(P.southernNote)}', style: textTheme.bodySmall),
          ),
        if (l.locale.languageCode != 'en')
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(l.t(P.englishContentNote), style: textTheme.bodySmall?.copyWith(fontSize: 11)),
          ),
        const SizedBox(height: 10),
        if (list.isEmpty)
          Padding(
            padding: const EdgeInsets.all(32),
            child: Center(child: Text(l.t(P.noResults), style: textTheme.bodyMedium)),
          ),
        for (final s in list) _SpeciesCard(species: s, month: c.month, southern: c.southern),
      ],
    );
  }
}

class _SpeciesCard extends StatelessWidget {
  const _SpeciesCard({required this.species, required this.month, required this.southern});

  final Species species;
  final int month;
  final bool southern;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    final textTheme = Theme.of(context).textTheme;
    final waterColor = speciesWaterColor(p, species.water);
    final inSeason = species.inSeason(month, southern: southern);
    final spawning = species.spawning(month, southern: southern);

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GlassCard(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => SpeciesDetailScreen(species: species)),
        ),
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Hero(
              tag: 'fish-${species.id}',
              child: SpeciesPhotoView(species: species, width: 104, height: 70, glow: waterColor),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(species.name, style: textTheme.titleSmall),
                  Text(species.scientific, style: textTheme.bodySmall?.copyWith(fontStyle: FontStyle.italic)),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    children: [
                      _Tag(label: l.t(speciesWaterLabel(species.water)), color: waterColor),
                      if (inSeason) _Tag(label: l.t(P.inSeason), color: p.sonar, icon: Icons.local_fire_department_rounded),
                      if (spawning) _Tag(label: l.t(P.spawning), color: p.alert, icon: Icons.egg_alt_rounded),
                    ],
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: p.textSecondary),
          ],
        ),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag({required this.label, required this.color, this.icon});

  final String label;
  final Color color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        color: color.withValues(alpha: 0.13),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: 11, color: color), const SizedBox(width: 3)],
          Text(label, style: Theme.of(context).textTheme.labelSmall?.copyWith(color: color, fontSize: 10, letterSpacing: 0.2)),
        ],
      ),
    );
  }
}

class SpeciesDetailScreen extends StatelessWidget {
  const SpeciesDetailScreen({super.key, required this.species});

  final Species species;

  @override
  Widget build(BuildContext context) {
    final c = context.watch<LibraryController>();
    final l = context.l10n;
    final p = context.palette;
    final textTheme = Theme.of(context).textTheme;
    final waterColor = speciesWaterColor(p, species.water);
    final peak = species.peakFor(southern: c.southern);
    final spawn = species.spawnFor(southern: c.southern);
    final monthFmt = DateFormat.MMM(l.locale.languageCode);

    return Scaffold(
      appBar: AppBar(
        title: Text(species.name),
        backgroundColor: p.background,
        surfaceTintColor: Colors.transparent,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 40),
        children: [
          const SizedBox(height: 8),
          LayoutBuilder(
            builder: (context, constraints) => Hero(
              tag: 'fish-${species.id}',
              child: SpeciesPhotoView(
                species: species,
                width: constraints.maxWidth,
                height: constraints.maxWidth * 0.62,
                radius: 22,
                showCredit: true,
                glow: waterColor,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Center(child: Text(species.scientific, style: textTheme.bodyMedium?.copyWith(fontStyle: FontStyle.italic))),
          const SizedBox(height: 10),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 6,
            runSpacing: 6,
            children: [
              _Tag(label: l.t(speciesWaterLabel(species.water)), color: waterColor),
              _Tag(label: '${l.t(P.typicalSize)}: ${species.typicalSize}', color: p.textPrimary, icon: Icons.straighten_rounded),
            ],
          ),
          SectionHeader(title: l.t(P.peakSeason)),
          GlassCard(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                Row(
                  children: [
                    for (var m = 1; m <= 12; m++)
                      Expanded(
                        child: Column(
                          children: [
                            Container(
                              height: 26,
                              margin: const EdgeInsets.symmetric(horizontal: 1.5),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(6),
                                color: peak.contains(m)
                                    ? p.sonar.withValues(alpha: 0.75)
                                    : p.glassBorder.withValues(alpha: 0.4),
                                border: spawn.contains(m) ? Border.all(color: p.alert, width: 2) : null,
                                boxShadow: m == c.month ? [BoxShadow(color: p.accent, blurRadius: 8)] : null,
                              ),
                              child: spawn.contains(m)
                                  ? Icon(Icons.egg_alt_rounded, size: 12, color: p.alert)
                                  : null,
                            ),
                            const SizedBox(height: 4),
                            FittedBox(
                              child: Text(
                                monthFmt.format(DateTime(2026, m)).substring(0, 1).toUpperCase(),
                                style: textTheme.labelSmall?.copyWith(
                                  color: m == c.month ? p.accent : p.textSecondary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Container(width: 12, height: 12, decoration: BoxDecoration(color: p.sonar, borderRadius: BorderRadius.circular(3))),
                    const SizedBox(width: 6),
                    Text(l.t(P.peakSeason), style: textTheme.bodySmall),
                    const SizedBox(width: 16),
                    Icon(Icons.egg_alt_rounded, size: 13, color: p.alert),
                    const SizedBox(width: 4),
                    Text(l.t(P.spawningSeason), style: textTheme.bodySmall),
                  ],
                ),
                if (c.southern)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text('↻ ${l.t(P.southernNote)}', style: textTheme.bodySmall?.copyWith(fontSize: 11)),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          GlassCard(
            glowColor: p.alert,
            padding: const EdgeInsets.all(14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.shield_moon_rounded, color: p.alert),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(l.t(P.conservationAlert), style: textTheme.titleSmall?.copyWith(color: p.alert)),
                      const SizedBox(height: 4),
                      Text(species.conservation, style: textTheme.bodyMedium),
                      const SizedBox(height: 6),
                      Text(l.t(P.checkLocalRules), style: textTheme.bodySmall),
                    ],
                  ),
                ),
              ],
            ),
          ),
          SectionHeader(title: l.t(P.regions)),
          Text(species.regions, style: textTheme.bodyMedium),
          SpeciesAbout(species: species),
          SectionHeader(title: l.t(P.naturalBaits)),
          _BaitChips(ids: species.naturalBaits),
          if (species.lures.isNotEmpty) ...[
            SectionHeader(title: l.t(P.artificialLures)),
            _BaitChips(ids: species.lures),
          ],
          SectionHeader(title: l.t(P.riggingTitle), badge: PremiumBadge(label: l.t(S.premium))),
          PremiumGate(
            feature: l.t(P.featRigging),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < species.rigging.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 26,
                          height: 26,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(shape: BoxShape.circle, color: p.accent.withValues(alpha: 0.18)),
                          child: Text('${i + 1}', style: textTheme.labelMedium?.copyWith(color: p.accent, fontWeight: FontWeight.w800)),
                        ),
                        const SizedBox(width: 10),
                        Expanded(child: Text(species.rigging[i], style: textTheme.bodyMedium)),
                      ],
                    ),
                  ),
                GlassCard(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.gps_fixed_rounded, color: p.sonar, size: 20),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(l.t(P.castingTip), style: textTheme.titleSmall?.copyWith(color: p.sonar)),
                            const SizedBox(height: 4),
                            Text(species.castingTip, style: textTheme.bodyMedium),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BaitChips extends StatelessWidget {
  const _BaitChips({required this.ids});

  final List<String> ids;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final id in ids)
          if (LibraryController.baitById(id) case final bait?)
            ActionChip(
              avatar: Icon(bait.kind == BaitKind.natural ? Icons.set_meal_outlined : Icons.phishing_rounded, size: 16, color: p.accent),
              label: Text(bait.name),
              onPressed: () => showBaitSheet(context, bait),
              side: BorderSide(color: p.glassBorder),
            ),
      ],
    );
  }
}

class _BaitList extends StatelessWidget {
  const _BaitList();

  @override
  Widget build(BuildContext context) {
    final c = context.watch<LibraryController>();
    final l = context.l10n;
    final p = context.palette;
    final textTheme = Theme.of(context).textTheme;

    Widget section(String title, List<Bait> baits, IconData icon, Color color) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SectionHeader(title: title),
            for (final b in baits)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: GlassCard(
                  onTap: () => showBaitSheet(context, b),
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(shape: BoxShape.circle, color: color.withValues(alpha: 0.15)),
                        child: Icon(icon, color: color, size: 20),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(b.name, style: textTheme.titleSmall),
                            Text(b.description, style: textTheme.bodySmall, maxLines: 2, overflow: TextOverflow.ellipsis),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
      children: [
        section(l.t(P.naturalBaits), c.baits(BaitKind.natural), Icons.set_meal_outlined, p.sonar),
        section(l.t(P.artificialLures), c.baits(BaitKind.lure), Icons.phishing_rounded, p.accent),
      ],
    );
  }
}

Future<void> showBaitSheet(BuildContext context, Bait bait) {
  final l = context.l10n;
  return showGlassSheet(
    context,
    title: bait.name,
    builder: (ctx) {
      final p = ctx.palette;
      final textTheme = Theme.of(ctx).textTheme;
      final species = LibraryController.speciesForBait(bait.id);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(bait.description, style: textTheme.bodyLarge),
          const SizedBox(height: 12),
          GlassCard(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.tips_and_updates_rounded, color: p.sonar, size: 20),
                const SizedBox(width: 10),
                Expanded(child: Text(bait.tip, style: textTheme.bodyMedium)),
              ],
            ),
          ),
          if (species.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(l.t(P.speciesField), style: textTheme.titleSmall),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final s in species)
                  ActionChip(
                    label: Text(s.name),
                    onPressed: () {
                      Navigator.of(ctx).pop();
                      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => SpeciesDetailScreen(species: s)));
                    },
                  ),
              ],
            ),
          ],
        ],
      );
    },
  );
}
