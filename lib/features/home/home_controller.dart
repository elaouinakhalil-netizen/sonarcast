import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/engine/feeding_engine.dart';
import '../../core/engine/moon_calculator.dart';
import '../../core/engine/underwater_engine.dart';
import '../../core/models/marine_conditions.dart';
import '../../core/services/location_service.dart';
import '../../core/services/marine_weather_service.dart';

enum HomeStatus { idle, loading, ready, error }

/// Everything the Home Dashboard renders, derived once per refresh.
class HomeSnapshot {
  const HomeSnapshot({
    required this.conditions,
    required this.place,
    required this.moon,
    required this.clarity,
    required this.feeding,
    required this.sonar,
    required this.lure,
  });

  factory HomeSnapshot.derive({required MarineConditions conditions, PlaceInfo? place}) {
    final moon = MoonCalculator.at(DateTime.now());
    final clarity = ClarityEstimator.estimate(conditions);
    final feeding = FeedingEngine.analyze(conditions: conditions, moon: moon);
    final sonar = SonarEnvironment.derive(conditions: conditions, clarity: clarity, feeding: feeding);
    final lure = LureAdvisor.advise(
      isDay: conditions.isDay,
      lowLight: feeding.isLowLight,
      uvIndex: conditions.uvIndex,
      clarity: clarity,
    );
    return HomeSnapshot(
      conditions: conditions,
      place: place,
      moon: moon,
      clarity: clarity,
      feeding: feeding,
      sonar: sonar,
      lure: lure,
    );
  }

  final MarineConditions conditions;
  final PlaceInfo? place;
  final MoonInfo moon;
  final WaterClarity clarity;
  final FeedingAnalysis feeding;
  final SonarEnvironment sonar;
  final LureAdvice lure;
}

class HomeController extends ChangeNotifier {
  HomeController({
    required LocationService locationService,
    required MarineWeatherService weatherService,
  })  : _location = locationService,
        _weather = weatherService {
    _timer = Timer.periodic(const Duration(minutes: 15), (_) => refresh());
  }

  final LocationService _location;
  final MarineWeatherService _weather;
  Timer? _timer;

  HomeStatus _status = HomeStatus.idle;
  bool _refreshing = false;
  LocationFailure? _locationFailure;
  bool _networkError = false;
  HomeSnapshot? _snapshot;

  HomeStatus get status => _status;
  bool get isRefreshing => _refreshing;
  LocationFailure? get locationFailure => _locationFailure;
  bool get hasNetworkError => _networkError;
  HomeSnapshot? get snapshot => _snapshot;
  LocationService get locationService => _location;

  Future<void> refresh({bool force = false}) async {
    if (_refreshing) return;
    _refreshing = true;
    if (_snapshot == null) _status = HomeStatus.loading;
    notifyListeners();

    try {
      // 1. Paint at once from the last known place (saved data, refreshed in
      //    the background) while the phone looks for its position.
      final remembered = _location.rememberedFix;
      final early = (_snapshot == null && remembered != null)
          ? _show(remembered.latitude!, remembered.longitude!, preferCache: true, place: _location.rememberedPlace)
              .catchError((Object _) {})
          : null;

      // 2. Position (last fix of the phone, else a quick network fix).
      final location = await _location.current(forceRefresh: force);
      await early;
      if (!location.ok) {
        _locationFailure = location.failure;
        if (_snapshot == null) _status = HomeStatus.error;
        return;
      }
      _locationFailure = null;

      // 3. Live data for where we really are. Served from cache when it is
      //    under 20 minutes old, so this is usually instant.
      await _show(location.latitude!, location.longitude!, place: _snapshot?.place);
      _networkError = false;
      _updatePlace(location.latitude!, location.longitude!);
    } catch (error, stack) {
      debugPrint('Home refresh failed: $error\n$stack');
      _networkError = true;
      if (_snapshot == null) _status = HomeStatus.error;
    } finally {
      _refreshing = false;
      notifyListeners();
    }
  }

  Future<void> _show(double lat, double lon, {bool preferCache = false, PlaceInfo? place}) async {
    final conditions = await _weather.fetch(lat, lon, preferCache: preferCache);
    _snapshot = HomeSnapshot.derive(conditions: conditions, place: place ?? _snapshot?.place);
    _status = HomeStatus.ready;
    notifyListeners();
  }

  /// The place name comes from the phone's geocoder, which can be slow: it
  /// never holds the data back, it just fills in when ready.
  void _updatePlace(double lat, double lon) {
    _location.placeFor(lat, lon).timeout(const Duration(seconds: 6), onTimeout: () => null).then((place) {
      final snap = _snapshot;
      if (place == null || snap == null) return;
      _snapshot = HomeSnapshot.derive(conditions: snap.conditions, place: place);
      notifyListeners();
    }).catchError((Object _) {});
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
