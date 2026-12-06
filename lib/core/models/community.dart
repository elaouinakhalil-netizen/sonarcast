/// Conditions captured automatically when a catch is logged.
class CatchConditions {
  const CatchConditions({
    this.airTemp,
    this.waterTemp,
    this.windSpeed,
    this.windDirection,
    this.pressure,
    this.pressureTrend,
    this.waveHeight,
    this.tideHeight,
    this.tideRising,
    this.moonPhase,
    this.moonIllumination,
  });

  final double? airTemp;
  final double? waterTemp;
  final double? windSpeed;
  final double? windDirection;
  final double? pressure;
  final double? pressureTrend;
  final double? waveHeight;
  final double? tideHeight;
  final bool? tideRising;

  /// Synodic phase 0–1.
  final double? moonPhase;
  final double? moonIllumination;

  Map<String, Object?> toJson() => {
        'air': airTemp,
        'water': waterTemp,
        'wind': windSpeed,
        'windDir': windDirection,
        'pressure': pressure,
        'pTrend': pressureTrend,
        'wave': waveHeight,
        'tide': tideHeight,
        'tideRising': tideRising,
        'moon': moonPhase,
        'moonIllum': moonIllumination,
      };

  static CatchConditions fromJson(Map<String, Object?>? j) {
    if (j == null) return const CatchConditions();
    double? d(String k) => (j[k] as num?)?.toDouble();
    return CatchConditions(
      airTemp: d('air'),
      waterTemp: d('water'),
      windSpeed: d('wind'),
      windDirection: d('windDir'),
      pressure: d('pressure'),
      pressureTrend: d('pTrend'),
      waveHeight: d('wave'),
      tideHeight: d('tide'),
      tideRising: j['tideRising'] as bool?,
      moonPhase: d('moon'),
      moonIllumination: d('moonIllum'),
    );
  }
}

class CatchPost {
  const CatchPost({
    required this.id,
    required this.authorId,
    required this.authorName,
    required this.createdAt,
    required this.conditions,
    this.photoUrl,
    this.photoPath,
    this.speciesId,
    this.speciesName,
    this.weightKg,
    this.lengthCm,
    this.bait,
    this.tackle,
    this.caption,
    this.spotName,
    this.likeCount = 0,
    this.likedByMe = false,
    this.commentCount = 0,
  });

  final String id;
  final String authorId;
  final String authorName;
  final DateTime createdAt;
  final CatchConditions conditions;

  /// Remote photo (community backend) or local file (device-only mode).
  final String? photoUrl;
  final String? photoPath;
  final String? speciesId;
  final String? speciesName;
  final double? weightKg;
  final double? lengthCm;
  final String? bait;
  final String? tackle;
  final String? caption;

  /// Only a spot name and coarse area are shared — never exact coordinates.
  final String? spotName;
  final int likeCount;
  final bool likedByMe;
  final int commentCount;

  CatchPost copyWith({int? likeCount, bool? likedByMe, int? commentCount}) => CatchPost(
        id: id,
        authorId: authorId,
        authorName: authorName,
        createdAt: createdAt,
        conditions: conditions,
        photoUrl: photoUrl,
        photoPath: photoPath,
        speciesId: speciesId,
        speciesName: speciesName,
        weightKg: weightKg,
        lengthCm: lengthCm,
        bait: bait,
        tackle: tackle,
        caption: caption,
        spotName: spotName,
        likeCount: likeCount ?? this.likeCount,
        likedByMe: likedByMe ?? this.likedByMe,
        commentCount: commentCount ?? this.commentCount,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'author_id': authorId,
        'author_name': authorName,
        'created_at': createdAt.toUtc().toIso8601String(),
        'conditions': conditions.toJson(),
        'photo_url': photoUrl,
        'photo_path': photoPath,
        'species_id': speciesId,
        'species_name': speciesName,
        'weight_kg': weightKg,
        'length_cm': lengthCm,
        'bait': bait,
        'tackle': tackle,
        'caption': caption,
        'spot_name': spotName,
        'like_count': likeCount,
        'liked_by_me': likedByMe,
        'comment_count': commentCount,
      };

