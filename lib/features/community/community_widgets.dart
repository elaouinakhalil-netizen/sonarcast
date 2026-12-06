import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/engine/lunar_engine.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/models/community.dart';
import '../../core/theme/sonar_palette.dart';
import '../../core/utils/units.dart';
import '../../shared/widgets/moon_glyph.dart';
import '../../shared/widgets/species_photo.dart';
import '../library/library_controller.dart';
import '../home/home_labels.dart';

String timeAgo(BuildContext context, DateTime t) {
  final l = context.l10n;
  final d = DateTime.now().difference(t);
  if (d.inMinutes < 1) return l.t(P.justNow);
  if (d.inMinutes < 60) return l.t(P.minutesAgo, {'n': '${d.inMinutes}'});
  if (d.inHours < 24) return l.t(P.hoursAgo, {'n': '${d.inHours}'});
  return DateFormat.MMMd(l.locale.languageCode).format(t);
}

class AuthorAvatar extends StatelessWidget {
  const AuthorAvatar({super.key, required this.name, this.size = 36});

  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final initial = name.trim().isEmpty ? '?' : name.trim().characters.first.toUpperCase();
    final hue = (name.hashCode % 360).abs().toDouble();
    final color = HSLColor.fromAHSL(1, hue, 0.6, 0.45).toColor();
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(colors: [color, p.accent.withValues(alpha: 0.8)]),
      ),
      child: Text(initial, style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: size * 0.42)),
    );
  }
}

/// Compact chips for the conditions logged at catch time.
class ConditionsStrip extends StatelessWidget {
  const ConditionsStrip({super.key, required this.conditions, required this.units});

  final CatchConditions conditions;
  final UnitFormatter units;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    final c = conditions;
    final chips = <Widget>[
      if (c.airTemp != null) _chip(context, Icons.thermostat_rounded, units.temp(c.airTemp!), p.alert),
      if (c.waterTemp != null) _chip(context, Icons.water_rounded, units.temp(c.waterTemp!), p.accent),
      if (c.windSpeed != null)
        _chip(
          context,
          Icons.air_rounded,
          units.speed(c.windSpeed!),
          p.accent,
          trailing: c.windDirection == null
              ? null
              : Transform.rotate(
                  angle: (c.windDirection! + 180) * math.pi / 180,
                  child: Icon(Icons.navigation_rounded, size: 11, color: p.accent),
                ),
        ),
      if (c.pressure != null)
        _chip(
          context,
          (c.pressureTrend ?? 0) <= -0.8
              ? Icons.south_east_rounded
              : (c.pressureTrend ?? 0) >= 0.8
                  ? Icons.north_east_rounded
                  : Icons.speed_rounded,
          units.pressure(c.pressure!),
          p.sonar,
        ),
      if (c.waveHeight != null) _chip(context, Icons.waves_rounded, units.height(c.waveHeight!), p.accent),
      if (c.tideHeight != null)
        _chip(
          context,
          c.tideRising == true ? Icons.north_rounded : Icons.south_rounded,
          '${l.t(F.tides)} ${c.tideRising == true ? l.t(F.rising) : l.t(F.falling)}',
          p.uv,
        ),
      if (c.moonPhase != null)
        _chip(
          context,
          null,
          l.t(moonPhaseLabel(MoonIllumination(fraction: c.moonIllumination ?? 0, phase: c.moonPhase!).phaseName)),
          p.textPrimary,
          leading: MoonGlyph(fraction: c.moonPhase!, size: 13, glow: false),
        ),
    ];
    return Wrap(spacing: 6, runSpacing: 6, children: chips);
  }

  Widget _chip(BuildContext context, IconData? icon, String text, Color color, {Widget? leading, Widget? trailing}) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        color: p.glassFillStrong,
        border: Border.all(color: p.glassBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (leading != null) leading else if (icon != null) Icon(icon, size: 12, color: color),
          const SizedBox(width: 4),
          Text(text, style: Theme.of(context).textTheme.labelSmall?.copyWith(fontSize: 10.5, letterSpacing: 0.1)),
          if (trailing != null) ...[const SizedBox(width: 3), trailing],
        ],
      ),
    );
  }
}

class CatchPhoto extends StatelessWidget {
  const CatchPhoto({super.key, required this.post});

  final CatchPost post;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final url = post.photoUrl;
    final path = post.photoPath;
    Widget placeholder() => Container(
          color: p.backgroundDeep,
          alignment: Alignment.center,
          child: Icon(Icons.set_meal_rounded, size: 48, color: p.accent.withValues(alpha: 0.5)),
        );
    if (url != null) {
      return Image.network(url, fit: BoxFit.cover, errorBuilder: (_, __, ___) => placeholder());
    }
    if (path != null) {
      return Image.file(File(path), fit: BoxFit.cover, errorBuilder: (_, __, ___) => placeholder());
    }
    final species = post.speciesId == null ? null : LibraryController.speciesById(post.speciesId!);
    if (species != null) {
      return LayoutBuilder(
        builder: (context, c) => SpeciesPhotoView(species: species, width: c.maxWidth, height: c.maxHeight, radius: 0, showCredit: true),
      );
    }
    return placeholder();
  }
}
