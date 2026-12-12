import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../utils/units.dart';

/// What is shown behind the main screens.
enum BackgroundChoice { photo, custom, none }

/// Persists user-facing preferences: theme mode and unit system.
class SettingsController extends ChangeNotifier {
  SettingsController(this._prefs);

  static const _kThemeMode = 'settings.theme_mode';
  static const _kUnits = 'settings.units';
  static const _kBackground = 'settings.background';
  static const _kBackgroundPath = 'settings.background_path';
  static const _imperialCountries = {'US', 'LR', 'MM'};

  final SharedPreferences _prefs;

  ThemeMode _themeMode = ThemeMode.dark; // Dark is default for dawn/night fishing.
  UnitSystem _units = UnitSystem.metric;
  BackgroundChoice _background = BackgroundChoice.photo;
  String? _customBackgroundPath;

  ThemeMode get themeMode => _themeMode;
  UnitSystem get units => _units;
  UnitFormatter get formatter => UnitFormatter(_units);
  BackgroundChoice get background => _background;
  String? get customBackgroundPath => _customBackgroundPath;

  void load() {
    final storedTheme = _prefs.getString(_kThemeMode);
    _themeMode = ThemeMode.values.firstWhere(
      (m) => m.name == storedTheme,
      orElse: () => ThemeMode.dark,
    );

    final storedBackground = _prefs.getString(_kBackground);
    _background = BackgroundChoice.values.firstWhere(
      (b) => b.name == storedBackground,
      orElse: () => BackgroundChoice.photo,
    );
    _customBackgroundPath = _prefs.getString(_kBackgroundPath);

    final storedUnits = _prefs.getString(_kUnits);
    if (storedUnits != null) {
      _units = UnitSystem.values.firstWhere(
        (u) => u.name == storedUnits,
        orElse: () => UnitSystem.metric,
      );
    } else {
      final country = PlatformDispatcher.instance.locale.countryCode?.toUpperCase();
      _units = _imperialCountries.contains(country) ? UnitSystem.imperial : UnitSystem.metric;
    }
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    if (mode == _themeMode) return;
    _themeMode = mode;
    notifyListeners();
    await _prefs.setString(_kThemeMode, mode.name);
  }

  Future<void> setUnits(UnitSystem units) async {
    if (units == _units) return;
    _units = units;
    notifyListeners();
    await _prefs.setString(_kUnits, units.name);
  }

  /// Default photo, the user's own photo ([path]), or no photo.
  Future<void> setBackground(BackgroundChoice choice, {String? path}) async {
    _background = choice;
    if (path != null) _customBackgroundPath = path;
    notifyListeners();
    await _prefs.setString(_kBackground, choice.name);
    if (path != null) await _prefs.setString(_kBackgroundPath, path);
  }
}
