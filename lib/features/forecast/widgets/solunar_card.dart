import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../core/engine/lunar_engine.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/theme/sonar_palette.dart';
import '../../../core/utils/spot_time.dart';
import '../../../shared/widgets/glass_card.dart';
import '../../../shared/widgets/glass_sheet.dart';
import '../../../shared/widgets/moon_glyph.dart';
import '../../home/home_labels.dart';
import '../forecast_controller.dart';
import '../forecast_labels.dart';

/// 24-hour solunar timeline with major/minor windows, sun and moon events.
class SolunarCard extends StatelessWidget {
  const SolunarCard({super.key, required this.insight, required this.nowMinute});

  final DayInsight insight;
  final int? nowMinute;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    final textTheme = Theme.of(context).textTheme;
    final lunar = insight.lunar;
    final day = insight.day;

    return GlassCard(
      onTap: () => showSolunarInfo(context, insight),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              MoonGlyph(fraction: lunar.illumination.phase, size: 34),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(l.t(moonPhaseLabel(lunar.illumination.phaseName)), style: textTheme.titleSmall),
                    Text(
                      '${(lunar.illumination.fraction * 100).round()}% · ${l.t(F.moonrise)} ${hmOrDash(context, lunar.rise)} · ${l.t(F.moonset)} ${hmOrDash(context, lunar.set)}',
                      style: textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              Icon(Icons.info_outline_rounded, size: 18, color: p.textSecondary),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 54,
            width: double.infinity,
            child: CustomPaint(
              painter: _SolunarBarPainter(
                lunar: lunar,
                day: day.date,
                sunrise: day.sunrise,
                sunset: day.sunset,
                nowMinute: nowMinute,
                palette: p,
                labels: [for (var h = 0; h < 24; h += 6) hm(context, day.date.add(Duration(hours: h)))],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final w in lunar.windows)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    color: (w.kind == SolunarKind.major ? p.sonar : p.accent).withValues(alpha: 0.12),
                    border: Border.all(color: (w.kind == SolunarKind.major ? p.sonar : p.accent).withValues(alpha: 0.5)),
                  ),
                  child: Text(
                    '${w.kind == SolunarKind.major ? l.t(F.major) : l.t(F.minor)}  ${hm(context, w.start)}–${hm(context, w.end)}',
                    style: textTheme.labelMedium?.copyWith(
                      color: w.kind == SolunarKind.major ? p.sonar : p.accent,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SolunarBarPainter extends CustomPainter {
  _SolunarBarPainter({
    required this.lunar,
    required this.day,
    required this.sunrise,
    required this.sunset,
    required this.nowMinute,
    required this.palette,
    required this.labels,
  });

  final LunarDay lunar;
  final DateTime day;
  final DateTime? sunrise;
  final DateTime? sunset;
  final int? nowMinute;
  final SonarPalette palette;
  final List<String> labels;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    const barTop = 6.0;
    const barH = 22.0;
    double xOf(DateTime t) => (w * SpotTime.minuteOfDay(t, day) / 1440).clamp(0.0, w).toDouble();

    final track = RRect.fromRectAndRadius(Rect.fromLTWH(0, barTop, w, barH), const Radius.circular(11));
    canvas.drawRRect(track, Paint()..color = palette.backgroundDeep.withValues(alpha: 0.7));

    canvas.save();
    canvas.clipRRect(track);
    final sr = sunrise;
    final ss = sunset;
    if (sr != null && ss != null) {
      canvas.drawRect(
        Rect.fromLTRB(xOf(sr), barTop, xOf(ss), barTop + barH),
        Paint()..color = palette.alert.withValues(alpha: 0.12),
      );
    }
    for (final win in lunar.windows) {
      final major = win.kind == SolunarKind.major;
      final color = major ? palette.sonar : palette.accent;
      final rect = Rect.fromLTRB(xOf(win.start), barTop + (major ? 0 : 5), xOf(win.end), barTop + barH - (major ? 0 : 5));
      canvas.drawRect(
        rect,
        Paint()
          ..color = color.withValues(alpha: 0.5)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
      );
      canvas.drawRect(rect, Paint()..color = color.withValues(alpha: major ? 0.85 : 0.7));
    }
    canvas.restore();

    void marker(DateTime? t, Color color) {
      if (t == null) return;
      final x = xOf(t);
      canvas.drawCircle(Offset(x, barTop + barH + 5), 2.5, Paint()..color = color);
    }

    marker(sunrise, palette.alert);
    marker(sunset, palette.alert);
    marker(lunar.rise, palette.textPrimary);
    marker(lunar.set, palette.textPrimary);

    final now = nowMinute;
    if (now != null) {
      final x = w * now / 1440;
      canvas.drawLine(
        Offset(x, barTop - 4),
        Offset(x, barTop + barH + 4),
        Paint()
          ..color = palette.textPrimary
          ..strokeWidth = 2,
      );
    }

    for (var i = 0; i < labels.length; i++) {
      final tp = TextPainter(
        text: TextSpan(text: labels[i], style: TextStyle(color: palette.textSecondary, fontSize: 10)),
        textDirection: ui.TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(w * i * 6 / 24 + 2, size.height - tp.height));
    }
  }

  @override
  bool shouldRepaint(covariant _SolunarBarPainter old) =>
      old.lunar != lunar || old.nowMinute != nowMinute || old.palette != palette;
}

Future<void> showSolunarInfo(BuildContext context, DayInsight insight) {
  final l = context.l10n;
  return showGlassSheet(
    context,
    title: l.t(F.solunar),
    builder: (ctx) {
      final p = ctx.palette;
      final textTheme = Theme.of(ctx).textTheme;
      final lunar = insight.lunar;
      Widget row(IconData icon, String label, String value, Color color) => Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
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
          Text(l.t(F.solunarBody), style: textTheme.bodyMedium),
          const SizedBox(height: 16),
          for (final w in lunar.windows)
            row(
              w.kind == SolunarKind.major ? Icons.bolt_rounded : Icons.flash_on_outlined,
              w.kind == SolunarKind.major ? l.t(F.major) : l.t(F.minor),
              '${hm(ctx, w.start)} – ${hm(ctx, w.end)}',
              w.kind == SolunarKind.major ? p.sonar : p.accent,
            ),
          const Divider(),
          row(Icons.north_east_rounded, l.t(F.moonrise), hmOrDash(ctx, lunar.rise), p.textPrimary),
          row(Icons.vertical_align_top_rounded, l.t(F.transit), hmOrDash(ctx, lunar.transit), p.textPrimary),
          row(Icons.south_east_rounded, l.t(F.moonset), hmOrDash(ctx, lunar.set), p.textPrimary),
          row(Icons.wb_twilight_rounded, l.t(S.sunrise), hmOrDash(ctx, insight.day.sunrise), p.alert),
          row(Icons.nights_stay_outlined, l.t(S.sunset), hmOrDash(ctx, insight.day.sunset), p.alert),
        ],
      );
    },
  );
}
