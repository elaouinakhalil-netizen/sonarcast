import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../utils/units.dart';

/// Persists user-facing preferences: theme mode and unit system.
class SettingsController extends ChangeNotifier {
  SettingsController(this._prefs);

  static const _kThemeMode = 'settings.theme_mode';
  static const _kUnits = 'settings.units';
  static const _imperialCountries = {'US', 'LR', 'MM'};

  final SharedPreferences _prefs;

  ThemeMode _themeMode = ThemeMode.dark; // Dark is default for dawn/night fishing.
  UnitSystem _units = UnitSystem.metric;

  ThemeMode get themeMode => _themeMode;
  UnitSystem get units => _units;
  UnitFormatter get formatter => UnitFormatter(_units);

  void load() {
    final storedTheme = _prefs.getString(_kThemeMode);
    _themeMode = ThemeMode.values.firstWhere(
      (m) => m.name == storedTheme,
      orElse: () => ThemeMode.dark,
    );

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
}
