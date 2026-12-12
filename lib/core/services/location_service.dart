import 'dart:async';

import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum LocationFailure { serviceDisabled, denied, deniedForever, unavailable }

class LocationResult {
  const LocationResult.success(double this.latitude, double this.longitude) : failure = null;

  const LocationResult.failed(LocationFailure this.failure)
      : latitude = null,
        longitude = null;

  final double? latitude;
  final double? longitude;
  final LocationFailure? failure;

  bool get ok => latitude != null && longitude != null;
}

class PlaceInfo {
  const PlaceInfo({this.countryCode, this.countryName, this.locality});

  final String? countryCode;
  final String? countryName;
  final String? locality;
}

/// Single source of truth for device position. Concurrent callers share one
/// in-flight request so the permission dialog is only ever shown once.
class LocationService {
  LocationService({SharedPreferences? prefs}) : _prefs = prefs;

  static const _freshness = Duration(minutes: 5);
  static const _kFix = 'location.last_fix';
  static const _kPlace = 'location.last_place';

  final SharedPreferences? _prefs;

  /// The last GPS fix from any earlier session, so screens can paint at once
  /// while the phone looks for a new one.
  LocationResult? get rememberedFix {
    final raw = _prefs?.getString(_kFix);
    if (raw == null) return null;
    final parts = raw.split(',');
    if (parts.length != 2) return null;
    final lat = double.tryParse(parts[0]);
    final lon = double.tryParse(parts[1]);
    return (lat == null || lon == null) ? null : LocationResult.success(lat, lon);
  }

  /// The place name saved with [rememberedFix].
  PlaceInfo? get rememberedPlace {
    final raw = _prefs?.getString(_kPlace);
    if (raw == null) return null;
    final parts = raw.split('|');
    if (parts.length != 3) return null;
    String? v(String x) => x.isEmpty ? null : x;
    return PlaceInfo(countryCode: v(parts[0]), countryName: v(parts[1]), locality: v(parts[2]));
  }

  Future<LocationResult>? _inFlight;
  LocationResult? _last;
  DateTime? _lastAt;
  final Map<String, PlaceInfo> _placeCache = {};

  Future<LocationResult> current({bool forceRefresh = false}) {
    final last = _last;
    final lastAt = _lastAt;
    if (!forceRefresh &&
        last != null &&
        last.ok &&
        lastAt != null &&
        DateTime.now().difference(lastAt) < _freshness) {
      return Future.value(last);
    }
    return _inFlight ??= _resolve().whenComplete(() => _inFlight = null);
  }

  Future<LocationResult> _resolve() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        return _store(const LocationResult.failed(LocationFailure.serviceDisabled));
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied) {
        return _store(const LocationResult.failed(LocationFailure.denied));
      }
      if (permission == LocationPermission.deniedForever) {
        return _store(const LocationResult.failed(LocationFailure.deniedForever));
      }
      // A fix the phone took in the last 30 minutes is good enough for
      // weather, tides and fish activity, and needs no GPS at all.
      try {
        final known = await Geolocator.getLastKnownPosition();
        if (known != null && DateTime.now().difference(known.timestamp).abs() < const Duration(minutes: 30)) {
          _refineInBackground();
          return _store(LocationResult.success(known.latitude, known.longitude));
        }
      } catch (_) {
        // Fall through to a fresh fix.
      }
      // Quick network/Wi-Fi based fix first (usually under 2 s), precise GPS
      // afterwards in the background for the map.
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.low,
          timeLimit: Duration(seconds: 8),
        ),
      );
      _refineInBackground();
      return _store(LocationResult.success(position.latitude, position.longitude));
    } on TimeoutException {
      return _store(await _lastKnownOrFailure());
    } catch (_) {
      return _store(await _lastKnownOrFailure());
    }
  }

  bool _refining = false;

  /// Gets a precise GPS fix without making anyone wait for it; the next
  /// screen that asks for the position gets the better one.
  void _refineInBackground() {
    if (_refining) return;
    _refining = true;
    Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: Duration(seconds: 25),
      ),
    ).then((pos) {
      _store(LocationResult.success(pos.latitude, pos.longitude));
    }).catchError((Object _) {}).whenComplete(() => _refining = false);
  }

  Future<LocationResult> _lastKnownOrFailure() async {
    try {
      final known = await Geolocator.getLastKnownPosition();
      if (known != null) return LocationResult.success(known.latitude, known.longitude);
    } catch (_) {
      // Fall through to failure.
    }
    return const LocationResult.failed(LocationFailure.unavailable);
  }

  LocationResult _store(LocationResult result) {
    _last = result;
    _lastAt = DateTime.now();
    if (result.ok) _prefs?.setString(_kFix, '${result.latitude},${result.longitude}');
    return result;
  }

  /// Reverse-geocodes coordinates to country + locality. Cached per ~1 km cell.
  Future<PlaceInfo?> placeFor(double latitude, double longitude) async {
    final key = '${latitude.toStringAsFixed(2)},${longitude.toStringAsFixed(2)}';
    final cached = _placeCache[key];
    if (cached != null) return cached;
    try {
      final marks = await placemarkFromCoordinates(latitude, longitude);
      if (marks.isEmpty) return null;
      final p = marks.first;
      final info = PlaceInfo(
        countryCode: _clean(p.isoCountryCode)?.toUpperCase(),
        countryName: _clean(p.country),
        locality: _firstNonEmpty([p.locality, p.subAdministrativeArea, p.administrativeArea, p.name]),
      );
      _placeCache[key] = info;
      _prefs?.setString(_kPlace, '${info.countryCode ?? ''}|${info.countryName ?? ''}|${info.locality ?? ''}');
      return info;
    } catch (_) {
      return null;
    }
  }

  Future<bool> openAppSettings() => Geolocator.openAppSettings();

  Future<bool> openLocationSettings() => Geolocator.openLocationSettings();

  static String? _clean(String? value) {
    final v = value?.trim();
    return (v == null || v.isEmpty) ? null : v;
  }

  static String? _firstNonEmpty(List<String?> values) {
    for (final v in values) {
      final c = _clean(v);
      if (c != null) return c;
    }
    return null;
  }
}
