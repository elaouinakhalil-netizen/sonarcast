import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/engine/lunar_engine.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/theme/sonar_palette.dart';
import '../../core/utils/spot_time.dart';
import '../../shared/widgets/glass_card.dart';
import '../../shared/widgets/glass_sheet.dart';
import '../../shared/widgets/moon_glyph.dart';
import '../../shared/widgets/section_header.dart';
import '../forecast/forecast_labels.dart';
import '../home/home_labels.dart';
import '../premium/entitlement_controller.dart';
import 'lunar_controller.dart';

F _tipFor(MoonIllumination m) => m.isStrong ? F.tipStrong : (m.isQuarter ? F.tipQuarter : F.tipBetween);

/// 1–3 rating from the moon alone (strong phase, quarter, in-between).
int _moonStars(MoonIllumination m) => m.isStrong ? 3 : (m.isQuarter ? 1 : 2);

class LunarScreen extends StatelessWidget {
  const LunarScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.watch<LunarController>();
    final l = context.l10n;
    final p = context.palette;
    final textTheme = Theme.of(context).textTheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final now = c.now;
    final today = c.today;
    final nowSpot = SpotTime.now(c.utcOffsetSeconds);

    int daysUntil(DateTime? t) => t == null ? 0 : (t.difference(nowSpot).inHours / 24).ceil();

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Scaffold(
        body: DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: const Alignment(0, -0.75),
              radius: 1.1,
              colors: [p.uv.withValues(alpha: 0.18), p.background, p.backgroundDeep],
              stops: const [0, 0.45, 1],
            ),
          ),
          child: SafeArea(
            bottom: false,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              children: [
                Row(
                  children: [
                    if (Navigator.of(context).canPop()) const BackButton(),
                    Expanded(child: Text(l.t(F.lunarTitle), style: textTheme.headlineSmall)),
                  ],
                ),
                const SizedBox(height: 18),
                // Hero moon
                Center(child: _PulsingMoon(fraction: now.phase)),
                const SizedBox(height: 14),
                Center(child: Text(l.t(moonPhaseLabel(now.phaseName)), style: textTheme.headlineMedium)),
                Center(
                  child: Text(
                    '${l.t(S.illumination)} ${(now.fraction * 100).round()}% · ${l.t(F.lunarDay, {'n': now.ageDays.toStringAsFixed(1)})}',
                    style: textTheme.bodyMedium?.copyWith(color: p.accent),
                  ),
                ),
                if (today != null)
                  Center(
                    child: Text(
                      '${l.t(F.distance)} ${NumberFormat.decimalPattern(langCode(context)).format(today.distanceKm.round())} km',
                      style: textTheme.bodySmall,
                    ),
                  ),
                const SizedBox(height: 18),
                if (today != null && c.hasPosition)
                  Row(
                    children: [
                      Expanded(child: _EventTile(icon: Icons.north_east_rounded, label: l.t(F.moonrise), value: hmOrDash(context, today.rise))),
                      const SizedBox(width: 8),
                      Expanded(child: _EventTile(icon: Icons.vertical_align_top_rounded, label: l.t(F.transit), value: hmOrDash(context, today.transit))),
                      const SizedBox(width: 8),
                      Expanded(child: _EventTile(icon: Icons.south_east_rounded, label: l.t(F.moonset), value: hmOrDash(context, today.set))),
                    ],
                  )
                else if (!c.isBusy)
                  GlassCard(
                    onTap: c.ensureLoaded,
                    child: Row(
                      children: [
                        Icon(Icons.my_location_rounded, color: p.accent),
                        const SizedBox(width: 10),
                        Expanded(child: Text(l.t(F.noPositionMoon), style: textTheme.bodySmall)),
                      ],
                    ),
                  ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _PhaseCountdown(
                        fraction: 0.5,
                        title: l.t(F.nextFull),
                        date: c.nextFull,
                        days: daysUntil(c.nextFull),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _PhaseCountdown(
                        fraction: 0.0,
                        title: l.t(F.nextNew),
                        date: c.nextNew,
                        days: daysUntil(c.nextNew),
                      ),
                    ),
                  ],
                ),
                SectionHeader(title: l.t(F.moonFeedingTitle)),
                GlassCard(
                  glowColor: p.uv,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.tips_and_updates_rounded, color: p.sonar, size: 20),
                          const SizedBox(width: 8),
                          Expanded(child: Text(l.t(_tipFor(now)), style: textTheme.titleSmall?.copyWith(color: p.sonar))),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(l.t(F.moonFeedingBody), style: textTheme.bodyMedium?.copyWith(color: p.textSecondary)),
                    ],
                  ),
                ),
                SectionHeader(title: l.t(F.moonCalendar)),
                _MoonCalendar(days: c.days),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PulsingMoon extends StatefulWidget {
  const _PulsingMoon({required this.fraction});

  final double fraction;

  @override
  State<_PulsingMoon> createState() => _PulsingMoonState();
}

class _PulsingMoonState extends State<_PulsingMoon> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 4))
    ..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return AnimatedBuilder(
      animation: _c,
      builder: (context, child) => Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: p.accent.withValues(alpha: 0.12 + 0.12 * _c.value),
              blurRadius: 50 + 30 * _c.value,
              spreadRadius: 6,
            ),
          ],
        ),
        child: child,
      ),
      child: MoonGlyph(fraction: widget.fraction, size: 170),
    );
  }
}

