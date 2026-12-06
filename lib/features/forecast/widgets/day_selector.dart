import 'package:flutter/material.dart';

import '../../../core/localization/app_localizations.dart';
import '../../../core/settings/settings_controller.dart';
import '../../../core/theme/sonar_palette.dart';
import '../../../shared/widgets/moon_glyph.dart';
import '../../premium/entitlement_controller.dart';
import 'package:provider/provider.dart';
import '../forecast_controller.dart';
import '../forecast_labels.dart';

/// Horizontal, tappable 15-day calendar bar.
class DaySelector extends StatefulWidget {
  const DaySelector({
    super.key,
    required this.insights,
    required this.selected,
    required this.onSelect,
    required this.settings,
  });

  final List<DayInsight> insights;
  final int selected;
  final ValueChanged<int> onSelect;
  final SettingsController settings;

  @override
  State<DaySelector> createState() => _DaySelectorState();
}

class _DaySelectorState extends State<DaySelector> {
  static const _itemWidth = 72.0;
  static const _gap = 8.0;
  final _controller = ScrollController();

  @override
  void didUpdateWidget(covariant DaySelector oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selected != widget.selected && _controller.hasClients) {
      final target = (widget.selected * (_itemWidth + _gap)) - (_controller.position.viewportDimension - _itemWidth) / 2;
      _controller.animateTo(
        target.clamp(0.0, _controller.position.maxScrollExtent).toDouble(),
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l = context.l10n;
    final textTheme = Theme.of(context).textTheme;
    final units = widget.settings.formatter;

    return SizedBox(
      height: 150,
      child: ListView.separated(
        controller: _controller,
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: widget.insights.length,
        separatorBuilder: (_, __) => const SizedBox(width: _gap),
        itemBuilder: (context, i) {
          final insight = widget.insights[i];
          final day = insight.day;
          final selected = i == widget.selected;
          final actColor = activityColor(p, insight.activity.level);
          final label = i == 0 ? l.t(F.today) : weekdayShort(context, day.date);
          final locked = i > 0 && !context.watch<EntitlementController>().isPremium;

          return GestureDetector(
            onTap: () => widget.onSelect(i),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              width: _itemWidth,
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                color: selected ? p.accent.withValues(alpha: 0.16) : p.glassFill,
                border: Border.all(color: selected ? p.accent : p.glassBorder, width: selected ? 1.6 : 1),
                boxShadow: selected ? [BoxShadow(color: p.accent.withValues(alpha: 0.35), blurRadius: 18, spreadRadius: -4)] : null,
              ),
              child: Column(
                children: [
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.labelMedium?.copyWith(
                      color: selected ? p.accent : p.textSecondary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text('${day.date.day}', style: textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 2),
                  Icon(weatherIcon(day.weatherCode), size: 20, color: weatherIconColor(p, day.weatherCode)),
                  const SizedBox(height: 4),
                  FittedBox(
                    child: Text(
                      '${day.tempMax == null ? '—' : units.temp(day.tempMax!)} ${day.tempMin == null ? '' : units.temp(day.tempMin!)}',
                      style: textTheme.bodySmall?.copyWith(fontSize: 11, color: p.textPrimary),
                    ),
                  ),
                  const Spacer(),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (locked)
                        Icon(Icons.lock_rounded, size: 12, color: p.alert)
                      else
                        MoonGlyph(fraction: insight.lunar.illumination.phase, size: 13, glow: false),
                      const SizedBox(width: 6),
                      Container(
                        width: 9,
                        height: 9,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: actColor,
                          boxShadow: [BoxShadow(color: actColor, blurRadius: 6)],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
