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
      if (_snapshot == null) await _paintFromMemory();
      final location = await _location.current(forceRefresh: force);
      if (!location.ok) {
        _locationFailure = location.failure;
        if (_snapshot == null) _status = HomeStatus.error;
        return;
      }
      _locationFailure = null;

      final lat = location.latitude!;
      final lon = location.longitude!;
      final conditionsFuture = _weather.fetch(lat, lon);
      final placeFuture = _location.placeFor(lat, lon);
      final conditions = await conditionsFuture;
      final place = await placeFuture;

      _snapshot = HomeSnapshot.derive(conditions: conditions, place: place);
      _networkError = false;
      _status = HomeStatus.ready;
    } catch (error, stack) {
      debugPrint('Home refresh failed: $error\n$stack');
      _networkError = true;
      if (_snapshot == null) _status = HomeStatus.error;
    } finally {
      _refreshing = false;
      notifyListeners();
    }
  }

  /// First launch of the day: show the last known place and its saved
  /// conditions straight away, then let [refresh] replace them with live data.
  Future<void> _paintFromMemory() async {
    final fix = _location.rememberedFix;
    if (fix == null) return;
    try {
      final conditions = await _weather
          .fetch(fix.latitude!, fix.longitude!, preferCache: true)
          .timeout(const Duration(seconds: 3));
      if (_snapshot != null) return;
      _snapshot = HomeSnapshot.derive(conditions: conditions, place: _location.rememberedPlace);
      _status = HomeStatus.ready;
      notifyListeners();
    } catch (_) {
      // Nothing saved yet: the normal path below fills the screen.
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
