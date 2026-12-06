import 'package:flutter/material.dart';

/// Raw brand colors. Widgets should read colors through [SonarPalette]
/// (via `context.palette`) so they adapt to Dark / Daylight mode.
abstract final class AppColors {
  // Dark mode — abyssal sonar interface
  static const abyssNavy = Color(0xFF060D1F);
  static const abyssDeep = Color(0xFF030713);
  static const abyssMid = Color(0xFF0B1A3A);
  static const bioCyan = Color(0xFF00F5D4);
  static const sonarGreen = Color(0xFF00FF87);
  static const alertAmber = Color(0xFFFF9F1C);
  static const dangerRed = Color(0xFFFF4D6D);
  static const uvViolet = Color(0xFF9B5CFF);
  static const seabedDark = Color(0xFF02040B);

  // Light mode — high-contrast daylight
  static const marineWhite = Color(0xFFF4F7FB);
  static const oceanNavyText = Color(0xFF0B192C);
  static const slate = Color(0xFF4A5A70);
  static const daylightCyan = Color(0xFF00796B);
  static const daylightGreen = Color(0xFF008A4E);
  static const daylightAmber = Color(0xFFC25E00);
  static const daylightDanger = Color(0xFFC81E45);
  static const daylightViolet = Color(0xFF6A2FD6);
  static const daylightWaterTop = Color(0xFF1C5A8C);
  static const daylightWaterBottom = Color(0xFF0B2545);
}
