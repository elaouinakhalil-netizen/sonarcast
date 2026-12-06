import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/localization/app_localizations.dart';

enum GearCategory { tackle, bait, safety, clothing, other }

/// Built-in checklist items (labels are localized).
enum GearPreset {
  rods(GearCategory.tackle, P.itemRods),
  reels(GearCategory.tackle, P.itemReels),
  leaders(GearCategory.tackle, P.itemLeaders),
  sinkers(GearCategory.tackle, P.itemSinkers),
  landingNet(GearCategory.tackle, P.itemLandingNet),
  pliers(GearCategory.tackle, P.itemPliers),
  knife(GearCategory.tackle, P.itemKnife),
  baits(GearCategory.bait, P.itemBaits),
  lures(GearCategory.bait, P.itemLures),
  elastic(GearCategory.bait, P.itemElastic),
  headlamp(GearCategory.safety, P.itemHeadlamp),
  firstAid(GearCategory.safety, P.itemFirstAid),
  phone(GearCategory.safety, P.itemPhone),
  lifeJacket(GearCategory.safety, P.itemLifeJacket),
  spikes(GearCategory.safety, P.itemSpikes),
  water(GearCategory.clothing, P.itemWater),
  sunscreen(GearCategory.clothing, P.itemSunscreen),
  sunglasses(GearCategory.clothing, P.itemSunglasses),
  uvShirt(GearCategory.clothing, P.itemUvShirt),
  thermal(GearCategory.clothing, P.itemThermal),
  windproof(GearCategory.clothing, P.itemWindproof),
  rainGear(GearCategory.clothing, P.itemRainGear),
  license(GearCategory.other, P.itemLicense),
  cooler(GearCategory.other, P.itemCooler);

  const GearPreset(this.category, this.label);

  final GearCategory category;
  final P label;
}

/// Items present in a fresh checklist (the rest are added by trip briefings).
const defaultPresets = [
  GearPreset.rods,
  GearPreset.reels,
  GearPreset.landingNet,
  GearPreset.baits,
  GearPreset.elastic,
  GearPreset.lures,
  GearPreset.pliers,
  GearPreset.headlamp,
  GearPreset.firstAid,
  GearPreset.leaders,
  GearPreset.water,
  GearPreset.license,
];

class GearItem {
  const GearItem({required this.id, this.preset, this.custom, required this.category, this.checked = false, this.suggested = false});

  final String id;
  final GearPreset? preset;
  final String? custom;
  final GearCategory category;
  final bool checked;

  /// Added by a trip briefing.
  final bool suggested;

  String label(AppLocalizations l) => preset != null ? l.t(preset!.label) : (custom ?? '');

  GearItem copyWith({bool? checked, bool? suggested}) => GearItem(
        id: id,
        preset: preset,
        custom: custom,
        category: category,
        checked: checked ?? this.checked,
        suggested: suggested ?? this.suggested,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'preset': preset?.name,
        'custom': custom,
        'cat': category.name,
        'checked': checked,
        'suggested': suggested,
      };

  static GearItem? fromJson(Map<String, Object?> j) {
    try {
      final presetName = j['preset'] as String?;
      final preset = presetName == null ? null : GearPreset.values.firstWhere((p) => p.name == presetName);
      return GearItem(
        id: j['id'] as String,
        preset: preset,
        custom: j['custom'] as String?,
        category: GearCategory.values.firstWhere((c) => c.name == j['cat'], orElse: () => GearCategory.other),
        checked: j['checked'] == true,
        suggested: j['suggested'] == true,
      );
    } catch (_) {
      return null;
    }
  }
}

/// Interactive pre-trip checklist, persisted on the device.
class GearController extends ChangeNotifier {
  GearController(this._prefs) {
    _load();
  }

  static const _key = 'gear.items.v1';
  final SharedPreferences _prefs;
  List<GearItem> _items = const [];

  List<GearItem> get items => _items;
  int get packedCount => _items.where((i) => i.checked).length;

  Map<GearCategory, List<GearItem>> get grouped {
    final map = <GearCategory, List<GearItem>>{};
    for (final c in GearCategory.values) {
      final list = _items.where((i) => i.category == c).toList();
      if (list.isNotEmpty) map[c] = list;
    }
    return map;
  }

  void _load() {
    final raw = _prefs.getString(_key);
    if (raw != null) {
      try {
        final list = (jsonDecode(raw) as List)
            .whereType<Map>()
            .map((m) => GearItem.fromJson(m.map((k, v) => MapEntry('$k', v))))
            .whereType<GearItem>()
            .toList();
        if (list.isNotEmpty) {
          _items = list;
          return;
        }
      } catch (_) {
        // Fall back to defaults.
      }
    }
    _items = [for (final p in defaultPresets) GearItem(id: p.name, preset: p, category: p.category)];
  }

  Future<void> _save() => _prefs.setString(_key, jsonEncode([for (final i in _items) i.toJson()]));

  void toggle(String id) {
    _items = [for (final i in _items) i.id == id ? i.copyWith(checked: !i.checked) : i];
    notifyListeners();
    _save();
  }

  void addCustom(String label, GearCategory category) {
    final text = label.trim();
    if (text.isEmpty) return;
    _items = [..._items, GearItem(id: 'c_${DateTime.now().microsecondsSinceEpoch}', custom: text, category: category)];
    notifyListeners();
    _save();
  }

  void remove(String id) {
    _items = _items.where((i) => i.id != id).toList();
    notifyListeners();
    _save();
  }

  void uncheckAll() {
    _items = [for (final i in _items) i.copyWith(checked: false)];
    notifyListeners();
    _save();
  }

  void restoreDefaults() {
    _items = [for (final p in defaultPresets) GearItem(id: p.name, preset: p, category: p.category)];
    notifyListeners();
    _save();
  }

  /// Adds trip-specific items (flagged as suggested). Returns how many were new.
  int addSuggested(Iterable<GearPreset> presets) {
    var added = 0;
    final next = List<GearItem>.of(_items);
    for (final p in presets) {
      final idx = next.indexWhere((i) => i.preset == p);
      if (idx >= 0) {
        next[idx] = next[idx].copyWith(suggested: true);
      } else {
        next.add(GearItem(id: p.name, preset: p, category: p.category, suggested: true));
        added++;
      }
    }
    _items = next;
    notifyListeners();
    _save();
    return added;
  }
}
