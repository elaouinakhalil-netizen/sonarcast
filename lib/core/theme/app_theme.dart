import 'package:flutter/material.dart';

import 'sonar_palette.dart';

abstract final class AppTheme {
  static ThemeData dark() => _build(Brightness.dark, SonarPalette.dark);

  static ThemeData light() => _build(Brightness.light, SonarPalette.light);

  static ThemeData _build(Brightness brightness, SonarPalette p) {
    final base = ThemeData(useMaterial3: true, brightness: brightness);

    final scheme = ColorScheme.fromSeed(
      seedColor: p.accent,
      brightness: brightness,
    ).copyWith(
      primary: p.accent,
      onPrimary: p.onAccent,
      secondary: p.sonar,
      onSecondary: p.onAccent,
      tertiary: p.alert,
      error: p.danger,
      surface: p.background,
      onSurface: p.textPrimary,
      onSurfaceVariant: p.textSecondary,
      outline: p.glassBorder,
    );

    final t = base.textTheme.apply(
      bodyColor: p.textPrimary,
      displayColor: p.textPrimary,
    );

    final textTheme = t.copyWith(
      displaySmall: t.displaySmall?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.5),
      headlineMedium: t.headlineMedium?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.3),
      headlineSmall: t.headlineSmall?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.2),
      titleLarge: t.titleLarge?.copyWith(fontWeight: FontWeight.w700),
      titleMedium: t.titleMedium?.copyWith(fontWeight: FontWeight.w700, letterSpacing: 0.1),
      titleSmall: t.titleSmall?.copyWith(fontWeight: FontWeight.w600, letterSpacing: 0.2),
      bodyMedium: t.bodyMedium?.copyWith(height: 1.4),
      bodySmall: t.bodySmall?.copyWith(color: p.textSecondary, height: 1.35),
      labelSmall: t.labelSmall?.copyWith(letterSpacing: 1.1, fontWeight: FontWeight.w700),
    );

    return base.copyWith(
      colorScheme: scheme,
      scaffoldBackgroundColor: p.background,
      textTheme: textTheme,
      dividerColor: p.glassBorder,
      splashColor: p.accent.withValues(alpha: 0.12),
      highlightColor: p.accent.withValues(alpha: 0.06),
      iconTheme: IconThemeData(color: p.textPrimary),
      extensions: <ThemeExtension<dynamic>>[p],
    );
  }
}
