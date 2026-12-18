import 'package:flutter/foundation.dart';

import '../../core/engine/activity_engine.dart';
import '../../core/engine/lunar_engine.dart';
import '../../core/models/forecast.dart';
import '../../core/models/tide.dart';
import '../../core/services/forecast_service.dart';
import '../../core/services/location_service.dart';
import '../../core/utils/spot_time.dart';

enum ForecastStatus { idle, loading, ready, error }

/// Everything the Tides & Forecast screen shows for one day.
class DayInsight {
  const DayInsight({required this.day, required this.lunar, required this.activity, this.tides});

  final ForecastDay day;
  final LunarDay lunar;
  final DayActivity activity;
  final TideSeries? tides;
}

class ForecastController extends ChangeNotifier {
  ForecastController({required LocationService locationService, required ForecastService forecastService})
      : _location = locationService,
        _service = forecastService;

  final LocationService _location;
  final ForecastService _service;

  ForecastStatus _status = ForecastStatus.idle;
  Forecast15? _forecast;
  List<DayInsight> _insights = const [];
  int _selected = 0;
  LocationFailure? _locationFailure;
  PlaceInfo? _place;
  bool _busy = false;
  bool _reloadQueued = false;
  ({double latitude, double longitude, String name})? _target;

  ForecastStatus get status => _status;
  Forecast15? get forecast => _forecast;
  List<DayInsight> get insights => _insights;
  int get selectedIndex => _selected;
  DayInsight? get selected => _insights.isEmpty ? null : _insights[_selected.clamp(0, _insights.length - 1).toInt()];
  LocationFailure? get locationFailure => _locationFailure;
  PlaceInfo? get place => _place;
  bool get isBusy => _busy;
  LocationService get locationService => _location;

  /// Name of the spot chosen on the map, or null when following GPS.
  String? get targetName => _target?.name;

  /// Shows the forecast for a spot picked on the map.
  Future<void> loadFor({required double latitude, required double longitude, required String name}) async {
    _target = (latitude: latitude, longitude: longitude, name: name);
    _resetForNewPlace();
    await load();
  }

  /// Returns to the forecast for the user's own position.
  Future<void> useMyLocation() async {
    if (_target == null) return;
    _target = null;
    _resetForNewPlace();
    await load(force: true);
  }

  void _resetForNewPlace() {
    _forecast = null;
    _insights = const [];
    _selected = 0;
    _place = null;
    _status = ForecastStatus.loading;
    notifyListeners();
  }

  /// Loads once; the tab calls this when it first becomes visible.
  Future<void> ensureLoaded() async {
    if (_status == ForecastStatus.idle) await load();
  }

  Future<void> load({bool force = false}) async {
    if (_busy) {
      _reloadQueued = true;
      return;
    }
    _busy = true;
    if (_forecast == null) _status = ForecastStatus.loading;
    notifyListeners();
    try {
      final target = _target;
      double lat;
      double lon;
      if (target != null) {
        lat = target.latitude;
        lon = target.longitude;
      } else {
        // Fill the screen at once from the last known place's saved forecast.
        final remembered = _location.rememberedFix;
        if (_forecast == null && remembered != null) {
          try {
            final quick = await _service.fetch(remembered.latitude!, remembered.longitude!, preferCache: true);
            _forecast = quick;
            _place = _location.rememberedPlace;
            _insights = [for (final day in quick.days) _buildInsight(quick, day)];
            _status = ForecastStatus.ready;
            notifyListeners();
          } catch (_) {
            // Nothing saved yet: the live path below fills the screen.
          }
        }
        final loc = await _location.current(forceRefresh: force);
        if (!loc.ok) {
          _locationFailure = loc.failure;
          if (_forecast == null) _status = ForecastStatus.error;
          return;
        }
        lat = loc.latitude!;
        lon = loc.longitude!;
      }
      _locationFailure = null;
      final forecastFuture = _service.fetch(lat, lon);
      final placeFuture = target != null
          ? Future<PlaceInfo?>.value(PlaceInfo(locality: target.name))
          : _location
              .placeFor(lat, lon)
              .timeout(const Duration(seconds: 4), onTimeout: () => _place ?? _location.rememberedPlace);
      final forecast = await forecastFuture;
      _place = await placeFuture;

      _forecast = forecast;
      _insights = [
        for (final day in forecast.days) _buildInsight(forecast, day),
      ];
      if (_selected >= _insights.length) _selected = 0;
      _status = ForecastStatus.ready;
    } catch (error, stack) {
      debugPrint('Forecast load failed: $error\n$stack');
      if (_forecast == null) _status = ForecastStatus.error;
    } finally {
      _busy = false;
      notifyListeners();
      if (_reloadQueued) {
        _reloadQueued = false;
        load();
      }
    }
  }

  DayInsight _buildInsight(Forecast15 forecast, ForecastDay day) {
    final lunar = LunarEngine.day(
      day: day.date,
      utcOffsetSeconds: forecast.utcOffsetSeconds,
      latitude: forecast.latitude,
      longitude: forecast.longitude,
    );
    final tides = forecast.tidesFor(day.date);
    final activity = ActivityEngine.forDay(day: day, lunar: lunar, tides: tides);
    return DayInsight(day: day, lunar: lunar, activity: activity, tides: tides);
  }

  void select(int index) {
    if (index == _selected || index < 0 || index >= _insights.length) return;
    _selected = index;
    notifyListeners();
  }

  bool isToday(DayInsight insight) {
    final f = _forecast;
    return f != null && SpotTime.sameDay(insight.day.date, f.spotNow);
  }
}