  static CatchPost fromJson(Map<String, Object?> j) => CatchPost(
        id: '${j['id']}',
        authorId: '${j['author_id']}',
        authorName: (j['author_name'] as String?) ?? '',
        createdAt: DateTime.tryParse('${j['created_at']}')?.toLocal() ?? DateTime.now(),
        conditions: CatchConditions.fromJson((j['conditions'] as Map?)?.map((k, v) => MapEntry('$k', v))),
        photoUrl: j['photo_url'] as String?,
        photoPath: j['photo_path'] as String?,
        speciesId: j['species_id'] as String?,
        speciesName: j['species_name'] as String?,
        weightKg: (j['weight_kg'] as num?)?.toDouble(),
        lengthCm: (j['length_cm'] as num?)?.toDouble(),
        bait: j['bait'] as String?,
        tackle: j['tackle'] as String?,
        caption: j['caption'] as String?,
        spotName: j['spot_name'] as String?,
        likeCount: (j['like_count'] as num?)?.toInt() ?? 0,
        likedByMe: j['liked_by_me'] == true,
        commentCount: (j['comment_count'] as num?)?.toInt() ?? 0,
      );
}

class CommunityComment {
  const CommunityComment({
    required this.id,
    required this.parentId,
    required this.authorId,
    required this.authorName,
    required this.body,
    required this.createdAt,
  });

  final String id;

  /// A catch id or a forum topic id.
  final String parentId;
  final String authorId;
  final String authorName;
  final String body;
  final DateTime createdAt;

  Map<String, Object?> toJson() => {
        'id': id,
        'parent_id': parentId,
        'author_id': authorId,
        'author_name': authorName,
        'body': body,
        'created_at': createdAt.toUtc().toIso8601String(),
      };

  static CommunityComment fromJson(Map<String, Object?> j) => CommunityComment(
        id: '${j['id']}',
        parentId: '${j['parent_id']}',
        authorId: '${j['author_id']}',
        authorName: (j['author_name'] as String?) ?? '',
        body: (j['body'] as String?) ?? '',
        createdAt: DateTime.tryParse('${j['created_at']}')?.toLocal() ?? DateTime.now(),
      );
}

class ForumTopic {
  const ForumTopic({
    required this.id,
    required this.authorId,
    required this.authorName,
    required this.title,
    required this.body,
    required this.createdAt,
    this.replyCount = 0,
  });

  final String id;
  final String authorId;
  final String authorName;
  final String title;
  final String body;
  final DateTime createdAt;
  final int replyCount;

  ForumTopic copyWith({int? replyCount}) => ForumTopic(
        id: id,
        authorId: authorId,
        authorName: authorName,
        title: title,
        body: body,
        createdAt: createdAt,
        replyCount: replyCount ?? this.replyCount,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'author_id': authorId,
        'author_name': authorName,
        'title': title,
        'body': body,
        'created_at': createdAt.toUtc().toIso8601String(),
        'reply_count': replyCount,
      };

  static ForumTopic fromJson(Map<String, Object?> j) => ForumTopic(
        id: '${j['id']}',
        authorId: '${j['author_id']}',
        authorName: (j['author_name'] as String?) ?? '',
        title: (j['title'] as String?) ?? '',
        body: (j['body'] as String?) ?? '',
        createdAt: DateTime.tryParse('${j['created_at']}')?.toLocal() ?? DateTime.now(),
        replyCount: (j['reply_count'] as num?)?.toInt() ?? 0,
      );
}

/// What the composer produces.
class CatchDraft {
  const CatchDraft({
    required this.conditions,
    this.speciesId,
    this.speciesName,
    this.weightKg,
    this.lengthCm,
    this.bait,
    this.tackle,
    this.caption,
    this.spotName,
  });

  final CatchConditions conditions;
  final String? speciesId;
  final String? speciesName;
  final double? weightKg;
  final double? lengthCm;
  final String? bait;
  final String? tackle;
  final String? caption;
  final String? spotName;
}
