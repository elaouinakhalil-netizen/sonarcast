import 'package:flutter/foundation.dart';

import '../../core/engine/lunar_engine.dart';
import '../../core/services/location_service.dart';
import '../../core/utils/spot_time.dart';

/// Lunar cycle tracker: today's moon plus a 30-day calendar.
/// Phases are computed offline; rise/set times need the GPS position.
class LunarController extends ChangeNotifier {
  LunarController({required LocationService locationService}) : _location = locationService {
    _compute();
  }

  final LocationService _location;

  double? _lat;
  double? _lon;
  bool _loaded = false;
  bool _busy = false;
  List<LunarDay> _days = const [];
  DateTime? _nextFull;
  DateTime? _nextNew;
  MoonIllumination _now = LunarEngine.illumination(DateTime.now().toUtc());

  /// Moon times are shown in the phone's time zone (the angler is at the spot).
  int get utcOffsetSeconds => DateTime.now().timeZoneOffset.inSeconds;

  List<LunarDay> get days => _days;
  LunarDay? get today => _days.isEmpty ? null : _days.first;
  DateTime? get nextFull => _nextFull;
  DateTime? get nextNew => _nextNew;
  MoonIllumination get now => _now;
  bool get hasPosition => _lat != null && _lon != null;
  bool get isBusy => _busy;

  Future<void> ensureLoaded() async {
    if (_loaded || _busy) return;
    _busy = true;
    notifyListeners();
    try {
      final loc = await _location.current();
      if (loc.ok) {
        _lat = loc.latitude;
        _lon = loc.longitude;
      }
      _compute();
      _loaded = hasPosition;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  void _compute() {
    final offset = utcOffsetSeconds;
    final nowUtc = DateTime.now().toUtc();
    final today = SpotTime.dayOf(SpotTime.fromUtc(nowUtc, offset));
    _now = LunarEngine.illumination(nowUtc);
    _days = List.unmodifiable([
      for (var i = 0; i < 30; i++)
        LunarEngine.day(
          day: today.add(Duration(days: i)),
          utcOffsetSeconds: offset,
          latitude: _lat,
          longitude: _lon,
        ),
    ]);
    _nextFull = SpotTime.fromUtc(LunarEngine.nextPhase(nowUtc, 0.5), offset);
    _nextNew = SpotTime.fromUtc(LunarEngine.nextPhase(nowUtc, 0), offset);
  }
}
