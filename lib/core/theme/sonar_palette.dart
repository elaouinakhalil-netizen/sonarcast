import 'package:flutter/material.dart';

import 'app_colors.dart';

/// Semantic color tokens for the futuristic marine UI.
@immutable
class SonarPalette extends ThemeExtension<SonarPalette> {
  const SonarPalette({
    required this.background,
    required this.backgroundDeep,
    required this.glassFill,
    required this.glassFillStrong,
    required this.glassBorder,
    required this.accent,
    required this.sonar,
    required this.alert,
    required this.danger,
    required this.uv,
    required this.textPrimary,
    required this.textSecondary,
    required this.waterTop,
    required this.waterBottom,
    required this.seabed,
    required this.onAccent,
  });

  final Color background;
  final Color backgroundDeep;
  final Color glassFill;
  final Color glassFillStrong;
  final Color glassBorder;
  final Color accent;
  final Color sonar;
  final Color alert;
  final Color danger;
  final Color uv;
  final Color textPrimary;
  final Color textSecondary;
  final Color waterTop;
  final Color waterBottom;
  final Color seabed;
  final Color onAccent;

  static const dark = SonarPalette(
    background: AppColors.abyssNavy,
    backgroundDeep: AppColors.abyssDeep,
    glassFill: Color(0x1AFFFFFF),
    glassFillStrong: Color(0x2EFFFFFF),
    glassBorder: Color(0x24FFFFFF),
    accent: AppColors.bioCyan,
    sonar: AppColors.sonarGreen,
    alert: AppColors.alertAmber,
    danger: AppColors.dangerRed,
    uv: AppColors.uvViolet,
    textPrimary: Color(0xFFEEF2EA),
    textSecondary: Color(0xFFAEBBA6),
    waterTop: Color(0xFF0F3442),
    waterBottom: AppColors.abyssDeep,
    seabed: AppColors.seabedDark,
    onAccent: Color(0xFF13200B),
  );

  static const light = SonarPalette(
    background: AppColors.marineWhite,
    backgroundDeep: Color(0xFFE4E9DD),
    glassFill: Color(0xCCFFFFFF),
    glassFillStrong: Color(0xF2FFFFFF),
    glassBorder: Color(0x3316210F),
    accent: AppColors.daylightCyan,
    sonar: AppColors.daylightGreen,
    alert: AppColors.daylightAmber,
    danger: AppColors.daylightDanger,
    uv: AppColors.daylightViolet,
    textPrimary: AppColors.oceanNavyText,
    textSecondary: AppColors.slate,
    waterTop: AppColors.daylightWaterTop,
    waterBottom: AppColors.daylightWaterBottom,
    seabed: Color(0xFF06101F),
    onAccent: Colors.white,
  );

  @override
  SonarPalette copyWith({
    Color? background,
    Color? backgroundDeep,
    Color? glassFill,
    Color? glassFillStrong,
    Color? glassBorder,
    Color? accent,
    Color? sonar,
    Color? alert,
    Color? danger,
    Color? uv,
    Color? textPrimary,
    Color? textSecondary,
    Color? waterTop,
    Color? waterBottom,
    Color? seabed,
    Color? onAccent,
  }) {
    return SonarPalette(
      background: background ?? this.background,
      backgroundDeep: backgroundDeep ?? this.backgroundDeep,
      glassFill: glassFill ?? this.glassFill,
      glassFillStrong: glassFillStrong ?? this.glassFillStrong,
      glassBorder: glassBorder ?? this.glassBorder,
      accent: accent ?? this.accent,
      sonar: sonar ?? this.sonar,
      alert: alert ?? this.alert,
      danger: danger ?? this.danger,
      uv: uv ?? this.uv,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      waterTop: waterTop ?? this.waterTop,
      waterBottom: waterBottom ?? this.waterBottom,
      seabed: seabed ?? this.seabed,
      onAccent: onAccent ?? this.onAccent,
    );
  }

  @override
  SonarPalette lerp(ThemeExtension<SonarPalette>? other, double t) {
    if (other is! SonarPalette) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return SonarPalette(
      background: l(background, other.background),
      backgroundDeep: l(backgroundDeep, other.backgroundDeep),
      glassFill: l(glassFill, other.glassFill),
      glassFillStrong: l(glassFillStrong, other.glassFillStrong),
      glassBorder: l(glassBorder, other.glassBorder),
      accent: l(accent, other.accent),
      sonar: l(sonar, other.sonar),
      alert: l(alert, other.alert),
      danger: l(danger, other.danger),
      uv: l(uv, other.uv),
      textPrimary: l(textPrimary, other.textPrimary),
      textSecondary: l(textSecondary, other.textSecondary),
      waterTop: l(waterTop, other.waterTop),
      waterBottom: l(waterBottom, other.waterBottom),
      seabed: l(seabed, other.seabed),
      onAccent: l(onAccent, other.onAccent),
    );
  }
}

extension SonarThemeContext on BuildContext {
  SonarPalette get palette => Theme.of(this).extension<SonarPalette>()!;
}
