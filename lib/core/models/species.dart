enum SpeciesWater { saltwater, freshwater, both }

enum BaitKind { natural, lure }

class Bait {
  const Bait({required this.id, required this.kind, required this.name, required this.description, required this.tip});

  final String id;
  final BaitKind kind;
  final String name;
  final String description;
  final String tip;
}

/// Parameters for the vector fish illustration.
class FishShape {
  const FishShape({required this.depth, required this.forkedTail, required this.back, required this.belly});

  /// Body depth relative to length (0.18 = slender pike, 0.42 = deep bream).
  final double depth;
  final bool forkedTail;
  final int back;
  final int belly;
}

class Species {
  const Species({
    required this.id,
    required this.name,
    required this.scientific,
    required this.water,
    required this.regions,
    required this.peakMonths,
    required this.spawnMonths,
    required this.temperate,
    required this.conservation,
    required this.naturalBaits,
    required this.lures,
    required this.rigging,
    required this.castingTip,
    required this.typicalSize,
    required this.shape,
  });

  final String id;
  final String name;
  final String scientific;
  final SpeciesWater water;
  final String regions;

  /// Northern-hemisphere months (1–12).
  final List<int> peakMonths;
  final List<int> spawnMonths;

  /// Temperate species have seasons that flip in the Southern Hemisphere.
  final bool temperate;
  final String conservation;
  final List<String> naturalBaits;
  final List<String> lures;
  final List<String> rigging;
  final String castingTip;
  final String typicalSize;
  final FishShape shape;

  static int _shift(int m) => ((m + 5) % 12) + 1;

  List<int> peakFor({required bool southern}) =>
      southern && temperate ? [for (final m in peakMonths) _shift(m)] : peakMonths;

  List<int> spawnFor({required bool southern}) =>
      southern && temperate ? [for (final m in spawnMonths) _shift(m)] : spawnMonths;

  bool inSeason(int month, {required bool southern}) => peakFor(southern: southern).contains(month);

  bool spawning(int month, {required bool southern}) => spawnFor(southern: southern).contains(month);

  bool matchesWater(SpeciesWater filter) => water == SpeciesWater.both || water == filter;
}
