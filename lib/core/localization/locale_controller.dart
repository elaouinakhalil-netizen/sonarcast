import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/location_service.dart';
import 'app_localizations.dart';
import 'geo_locale_engine.dart';

enum LocaleSource { device, gps }

/// Smart Geo-Localization: picks the UI language from the user's physical
/// country (GPS → reverse geocode), with the Arab-countries-default-to-English
/// rule, and a persisted manual override from Settings.
class LocaleController extends ChangeNotifier {
  LocaleController({
    required SharedPreferences prefs,
    required LocationService locationService,
  })  : _prefs = prefs,
        _location = locationService {
    final saved = prefs.getString(_kOverride);
    if (saved != null && AppLocalizations.supportedLanguageCodes.contains(saved)) {
      _override = Locale(saved);
    }
    final device = PlatformDispatcher.instance.locale;
    _detected = GeoLocaleEngine.fromDeviceLocale(device);
    _detectedCountryCode = device.countryCode?.toUpperCase();
  }

  static const _kOverride = 'locale.override';

  final SharedPreferences _prefs;
  final LocationService _location;

  Locale? _override;
  late Locale _detected;
  String? _detectedCountryCode;
  String? _detectedCountryName;
  LocaleSource _source = LocaleSource.device;

  /// The locale the app renders in.
  Locale get locale => _override ?? _detected;

  Locale get detectedLocale => _detected;
  bool get isAutomatic => _override == null;
  String? get detectedCountryCode => _detectedCountryCode;
  String? get detectedCountryName => _detectedCountryName;
  LocaleSource get source => _source;
  bool get isInArabCountry => GeoLocaleEngine.isArabCountry(_detectedCountryCode);

  /// Resolves the user's physical country via GPS and updates the auto locale.
  Future<void> initialize() async {
    final result = await _location.current();
    if (!result.ok) return;
    final place = await _location.placeFor(result.latitude!, result.longitude!);
    final code = place?.countryCode;
    if (code == null || code.isEmpty) return;

    _detectedCountryCode = code;
    _detectedCountryName = place?.countryName;
    _source = LocaleSource.gps;
    _detected = GeoLocaleEngine.localeForCountry(code);
    notifyListeners();
  }

  /// Pass `null` to return to automatic detection.
  Future<void> setOverride(Locale? locale) async {
    _override = locale;
    notifyListeners();
    if (locale == null) {
      await _prefs.remove(_kOverride);
    } else {
      await _prefs.setString(_kOverride, locale.languageCode);
    }
  }
}
