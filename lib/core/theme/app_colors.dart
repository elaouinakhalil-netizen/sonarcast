import 'package:flutter/material.dart';

/// Raw brand colors. Widgets should read colors through [SonarPalette]
/// (via `context.palette`) so they adapt to Dark / Daylight mode.
abstract final class AppColors {
  // Dark mode — "angler's gear": forest green, fresh green, lure orange
  static const abyssNavy = Color(0xFF111A14);
  static const abyssDeep = Color(0xFF0B120D);
  static const abyssMid = Color(0xFF1A2A1F);
  static const bioCyan = Color(0xFF8DC63F);
  static const sonarGreen = Color(0xFFB2DC6E);
  static const alertAmber = Color(0xFFF7A21B);
  static const dangerRed = Color(0xFFE5533D);
  static const uvViolet = Color(0xFF9C8CF2);
  static const seabedDark = Color(0xFF060A07);

  // Light mode — high-contrast daylight
  static const marineWhite = Color(0xFFF3F5EF);
  static const oceanNavyText = Color(0xFF16210F);
  static const slate = Color(0xFF55604C);
  static const daylightCyan = Color(0xFF4E7D1E);
  static const daylightGreen = Color(0xFF3F7A2A);
  static const daylightAmber = Color(0xFFC77700);
  static const daylightDanger = Color(0xFFC81E45);
  static const daylightViolet = Color(0xFF6A2FD6);
  static const daylightWaterTop = Color(0xFF1C5A8C);
  static const daylightWaterBottom = Color(0xFF0B2545);
}
