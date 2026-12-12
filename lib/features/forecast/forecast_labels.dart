import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/engine/activity_engine.dart';
import '../../core/localization/app_localizations.dart';
import '../../core/theme/sonar_palette.dart';

/// WMO weather code → icon.
IconData weatherIcon(int? code, {bool isDay = true}) {
  final c = code ?? 0;
  if (c == 0) return isDay ? Icons.wb_sunny_rounded : Icons.nightlight_round;
  if (c <= 2) return isDay ? Icons.wb_cloudy_rounded : Icons.nights_stay_rounded;
  if (c == 3) return Icons.cloud_rounded;
  if (c == 45 || c == 48) return Icons.blur_on_rounded;
  if (c >= 51 && c <= 57) return Icons.grain_rounded;
  if ((c >= 61 && c <= 67) || (c >= 80 && c <= 82)) return Icons.umbrella_rounded;
  if ((c >= 71 && c <= 77) || c == 85 || c == 86) return Icons.ac_unit_rounded;
  if (c >= 95) return Icons.flash_on_rounded;
  return Icons.cloud_queue_rounded;
}

Color weatherIconColor(SonarPalette p, int? code, {bool isDay = true}) {
  final c = code ?? 0;
  if (c <= 1) return isDay ? p.alert : p.textSecondary;
  if (c >= 95) return p.uv;
  if (c >= 51) return p.accent;
  return p.textSecondary;
}

Color activityColor(SonarPalette p, ActivityLevel level) => switch (level) {
      ActivityLevel.excellent => p.sonar,
      ActivityLevel.good => p.accent,
      ActivityLevel.fair => p.alert,
      ActivityLevel.poor => p.danger,
    };

F activityLabel(ActivityLevel level) => switch (level) {
      ActivityLevel.excellent => F.actExcellent,
      ActivityLevel.good => F.actGood,
      ActivityLevel.fair => F.actFair,
      ActivityLevel.poor => F.actPoor,
    };

Enum activityReasonLabel(ActivityReason r) => switch (r) {
      ActivityReason.majorPeriod => F.reasonMajor,
      ActivityReason.minorPeriod => F.reasonMinor,
      ActivityReason.dawn => S.reasonDawn,
      ActivityReason.dusk => S.reasonDusk,
      ActivityReason.strongMoon => S.reasonMoonStrong,
      ActivityReason.movingTide => F.reasonMovingTide,
      ActivityReason.slackTide => F.reasonSlack,
      ActivityReason.pressureFalling => S.reasonPressureFalling,
      ActivityReason.pressureRising => S.reasonPressureRising,
      ActivityReason.strongWind => S.reasonWindy,
      ActivityReason.brightMidday => S.reasonMidday,
      ActivityReason.roughSea => F.reasonRoughSea,
      ActivityReason.goodSurf => F.reasonGoodSurf,
      ActivityReason.glassySea => F.reasonGlassySea,
    };

String langCode(BuildContext context) => Localizations.localeOf(context).languageCode;

String hm(BuildContext context, DateTime t) => DateFormat.Hm(langCode(context)).format(t);

String hmOrDash(BuildContext context, DateTime? t) => t == null ? '—' : hm(context, t);

String weekdayShort(BuildContext context, DateTime t) => DateFormat.E(langCode(context)).format(t);

String dayMonth(BuildContext context, DateTime t) => DateFormat.MMMd(langCode(context)).format(t);

/// "Today", "Tomorrow" or the weekday.
String dayTitle(BuildContext context, int index, DateTime date) {
  final l = context.l10n;
  if (index == 0) return l.t(F.today);
  if (index == 1) return l.t(F.tomorrow);
  return DateFormat.EEEE(langCode(context)).format(date);
}
