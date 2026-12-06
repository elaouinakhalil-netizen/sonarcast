enum WaterType { saltwater, freshwater }

enum WaterEnvironment {
  // Saltwater
  ocean,
  sea,
  beach,
  coastalCliffs,
  harbor,
  reef,
  offshore,
  // Freshwater
  river,
  stream,
  lake,
  reservoir,
  dam;

  WaterType get waterType => index <= WaterEnvironment.offshore.index ? WaterType.saltwater : WaterType.freshwater;

  static List<WaterEnvironment> forWater(WaterType type) =>
      WaterEnvironment.values.where((e) => e.waterType == type).toList(growable: false);
}

/// Terrain & bottom structure badges.
enum TerrainType {
  /// Rocky / Reefs — snag & tackle-loss warning.
  rocky,

  /// Sandy beach — ideal for surfcasting.
  sandy,

  /// Mountainous / cliffs / highland rivers.
  mountainous,

  /// Muddy / mixed / pier & marina.
  mixed,
}

enum SpotVisibility { private, public }

/// featured = curated list, mine = user pins, discovered = OpenStreetMap near the user,
/// atlas = bundled country database (OpenStreetMap extract, works offline).
enum SpotOrigin { featured, mine, discovered, atlas }

class FishingSpot {
  const FishingSpot({
    required this.id,
    required this.name,
    required this.latitude,
    required this.longitude,
    required this.environment,
    required this.terrain,
    required this.origin,
    this.visibility = SpotVisibility.public,
    this.region,
    this.species = const [],
    this.notes,
    this.createdAt,
    this.nameAr,
  });

  final String id;
  final String name;
  final double latitude;
  final double longitude;
  final WaterEnvironment environment;
  final TerrainType terrain;
  final SpotOrigin origin;
  final SpotVisibility visibility;

  /// Human-readable area, e.g. "Florida Keys, USA".
  final String? region;

  /// Common names of signature species (featured spots).
  final List<String> species;
  final String? notes;
  final DateTime? createdAt;

  /// Arabic name from OpenStreetMap, when one exists.
  final String? nameAr;

  /// Name in the UI language when we have it, else the default name.
  String displayName(String languageCode) => languageCode == 'ar' && (nameAr?.isNotEmpty ?? false) ? nameAr! : name;

  WaterType get waterType => environment.waterType;
  bool get isMine => origin == SpotOrigin.mine;

  FishingSpot copyWith({
    String? name,
    WaterEnvironment? environment,
    TerrainType? terrain,
    SpotVisibility? visibility,
    String? notes,
  }) {
    return FishingSpot(
      id: id,
      name: name ?? this.name,
      latitude: latitude,
      longitude: longitude,
      environment: environment ?? this.environment,
      terrain: terrain ?? this.terrain,
      origin: origin,
      visibility: visibility ?? this.visibility,
      region: region,
      species: species,
      notes: notes ?? this.notes,
      createdAt: createdAt,
      nameAr: nameAr,
    );
  }

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'lat': latitude,
        'lon': longitude,
        'env': environment.name,
        'terrain': terrain.name,
        'origin': origin.name,
        'visibility': visibility.name,
        'region': region,
        'species': species,
        'notes': notes,
        'createdAt': createdAt?.toIso8601String(),
        if (nameAr != null) 'nameAr': nameAr,
      };

  static FishingSpot? fromJson(Map<String, Object?> json) {
    try {
      T byName<T extends Enum>(List<T> values, Object? name, T fallback) =>
          values.firstWhere((v) => v.name == name, orElse: () => fallback);
      return FishingSpot(
        id: json['id'] as String,
        name: json['name'] as String,
        latitude: (json['lat'] as num).toDouble(),
        longitude: (json['lon'] as num).toDouble(),
        environment: byName(WaterEnvironment.values, json['env'], WaterEnvironment.sea),
        terrain: byName(TerrainType.values, json['terrain'], TerrainType.mixed),
        origin: byName(SpotOrigin.values, json['origin'], SpotOrigin.mine),
        visibility: byName(SpotVisibility.values, json['visibility'], SpotVisibility.private),
        region: json['region'] as String?,
        species: (json['species'] as List?)?.whereType<String>().toList() ?? const [],
        notes: json['notes'] as String?,
        createdAt: json['createdAt'] == null ? null : DateTime.tryParse(json['createdAt'] as String),
        nameAr: json['nameAr'] as String?,
      );
    } catch (_) {
      return null;
    }
  }
}
