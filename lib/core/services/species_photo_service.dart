import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/species.dart';

/// A real, freely licensed photo of a species with its credit line.
class SpeciesPhoto {
  const SpeciesPhoto({
    required this.imageUrl,
    this.author,
    this.license,
    this.filePageUrl,
    this.extract,
    this.articleUrl,
  });

  final String imageUrl;
  final String? author;
  final String? license;

  /// Wikimedia Commons file page (shows full author & license details).
  final String? filePageUrl;

  /// Short Wikipedia description, in the user's language when available.
  final String? extract;
  final String? articleUrl;

  Map<String, Object?> toJson() => {
        'img': imageUrl,
        'author': author,
        'license': license,
        'file': filePageUrl,
        'extract': extract,
        'article': articleUrl,
      };

  static SpeciesPhoto? fromJson(Map<String, Object?> j) {
    final img = j['img'] as String?;
    if (img == null) return null;
    return SpeciesPhoto(
      imageUrl: img,
      author: j['author'] as String?,
      license: j['license'] as String?,
      filePageUrl: j['file'] as String?,
      extract: j['extract'] as String?,
      articleUrl: j['article'] as String?,
    );
  }
}

/// Fetches real species photos from Wikimedia Commons via the Wikipedia
/// summary API, keeps the author and licence for attribution, and caches the
/// result for 30 days. Only Commons (free-licence) images are accepted.
/// To ship your own photos instead, add `assets/images/species/<id>.jpg`.
class SpeciesPhotoService {
  SpeciesPhotoService(this._prefs, {http.Client? client}) : _client = client ?? http.Client();

  static const userAgent = 'SonarCast/1.0 (fishing app; Flutter)';
  static const _ttl = Duration(days: 30);
  static const _timeout = Duration(seconds: 15);

  final SharedPreferences _prefs;
  final http.Client _client;
  final Map<String, SpeciesPhoto?> _memory = {};
  final Map<String, Future<SpeciesPhoto?>> _inFlight = {};

  final Map<String, SpeciesPhoto> _bundled = {};

  /// Reads the credits of the photos bundled with the app (written at build
  /// time by tools/bundle_species_photos.py). Missing file: nothing bundled.
  Future<void> loadBundled() async {
    try {
      final raw = await rootBundle.loadString('assets/data/species_credits.json');
      final map = jsonDecode(raw) as Map<String, dynamic>;
      map.forEach((id, v) {
        if (v is! Map) return;
        _bundled[id] = SpeciesPhoto(
          imageUrl: 'asset:$id',
          author: v['author'] as String?,
          license: v['license'] as String?,
          filePageUrl: v['file'] as String?,
        );
      });
    } catch (_) {
      // No bundled photos in this build.
    }
  }

  /// Credit of the bundled photo of [speciesId], if the app ships one.
  SpeciesPhoto? bundledCredit(String speciesId) => _bundled[speciesId];

  /// The photo if it is already known (memory), for an instant first frame.
  SpeciesPhoto? cached(Species species, String language) => _memory['${species.id}.$language'];

  Future<SpeciesPhoto?> photoFor(Species species, String language) {
    final key = '${species.id}.$language';
    if (_memory.containsKey(key)) return Future.value(_memory[key]);
    return _inFlight[key] ??= _load(species, language, key).whenComplete(() => _inFlight.remove(key));
  }

