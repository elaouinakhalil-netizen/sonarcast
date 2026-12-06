import 'package:flutter/foundation.dart';

import '../../core/data/encyclopedia_data.dart';
import '../../core/models/species.dart';
import '../../core/services/location_service.dart';

enum LibraryWater { all, saltwater, freshwater }

class LibraryController extends ChangeNotifier {
  LibraryController({required LocationService locationService}) : _location = locationService;

  final LocationService _location;

  String _query = '';
  LibraryWater _water = LibraryWater.all;
  bool _inSeasonOnly = false;
  bool _southern = false;
  bool _hemisphereChecked = false;

  String get query => _query;
  LibraryWater get water => _water;
  bool get inSeasonOnly => _inSeasonOnly;

  /// True when the user is south of the equator (seasons flipped).
  bool get southern => _southern;
  int get month => DateTime.now().month;

  Future<void> ensureHemisphere() async {
    if (_hemisphereChecked) return;
    _hemisphereChecked = true;
    final loc = await _location.current();
    if (loc.ok && loc.latitude! < 0) {
      _southern = true;
      notifyListeners();
    }
  }

  void setQuery(String q) {
    _query = q.trim().toLowerCase();
    notifyListeners();
  }

  void setWater(LibraryWater w) {
    _water = w;
    notifyListeners();
  }

  void toggleInSeason() {
    _inSeasonOnly = !_inSeasonOnly;
    notifyListeners();
  }

  List<Species> get species {
    return speciesLibrary.where((s) {
      final byWater = switch (_water) {
        LibraryWater.all => true,
        LibraryWater.saltwater => s.matchesWater(SpeciesWater.saltwater),
        LibraryWater.freshwater => s.matchesWater(SpeciesWater.freshwater),
      };
      final byQuery = _query.isEmpty ||
          s.name.toLowerCase().contains(_query) ||
          s.scientific.toLowerCase().contains(_query) ||
          s.regions.toLowerCase().contains(_query);
      final bySeason = !_inSeasonOnly || s.inSeason(month, southern: _southern);
      return byWater && byQuery && bySeason;
    }).toList(growable: false);
  }

  List<Bait> baits(BaitKind kind) => baitLibrary.where((b) => b.kind == kind).toList(growable: false);

  static Bait? baitById(String id) {
    for (final b in baitLibrary) {
      if (b.id == id) return b;
    }
    return null;
  }

  static Species? speciesById(String id) {
    for (final s in speciesLibrary) {
      if (s.id == id) return s;
    }
    return null;
  }

  /// Species that use a given bait, for the bait detail sheet.
  static List<Species> speciesForBait(String baitId) => speciesLibrary
      .where((s) => s.naturalBaits.contains(baitId) || s.lures.contains(baitId))
      .toList(growable: false);
}
