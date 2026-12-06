import 'dart:async';

import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';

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
  static const _freshness = Duration(minutes: 5);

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
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: Duration(seconds: 15),
        ),
      );
      return _store(LocationResult.success(position.latitude, position.longitude));
    } on TimeoutException {
      return _store(await _lastKnownOrFailure());
    } catch (_) {
      return _store(await _lastKnownOrFailure());
    }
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
