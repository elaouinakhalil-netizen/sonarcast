import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../core/theme/sonar_palette.dart';

/// Scrubbable 24h line chart with glowing stroke and a value readout.
class HourlyChart extends StatefulWidget {
  const HourlyChart({
    super.key,
    required this.times,
    required this.values,
    required this.format,
    required this.formatTime,
    required this.color,
    required this.emptyLabel,
    this.height = 170,
  });

  final List<DateTime> times;
  final List<double?> values;
  final String Function(double value) format;
  final String Function(DateTime time) formatTime;
  final Color color;
  final String emptyLabel;
  final double height;

  @override
  State<HourlyChart> createState() => _HourlyChartState();
}

class _HourlyChartState extends State<HourlyChart> {
  static const _padH = 10.0;
  int _selected = 0;

  int get _validCount => widget.values.whereType<double>().length;

  void _selectAt(double dx, double width) {
    final n = widget.values.length;
    if (n < 2) return;
    final usable = width - _padH * 2;
    final index = (((dx - _padH) / usable) * (n - 1)).round().clamp(0, n - 1).toInt();
    if (index != _selected) setState(() => _selected = index);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final textTheme = Theme.of(context).textTheme;

    if (_validCount < 2) {
      return SizedBox(
        height: 80,
        child: Center(child: Text(widget.emptyLabel, style: textTheme.bodySmall)),
      );
    }

    final selected = _selected.clamp(0, widget.values.length - 1).toInt();
    final value = widget.values[selected];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(widget.formatTime(widget.times[selected]), style: textTheme.bodySmall),
            const SizedBox(width: 10),
            Text(
              value == null ? '—' : widget.format(value),
              style: textTheme.titleMedium?.copyWith(color: widget.color),
            ),
          ],
        ),
        const SizedBox(height: 8),
        LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (d) => _selectAt(d.localPosition.dx, width),
              onHorizontalDragStart: (d) => _selectAt(d.localPosition.dx, width),
              onHorizontalDragUpdate: (d) => _selectAt(d.localPosition.dx, width),
              child: CustomPaint(
                size: Size(width, widget.height),
                painter: _ChartPainter(
                  values: widget.values,
                  labels: [
                    for (var i = 0; i < widget.times.length; i++)
                      i % 6 == 0 ? widget.formatTime(widget.times[i]) : null,
                  ],
                  selected: selected,
                  color: widget.color,
                  gridColor: p.glassBorder,
                  labelColor: p.textSecondary,
                  padH: _padH,
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

class _ChartPainter extends CustomPainter {
  _ChartPainter({
    required this.values,
    required this.labels,
    required this.selected,
    required this.color,
    required this.gridColor,
    required this.labelColor,
    required this.padH,
  });

  final List<double?> values;
  final List<String?> labels;
  final int selected;
  final Color color;
  final Color gridColor;
  final Color labelColor;
  final double padH;

  static const _padTop = 12.0;
  static const _padBottom = 22.0;

  @override
  void paint(Canvas canvas, Size size) {
    final valid = values.whereType<double>();
    var minV = valid.reduce(math.min);
    var maxV = valid.reduce(math.max);
    if ((maxV - minV).abs() < 1e-6) {
      minV -= 1;
      maxV += 1;
    }
    final range = maxV - minV;
    minV -= range * 0.12;
    maxV += range * 0.12;

    final chartH = size.height - _padTop - _padBottom;
    final chartW = size.width - padH * 2;
    final n = values.length;

    Offset pointAt(int i, double v) => Offset(
          padH + chartW * (i / (n - 1)),
          _padTop + chartH * (1 - (v - minV) / (maxV - minV)),
        );

    // Grid
    final grid = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    for (var g = 0; g <= 3; g++) {
      final y = _padTop + chartH * g / 3;
      canvas.drawLine(Offset(padH, y), Offset(size.width - padH, y), grid);
    }

    // Line + fill
    final points = <Offset>[];
    for (var i = 0; i < n; i++) {
      final v = values[i];
      if (v != null) points.add(pointAt(i, v));
    }
    final line = Path()..moveTo(points.first.dx, points.first.dy);
    for (var i = 1; i < points.length; i++) {
      final prev = points[i - 1];
      final cur = points[i];
      final midX = (prev.dx + cur.dx) / 2;
      line.cubicTo(midX, prev.dy, midX, cur.dy, cur.dx, cur.dy);
    }
    final fill = Path.from(line)
      ..lineTo(points.last.dx, _padTop + chartH)
      ..lineTo(points.first.dx, _padTop + chartH)
      ..close();
    canvas.drawPath(
      fill,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(0, _padTop),
          Offset(0, _padTop + chartH),
          [color.withValues(alpha: 0.35), color.withValues(alpha: 0.0)],
        ),
    );
    canvas.drawPath(
      line,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..color = color.withValues(alpha: 0.35)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
    canvas.drawPath(
      line,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round
        ..color = color,
    );

    // Time labels
    for (var i = 0; i < labels.length && i < n; i++) {
      final label = labels[i];
      if (label == null) continue;
      final tp = TextPainter(
        text: TextSpan(text: label, style: TextStyle(color: labelColor, fontSize: 10)),
        textDirection: ui.TextDirection.ltr,
      )..layout();
      final x = (padH + chartW * (i / (n - 1)) - tp.width / 2).clamp(0.0, math.max(0.0, size.width - tp.width)).toDouble();
      tp.paint(canvas, Offset(x, size.height - tp.height));
    }

    // Selection
    final sv = values[selected];
    if (sv != null) {
      final sp = pointAt(selected, sv);
      canvas.drawLine(
        Offset(sp.dx, _padTop),
        Offset(sp.dx, _padTop + chartH),
        Paint()
          ..color = color.withValues(alpha: 0.5)
          ..strokeWidth = 1,
      );
      canvas.drawCircle(sp, 9, Paint()..color = color.withValues(alpha: 0.25));
      canvas.drawCircle(sp, 4.5, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(covariant _ChartPainter old) =>
      old.selected != selected || old.values != values || old.color != color || old.labels != labels;
}
