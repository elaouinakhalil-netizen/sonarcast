import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/localization/app_localizations.dart';
import '../../../core/models/tide.dart';
import '../../../core/settings/settings_controller.dart';
import '../../../core/theme/sonar_palette.dart';
import '../../../core/utils/spot_time.dart';
import '../../../shared/widgets/glass_card.dart';
import '../forecast_controller.dart';
import '../forecast_labels.dart';

/// Minute-by-minute interactive tide curve with a live conditions readout.
class TideChartCard extends StatefulWidget {
  const TideChartCard({
    super.key,
    required this.insight,
    required this.isToday,
    required this.nowMinute,
    required this.settings,
  });

  final DayInsight insight;
  final bool isToday;
  final int nowMinute;
  final SettingsController settings;

  @override
  State<TideChartCard> createState() => _TideChartCardState();
}

class _TideChartCardState extends State<TideChartCard> {
  static const _step = 5; // minutes between plotted samples
  late int _minute;
  late List<double?> _curve;
  late List<TideExtreme> _extremes;
  int? _lastExtremeHit;

  @override
  void initState() {
    super.initState();
    _prepare();
  }

  @override
  void didUpdateWidget(covariant TideChartCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.insight, widget.insight)) _prepare();
  }

  void _prepare() {
    final date = widget.insight.day.date;
    final tides = widget.insight.tides;
    _curve = [
      for (var m = 0; m <= 1440; m += _step) tides?.heightAt(date.add(Duration(minutes: m))),
    ];
    _extremes = tides == null ? const [] : tides.extremesBetween(date, date.add(const Duration(days: 1)));
    if (widget.isToday) {
      _minute = widget.nowMinute.clamp(0, 1439).toInt();
    } else if (_extremes.isNotEmpty) {
      _minute = SpotTime.minuteOfDay(_extremes.first.time, date);
    } else {
      _minute = 12 * 60;
    }
  }

  void _scrubTo(double dx, double width) {
    final minute = (dx / width * 1440).round().clamp(0, 1439).toInt();
    if (minute == _minute) return;
    // Haptic tick when the scrubber passes a high or low tide.
    final date = widget.insight.day.date;
    for (var i = 0; i < _extremes.length; i++) {
      final em = SpotTime.minuteOfDay(_extremes[i].time, date);
      final crossed = (em - _minute) * (em - minute) <= 0;
      if (crossed && _lastExtremeHit != i) {
        _lastExtremeHit = i;
        HapticFeedback.selectionClick();
      }
    }
    setState(() => _minute = minute);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final p = context.palette;
    final textTheme = Theme.of(context).textTheme;
    final units = widget.settings.formatter;
    final insight = widget.insight;
    final day = insight.day;
    final tides = insight.tides;

    if (tides == null) {
      return GlassCard(
        child: Row(
          children: [
            Icon(Icons.landscape_rounded, color: p.textSecondary),
            const SizedBox(width: 12),
            Expanded(child: Text(l.t(F.noTides), style: textTheme.bodyMedium)),
          ],
        ),
      );
    }

    final time = day.date.add(Duration(minutes: _minute));
    final height = tides.heightAt(time);
    final rate = tides.rateAt(time) ?? 0;
    final slack = rate.abs() < 0.05;
    final stateColor = slack ? p.alert : (rate > 0 ? p.accent : p.uv);
    final stateText = slack ? l.t(F.slack) : (rate > 0 ? l.t(F.rising) : l.t(F.falling));

    final swell = day.interpolate(_minute, (h) => h.waveHeight);
    final period = day.interpolate(_minute, (h) => h.wavePeriod);
    final water = day.interpolate(_minute, (h) => h.waterTemp);
    final pressure = day.interpolate(_minute, (h) => h.pressure);
    final wind = day.interpolate(_minute, (h) => h.windSpeed);
    final windDir = day.hourAt(_minute ~/ 60)?.windDirection;

    return GlassCard(
      glowColor: p.accent,
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Readout
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(hm(context, time), style: textTheme.headlineMedium?.copyWith(color: p.textPrimary)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      height == null ? '—' : units.height(height),
                      style: textTheme.titleLarge?.copyWith(color: p.accent),
                    ),
                    Row(
                      children: [
                        Icon(
                          slack ? Icons.pause_rounded : (rate > 0 ? Icons.north_rounded : Icons.south_rounded),
                          size: 14,
                          color: stateColor,
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            '$stateText · ${l.t(F.tideRate, {'value': units.height(rate.abs())})}',
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.bodySmall?.copyWith(color: stateColor),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              if (swell != null)
                _Pill(
                  icon: Icons.waves_rounded,
                  color: p.accent,
                  text: '${units.height(swell)}${period == null ? '' : ' · ${period.round()} s'}',
                ),
              if (water != null) _Pill(icon: Icons.water_rounded, color: p.accent, text: units.temp(water)),
              if (pressure != null) _Pill(icon: Icons.speed_rounded, color: p.sonar, text: units.pressure(pressure)),
              if (wind != null)
                _Pill(
                  icon: Icons.air_rounded,
                  color: p.textPrimary,
                  text: units.speed(wind),
                  trailing: windDir == null
                      ? null
                      : Transform.rotate(
                          angle: (windDir + 180) * math.pi / 180,
                          child: Icon(Icons.navigation_rounded, size: 12, color: p.accent),
                        ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (d) => _scrubTo(d.localPosition.dx, width),
                onHorizontalDragStart: (d) => _scrubTo(d.localPosition.dx, width),
                onHorizontalDragUpdate: (d) => _scrubTo(d.localPosition.dx, width),
                child: CustomPaint(
                  size: Size(width, 210),
                  painter: _TidePainter(
                    curve: _curve,
                    step: _step,
                    extremes: _extremes,
                    day: day.date,
                    minute: _minute,
                    nowMinute: widget.isToday ? widget.nowMinute : null,
                    sunrise: day.sunrise == null ? null : SpotTime.minuteOfDay(day.sunrise!, day.date),
                    sunset: day.sunset == null ? null : SpotTime.minuteOfDay(day.sunset!, day.date),
                    palette: p,
                    timeLabel: (t) => hm(context, t),
                    heightLabel: units.height,
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Icon(Icons.swipe_rounded, size: 14, color: p.textSecondary),
              const SizedBox(width: 6),
              Expanded(child: Text(l.t(F.scrubHint), style: textTheme.bodySmall?.copyWith(fontSize: 11))),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final e in _extremes)
                InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => setState(() => _minute = SpotTime.minuteOfDay(e.time, day.date)),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      color: (e.type == TideType.high ? p.accent : p.uv).withValues(alpha: 0.12),
                      border: Border.all(color: (e.type == TideType.high ? p.accent : p.uv).withValues(alpha: 0.5)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          e.type == TideType.high ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded,
                          size: 14,
                          color: e.type == TideType.high ? p.accent : p.uv,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '${e.type == TideType.high ? l.t(F.highTide) : l.t(F.lowTide)} ${hm(context, e.time)}',
                          style: textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(width: 6),
                        Text(units.height(e.height), style: textTheme.bodySmall),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            tides.isModel ? l.t(F.tideModelNote) : l.t(F.tideStationNote, {'source': tides.source}),
            style: textTheme.bodySmall?.copyWith(fontSize: 10.5),
          ),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.icon, required this.color, required this.text, this.trailing});

  final IconData icon;
  final Color color;
  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        color: p.glassFillStrong,
        border: Border.all(color: p.glassBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 5),
          Text(text, style: Theme.of(context).textTheme.labelMedium),
          if (trailing != null) ...[const SizedBox(width: 4), trailing!],
        ],
      ),
    );
  }
}

class _TidePainter extends CustomPainter {
  _TidePainter({
    required this.curve,
    required this.step,
    required this.extremes,
    required this.day,
    required this.minute,
    required this.nowMinute,
    required this.sunrise,
    required this.sunset,
    required this.palette,
    required this.timeLabel,
    required this.heightLabel,
  });

  final List<double?> curve;
  final int step;
  final List<TideExtreme> extremes;
  final DateTime day;
  final int minute;
  final int? nowMinute;
  final int? sunrise;
  final int? sunset;
  final SonarPalette palette;
  final String Function(DateTime) timeLabel;
  final String Function(double) heightLabel;

  static const _top = 30.0;
  static const _bottom = 40.0;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final chartH = size.height - _top - _bottom;
    final values = curve.whereType<double>().toList();
    if (values.length < 2) return;
    var minH = values.reduce(math.min);
    var maxH = values.reduce(math.max);
    final pad = math.max(0.1, (maxH - minH) * 0.15);
    minH -= pad;
    maxH += pad;

    double xOf(int m) => w * m / 1440;
    double yOf(double h) => _top + chartH * (1 - (h - minH) / (maxH - minH));

    // Night shading
    final night = Paint()..color = palette.backgroundDeep.withValues(alpha: 0.55);
    final sr = sunrise;
    final ss = sunset;
    if (sr != null && sr > 0) {
      canvas.drawRect(Rect.fromLTRB(0, _top - 10, xOf(sr), _top + chartH), night);
    }
    if (ss != null && ss < 1440) {
      canvas.drawRect(Rect.fromLTRB(xOf(ss), _top - 10, w, _top + chartH), night);
    }

    // Grid & hour labels
    final grid = Paint()
      ..color = palette.glassBorder
      ..strokeWidth = 1;
    for (var hour = 0; hour <= 24; hour += 3) {
      final x = xOf(hour * 60);
      canvas.drawLine(Offset(x, _top - 10), Offset(x, _top + chartH), grid);
      if (hour % 6 == 0 && hour < 24) {
        _text(canvas, timeLabel(day.add(Duration(hours: hour))), Offset(x + 3, size.height - 14), palette.textSecondary, 10);
      }
    }

    // Curve
    final path = Path();
    var started = false;
    Offset? first;
    Offset? last;
    for (var i = 0; i < curve.length; i++) {
      final h = curve[i];
      if (h == null) continue;
      final pt = Offset(xOf(i * step), yOf(h));
      if (!started) {
        path.moveTo(pt.dx, pt.dy);
        started = true;
        first = pt;
      } else {
        path.lineTo(pt.dx, pt.dy);
      }
      last = pt;
    }
    if (first == null || last == null) return;
    final fill = Path.from(path)
      ..lineTo(last.dx, _top + chartH)
      ..lineTo(first.dx, _top + chartH)
      ..close();
    canvas.drawPath(
      fill,
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(0, _top),
          Offset(0, _top + chartH),
          [palette.accent.withValues(alpha: 0.42), palette.uv.withValues(alpha: 0.05)],
        ),
    );
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7
        ..color = palette.accent.withValues(alpha: 0.3)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..strokeCap = StrokeCap.round
        ..color = palette.accent,
    );

    // Extremes
    for (final e in extremes) {
      final m = SpotTime.minuteOfDay(e.time, day);
      final pt = Offset(xOf(m), yOf(e.height));
      final high = e.type == TideType.high;
      final color = high ? palette.accent : palette.uv;
      canvas.drawCircle(pt, 7, Paint()..color = color.withValues(alpha: 0.25));
      canvas.drawCircle(pt, 4, Paint()..color = color);
      final label = '${timeLabel(e.time)}  ${heightLabel(e.height)}';
      final tp = _layout(label, color, 10.5, bold: true);
      final lx = (pt.dx - tp.width / 2).clamp(0.0, math.max(0.0, w - tp.width)).toDouble();
      final ly = high ? pt.dy - tp.height - 8 : pt.dy + 8;
      tp.paint(canvas, Offset(lx, ly.clamp(0.0, size.height - _bottom + 6 - tp.height).toDouble()));
    }

    // Now marker
    final now = nowMinute;
    if (now != null) {
      final x = xOf(now);
      final dash = Paint()
        ..color = palette.alert
        ..strokeWidth = 1.4;
      for (var y = _top - 10; y < _top + chartH; y += 8) {
        canvas.drawLine(Offset(x, y), Offset(x, y + 4), dash);
      }
    }

    // Scrubber
    final idx = (minute / step).floor().clamp(0, curve.length - 2).toInt();
    final a = curve[idx];
    final b = curve[idx + 1];
    if (a != null && b != null) {
      final f = (minute - idx * step) / step;
      final h = a + (b - a) * f;
      final pt = Offset(xOf(minute), yOf(h));
      canvas.drawLine(
        Offset(pt.dx, _top - 10),
        Offset(pt.dx, _top + chartH),
        Paint()
          ..color = palette.textPrimary.withValues(alpha: 0.6)
          ..strokeWidth = 1.2,
      );
      canvas.drawCircle(
        pt,
        11,
        Paint()
          ..color = palette.accent.withValues(alpha: 0.35)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
      );
      canvas.drawCircle(pt, 6, Paint()..color = palette.textPrimary);
      canvas.drawCircle(pt, 3.5, Paint()..color = palette.accent);
    }
  }

  TextPainter _layout(String text, Color color, double size, {bool bold = false}) => TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(color: color, fontSize: size, fontWeight: bold ? FontWeight.w700 : FontWeight.w500),
        ),
        textDirection: ui.TextDirection.ltr,
      )..layout();

  void _text(Canvas canvas, String text, Offset at, Color color, double size) =>
      _layout(text, color, size).paint(canvas, at);

  @override
  bool shouldRepaint(covariant _TidePainter old) =>
      old.minute != minute || old.curve != curve || old.palette != palette || old.nowMinute != nowMinute;
}
