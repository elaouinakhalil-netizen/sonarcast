import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/fishing_spot.dart';

/// Persists the user's own dropped pins on the device.
///
/// Public pins carry `visibility: public`; the community backend that
/// publishes them to other anglers plugs in behind [SpotStore] with the
/// community feed and accounts.
class SpotStore {
  SpotStore(this._prefs);

  static const _key = 'spots.mine.v1';
  final SharedPreferences _prefs;

  List<FishingSpot> load() {
    final raw = _prefs.getString(_key);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map((m) => FishingSpot.fromJson(m.map((k, v) => MapEntry('$k', v))))
          .whereType<FishingSpot>()
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> save(List<FishingSpot> spots) =>
      _prefs.setString(_key, jsonEncode([for (final s in spots) s.toJson()]));

  // ---- Saved spots: featured / atlas / discovered spots the user bookmarked ----
  // A full copy is kept so a saved spot stays even offline or if it leaves the atlas.
  static const _savedKey = 'spots.saved.v1';

  List<FishingSpot> loadSaved() {
    final raw = _prefs.getString(_savedKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map((m) => FishingSpot.fromJson(m.map((k, v) => MapEntry('$k', v))))
          .whereType<FishingSpot>()
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> saveSaved(List<FishingSpot> spots) =>
      _prefs.setString(_savedKey, jsonEncode([for (final s in spots) s.toJson()]));
}