class _EventTile extends StatelessWidget {
  const _EventTile({required this.icon, required this.label, required this.value});

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final textTheme = Theme.of(context).textTheme;
    return GlassCard(
      radius: 16,
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
      child: Column(
        children: [
          Icon(icon, size: 18, color: p.accent),
          const SizedBox(height: 4),
          Text(value, style: textTheme.titleMedium),
          Text(label, style: textTheme.bodySmall?.copyWith(fontSize: 11), maxLines: 1, overflow: TextOverflow.ellipsis),
        ],
      ),
    );
  }
}

class _PhaseCountdown extends StatelessWidget {
  const _PhaseCountdown({required this.fraction, required this.title, required this.date, required this.days});

  final double fraction;
  final String title;
  final DateTime? date;
  final int days;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final textTheme = Theme.of(context).textTheme;
    final d = date;
    return GlassCard(
      radius: 16,
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          MoonGlyph(fraction: fraction, size: 34),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: textTheme.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                Text(d == null ? '—' : dayMonth(context, d), style: textTheme.titleSmall),
                Text(l.t(F.inDays, {'n': '$days'}), style: textTheme.bodySmall?.copyWith(fontSize: 11)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MoonCalendar extends StatelessWidget {
  const _MoonCalendar({required this.days});

  final List<LunarDay> days;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final textTheme = Theme.of(context).textTheme;
    if (days.isEmpty) return const SizedBox.shrink();
    final lead = (days.first.date.weekday + 6) % 7; // Monday-first grid
    final firstMonday = days.first.date.subtract(Duration(days: lead));

    return GlassCard(
      padding: const EdgeInsets.all(10),
      child: Column(
        children: [
          Row(
            children: [
              for (var i = 0; i < 7; i++)
                Expanded(
                  child: Center(
                    child: Text(
                      weekdayShort(context, firstMonday.add(Duration(days: i))),
                      style: textTheme.labelSmall?.copyWith(color: p.textSecondary),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          GridView.count(
            crossAxisCount: 7,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 4,
            crossAxisSpacing: 4,
            childAspectRatio: 0.72,
            children: [
              for (var i = 0; i < lead; i++) const SizedBox.shrink(),
              for (var i = 0; i < days.length; i++) _CalendarCell(day: days[i], isToday: i == 0),
            ],
          ),
        ],
      ),
    );
  }
}

class _CalendarCell extends StatelessWidget {
  const _CalendarCell({required this.day, required this.isToday});

  final LunarDay day;
  final bool isToday;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final textTheme = Theme.of(context).textTheme;
    final stars = _moonStars(day.illumination);
    final starColor = stars == 3 ? p.sonar : (stars == 2 ? p.accent : p.textSecondary);
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => _showLunarDay(context, day),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          color: isToday ? p.accent.withValues(alpha: 0.14) : null,
          border: Border.all(color: isToday ? p.accent : Colors.transparent),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text('${day.date.day}', style: textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 3),
            MoonGlyph(fraction: day.illumination.phase, size: 20, glow: false),
            const SizedBox(height: 3),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < 3; i++)
                  Container(
                    width: 4,
                    height: 4,
                    margin: const EdgeInsets.symmetric(horizontal: 1),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: i < stars ? starColor : p.glassBorder,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> _showLunarDay(BuildContext context, LunarDay day) {
  final l = context.l10n;
  return showGlassSheet(
    context,
    title: DateFormat.MMMMEEEEd(langCode(context)).format(day.date),
    builder: (ctx) {
      final p = ctx.palette;
      final textTheme = Theme.of(ctx).textTheme;
      Widget row(IconData icon, String label, String value, Color color) => Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(
              children: [
                Icon(icon, size: 18, color: color),
                const SizedBox(width: 10),
                Expanded(child: Text(label)),
                Text(value, style: textTheme.titleSmall?.copyWith(color: color)),
              ],
            ),
          );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              MoonGlyph(fraction: day.illumination.phase, size: 72),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(l.t(moonPhaseLabel(day.illumination.phaseName)), style: textTheme.titleLarge),
                    Text(
                      '${l.t(S.illumination)} ${(day.illumination.fraction * 100).round()}%',
                      style: textTheme.bodyMedium?.copyWith(color: p.accent),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          row(Icons.north_east_rounded, l.t(F.moonrise), hmOrDash(ctx, day.rise), p.textPrimary),
          row(Icons.vertical_align_top_rounded, l.t(F.transit), hmOrDash(ctx, day.transit), p.textPrimary),
          row(Icons.south_east_rounded, l.t(F.moonset), hmOrDash(ctx, day.set), p.textPrimary),
          if (day.windows.isNotEmpty) const Divider(),
          if (!ctx.watch<EntitlementController>().isPremium && day.windows.isNotEmpty)
            row(Icons.lock_rounded, l.t(F.solunar), l.t(S.premium), p.alert)
          else
          for (final w in day.windows)
            row(
              w.kind == SolunarKind.major ? Icons.bolt_rounded : Icons.flash_on_outlined,
              w.kind == SolunarKind.major ? l.t(F.major) : l.t(F.minor),
              '${hm(ctx, w.start)} – ${hm(ctx, w.end)}',
              w.kind == SolunarKind.major ? p.sonar : p.accent,
            ),
          const SizedBox(height: 12),
          GlassCard(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Icon(Icons.tips_and_updates_rounded, color: p.sonar, size: 18),
                const SizedBox(width: 8),
                Expanded(child: Text(l.t(_tipFor(day.illumination)), style: textTheme.bodyMedium)),
              ],
            ),
          ),
        ],
      );
    },
  );
}
