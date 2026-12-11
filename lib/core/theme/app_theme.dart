import 'package:flutter/material.dart';

import 'sonar_palette.dart';

abstract final class AppTheme {
  static final radius14 = BorderRadius.circular(14);
  static final radius20 = BorderRadius.circular(20);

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
      visualDensity: VisualDensity.standard,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      // Smooth, modern screen transitions on every platform.
      pageTransitionsTheme: const PageTransitionsTheme(builders: {
        TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
      }),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        foregroundColor: p.textPrimary,
        titleTextStyle: textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.2),
      ),
      cardTheme: CardThemeData(
        color: p.glassFill,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: radius20, side: BorderSide(color: p.glassBorder)),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: p.backgroundDeep,
        modalBackgroundColor: p.backgroundDeep,
        surfaceTintColor: Colors.transparent,
        showDragHandle: false,
        dragHandleColor: p.textSecondary.withValues(alpha: 0.5),
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
        clipBehavior: Clip.antiAlias,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: p.backgroundDeep,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24), side: BorderSide(color: p.glassBorder)),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: p.backgroundDeep,
        contentTextStyle: textTheme.bodyMedium?.copyWith(color: p.textPrimary),
        actionTextColor: p.accent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: p.glassBorder)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: p.accent,
          foregroundColor: p.onAccent,
          minimumSize: const Size(64, 48),
          shape: RoundedRectangleBorder(borderRadius: radius14),
          textStyle: textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: p.accent,
          foregroundColor: p.onAccent,
          elevation: 0,
          minimumSize: const Size(64, 48),
          shape: RoundedRectangleBorder(borderRadius: radius14),
          textStyle: textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: p.accent,
          minimumSize: const Size(64, 48),
          side: BorderSide(color: p.accent.withValues(alpha: 0.55)),
          shape: RoundedRectangleBorder(borderRadius: radius14),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: p.accent, minimumSize: const Size(48, 44)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: p.glassFill,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        hintStyle: textTheme.bodyMedium?.copyWith(color: p.textSecondary),
        border: OutlineInputBorder(borderRadius: radius14, borderSide: BorderSide(color: p.glassBorder)),
        enabledBorder: OutlineInputBorder(borderRadius: radius14, borderSide: BorderSide(color: p.glassBorder)),
        focusedBorder: OutlineInputBorder(borderRadius: radius14, borderSide: BorderSide(color: p.accent, width: 1.6)),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: p.glassFill,
        selectedColor: p.accent.withValues(alpha: 0.22),
        side: BorderSide(color: p.glassBorder),
        shape: const StadiumBorder(),
        labelStyle: textTheme.labelLarge?.copyWith(color: p.textPrimary, fontWeight: FontWeight.w600),
        checkmarkColor: p.accent,
      ),
      listTileTheme: ListTileThemeData(
        iconColor: p.accent,
        shape: RoundedRectangleBorder(borderRadius: radius14),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? p.onAccent : p.textSecondary),
        trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? p.accent : p.glassFillStrong),
        trackOutlineColor: WidgetStateProperty.all(p.glassBorder),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: p.accent,
        linearTrackColor: p.glassFillStrong,
        circularTrackColor: Colors.transparent,
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: p.accent,
        thumbColor: p.accent,
        inactiveTrackColor: p.glassFillStrong,
        overlayColor: p.accent.withValues(alpha: 0.14),
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: p.accent,
        unselectedLabelColor: p.textSecondary,
        indicatorColor: p.accent,
        dividerColor: Colors.transparent,
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(color: p.backgroundDeep, borderRadius: radius14, border: Border.all(color: p.glassBorder)),
        textStyle: textTheme.bodySmall?.copyWith(color: p.textPrimary),
      ),
      extensions: <ThemeExtension<dynamic>>[p],
    );
  }
}