  Future<SpeciesPhoto?> _load(Species species, String language, String key) async {
    final prefKey = 'species_photo.v1.$key';
    final cached = _prefs.getString(prefKey);
    if (cached != null) {
      try {
        final j = (jsonDecode(cached) as Map).map((k, v) => MapEntry('$k', v));
        final saved = DateTime.tryParse('${j['at']}');
        if (saved != null && DateTime.now().difference(saved) < _ttl) {
          final photo = SpeciesPhoto.fromJson((j['photo'] as Map).map((k, v) => MapEntry('$k', v)));
          _memory[key] = photo;
          return photo;
        }
      } catch (_) {
        // Refetch below.
      }
    }

    try {
      final title = Uri.encodeComponent(species.scientific.replaceAll(' ', '_'));
      final en = await _json(Uri.parse('https://en.wikipedia.org/api/rest_v1/page/summary/$title'));
      if (en == null) return null; // try again next time instead of giving up for the session

      final original = _str(en, ['originalimage', 'source']) ?? _str(en, ['thumbnail', 'source']);
      if (original == null || !original.contains('/wikipedia/commons/')) {
        return _remember(key, prefKey, null);
      }

      var extract = en['extract'] as String?;
      var article = _str(en, ['content_urls', 'mobile', 'page']) ?? _str(en, ['content_urls', 'desktop', 'page']);
      if (language != 'en') {
        final local = await _json(Uri.parse('https://$language.wikipedia.org/api/rest_v1/page/summary/$title'));
        final localExtract = local?['extract'] as String?;
        if (localExtract != null && localExtract.trim().isNotEmpty) {
          extract = localExtract;
          article = _str(local!, ['content_urls', 'mobile', 'page']) ?? article;
        }
      }

      // Commons metadata: author, licence and a 900 px rendition.
      final fileName = Uri.decodeComponent(_commonsFileName(original));
      final meta = await _json(Uri.https('commons.wikimedia.org', '/w/api.php', {
        'action': 'query',
        'titles': 'File:$fileName',
        'prop': 'imageinfo',
        'iiprop': 'url|extmetadata',
        'iiurlwidth': '480',
        'format': 'json',
      }));
      String imageUrl = original;
      String? author;
      String? license;
      String? filePage;
      final pages = (meta?['query'] as Map?)?['pages'];
      if (pages is Map && pages.isNotEmpty) {
        final info = ((pages.values.first as Map)['imageinfo'] as List?)?.firstOrNull;
        if (info is Map) {
          imageUrl = (info['thumburl'] as String?) ?? original;
          filePage = info['descriptionurl'] as String?;
          final ext = info['extmetadata'];
          if (ext is Map) {
            author = _plain((ext['Artist'] as Map?)?['value'] as String?);
            license = (ext['LicenseShortName'] as Map?)?['value'] as String?;
          }
        }
      }

      return _remember(
        key,
        prefKey,
        SpeciesPhoto(
          imageUrl: imageUrl,
          author: author,
          license: license,
          filePageUrl: filePage,
          extract: extract,
          articleUrl: article,
        ),
      );
    } catch (_) {
      // Offline or API error: fall back to the vector illustration, retry later.
      return null;
    }
  }

  SpeciesPhoto? _remember(String key, String prefKey, SpeciesPhoto? photo) {
    _memory[key] = photo;
    if (photo != null) {
      _prefs.setString(prefKey, jsonEncode({'at': DateTime.now().toIso8601String(), 'photo': photo.toJson()}));
    }
    return photo;
  }

  Future<Map<String, dynamic>?> _json(Uri uri) async {
    final res = await _client.get(uri, headers: {'User-Agent': userAgent, 'Api-User-Agent': userAgent}).timeout(_timeout);
    if (res.statusCode != 200) return null;
    final decoded = jsonDecode(utf8.decode(res.bodyBytes));
    return decoded is Map<String, dynamic> ? decoded : null;
  }

  static String? _str(Map<String, dynamic> j, List<String> path) {
    Object? cur = j;
    for (final p in path) {
      if (cur is! Map) return null;
      cur = cur[p];
    }
    return cur is String ? cur : null;
  }

  /// `…/commons/a/ab/Name.jpg` or `…/commons/thumb/a/ab/Name.jpg/320px-Name.jpg` → `Name.jpg`.
  static String _commonsFileName(String url) {
    final segments = Uri.parse(url).pathSegments;
    final thumb = segments.indexOf('thumb');
    if (thumb >= 0 && segments.length > thumb + 3) return segments[thumb + 3];
    return segments.last;
  }

  /// Strips HTML from Commons "Artist" values.
  static String? _plain(String? html) {
    if (html == null) return null;
    final text = html
        .replaceAll(RegExp(r'<[^>]*>'), ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return text.isEmpty ? null : text;
  }
}
