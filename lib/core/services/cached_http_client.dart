import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

/// Header a caller can add to a GET to get any cached copy back at once
/// (even an old one) while a fresh copy is fetched in the background.
const kPreferCacheHeader = 'x-sonarcast-prefer-cache';

/// How one family of data sources is cached.
class _Policy {
  const _Policy({
    required this.fresh,
    required this.maxStale,
    required this.timeout,
    this.attempts = 2,
    this.mirrors = const [],
  });

  /// Served straight from cache, no network, while younger than this.
  final Duration fresh;

  /// Used as a fallback when the network fails, while younger than this.
  final Duration maxStale;
  final Duration timeout;
  final int attempts;

  /// Other hosts serving the same API, tried in order when one fails.
  final List<String> mirrors;
}

class _Entry {
  _Entry(this.status, this.bytes, this.savedAt);

  final int status;
  final Uint8List bytes;
  final DateTime savedAt;

  Duration get age => DateTime.now().difference(savedAt);
}

/// An [http.Client] that makes every data source in the app feel instant:
///
/// * answers from a disk + memory cache while the data is still fresh;
/// * shares one network request between screens asking for the same thing;
/// * retries once, and switches to a mirror for OpenStreetMap (Overpass);
/// * falls back to the last good copy when the phone is offline or a server
///   is slow, so a screen never stays empty.
///
/// Only JSON data APIs are cached (weather, marine, tides, OpenStreetMap,
/// Wikipedia). Supabase, RevenueCat and image downloads pass straight through.
class CachedHttpClient extends http.BaseClient {
  CachedHttpClient._(this._dir, {http.Client? inner}) : _inner = inner ?? http.Client();

  static Future<CachedHttpClient> create({http.Client? inner}) async {
    Directory? dir;
    try {
      final base = await getApplicationSupportDirectory();
      dir = Directory('${base.path}/http_cache');
      if (!dir.existsSync()) dir.createSync(recursive: true);
    } catch (e) {
      debugPrint('HTTP cache: disk unavailable, memory only ($e)');
      dir = null;
    }
    return CachedHttpClient._(dir, inner: inner);
  }

  final Directory? _dir;
  final http.Client _inner;
  final Map<String, _Entry> _memory = {};
  final Map<String, Future<_Entry>> _inFlight = {};
  static const _memoryLimit = 120;

  static const _openMeteo = _Policy(
    fresh: Duration(minutes: 20),
    maxStale: Duration(days: 3),
    timeout: Duration(seconds: 7),
  );
  static const _overpass = _Policy(
    fresh: Duration(days: 7),
    maxStale: Duration(days: 90),
    timeout: Duration(seconds: 18),
    attempts: 1,
    mirrors: ['overpass.kumi.systems', 'overpass.private.coffee'],
  );
  static const _wiki = _Policy(
    fresh: Duration(days: 30),
    maxStale: Duration(days: 365),
    timeout: Duration(seconds: 7),
  );
  static const _tides = _Policy(
    fresh: Duration(hours: 6),
    maxStale: Duration(days: 3),
    timeout: Duration(seconds: 7),
  );

  static _Policy? _policyFor(http.BaseRequest r) {
    if (r.method != 'GET' && r.method != 'POST') return null;
    final host = r.url.host;
    if (host.endsWith('open-meteo.com')) return r.method == 'GET' ? _openMeteo : null;
    if (host.startsWith('overpass')) return _overpass;
    if (host.endsWith('wikipedia.org') || host == 'commons.wikimedia.org') {
      return r.method == 'GET' ? _wiki : null;
    }
    if (host.endsWith('worldtides.info') || host == 'api.stormglass.io') {
      return r.method == 'GET' ? _tides : null;
    }
    return null;
  }

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final policy = _policyFor(request);
    if (policy == null || request is! http.Request) return _inner.send(request);

    final preferCache = request.headers.remove(kPreferCacheHeader) != null;
    final body = request.method == 'POST' ? request.bodyBytes : Uint8List(0);
    final key = _key('${request.method} ${request.url}', body);

    final cached = await _read(key);
    if (cached != null && cached.age < policy.fresh) return _respond(request, cached, fromCache: true);
    if (preferCache && cached != null && cached.age < policy.maxStale) {
      unawaited(_fetch(key, request, body, policy).then((_) {}, onError: (_) {}));
      return _respond(request, cached, fromCache: true);
    }

    try {
      final fresh = await _fetch(key, request, body, policy);
      if (fresh.status != 200 && cached != null && cached.age < policy.maxStale) {
        return _respond(request, cached, fromCache: true);
      }
      return _respond(request, fresh);
    } catch (e) {
      if (cached != null && cached.age < policy.maxStale) {
        debugPrint('HTTP cache: offline fallback for ${request.url.host}');
        return _respond(request, cached, fromCache: true);
      }
      rethrow;
    }
  }

  Future<_Entry> _fetch(String key, http.Request original, Uint8List body, _Policy policy) {
    return _inFlight[key] ??= _network(key, original, body, policy).whenComplete(() => _inFlight.remove(key));
  }

  Future<_Entry> _network(String key, http.Request original, Uint8List body, _Policy policy) async {
    final hosts = [original.url.host, ...policy.mirrors.where((m) => m != original.url.host)];
    Object? lastError;
    _Entry? lastBad;
    for (final host in hosts) {
      for (var attempt = 0; attempt < policy.attempts; attempt++) {
        try {
          final req = http.Request(original.method, original.url.replace(host: host))
            ..headers.addAll(original.headers)
            ..followRedirects = original.followRedirects;
          if (body.isNotEmpty) req.bodyBytes = body;
          final streamed = await _inner.send(req).timeout(policy.timeout);
          final bytes = await streamed.stream.toBytes().timeout(policy.timeout);
          final entry = _Entry(streamed.statusCode, bytes, DateTime.now());
          if (streamed.statusCode == 200) {
            _write(key, entry);
            return entry;
          }
          lastBad = entry;
          // 4xx will not get better by retrying the same server.
          if (streamed.statusCode >= 400 && streamed.statusCode < 500 && streamed.statusCode != 429) break;
        } catch (e) {
          lastError = e;
        }
        if (attempt + 1 < policy.attempts) await Future<void>.delayed(const Duration(milliseconds: 400));
      }
    }
    if (lastBad != null) return lastBad;
    throw lastError ?? const SocketException('No response');
  }

  http.StreamedResponse _respond(http.BaseRequest request, _Entry entry, {bool fromCache = false}) {
    return http.StreamedResponse(
      Stream<List<int>>.value(entry.bytes),
      entry.status,
      contentLength: entry.bytes.length,
      request: request,
      headers: {
        'content-type': 'application/json; charset=utf-8',
        if (fromCache) 'x-sonarcast-cache': 'hit',
      },
    );
  }

  Future<_Entry?> _read(String key) async {
    final mem = _memory[key];
    if (mem != null) return mem;
    final dir = _dir;
    if (dir == null) return null;
    try {
      final f = File('${dir.path}/$key');
      if (!await f.exists()) return null;
      final entry = _Entry(200, await f.readAsBytes(), await f.lastModified());
      _remember(key, entry);
      return entry;
    } catch (_) {
      return null;
    }
  }

  void _write(String key, _Entry entry) {
    _remember(key, entry);
    final dir = _dir;
    if (dir == null) return;
    File('${dir.path}/$key').writeAsBytes(entry.bytes, flush: false).then((_) {}, onError: (_) {});
  }

  void _remember(String key, _Entry entry) {
    _memory.remove(key);
    _memory[key] = entry;
    if (_memory.length > _memoryLimit) _memory.remove(_memory.keys.first);
  }

  /// Stable 64-bit FNV-1a hash of the request, as a file name.
  static String _key(String head, Uint8List body) {
    var h = -3750763034362895579; // 0xcbf29ce484222325 as a signed 64-bit int
    const prime = 0x100000001b3;
    for (final b in utf8.encode(head)) {
      h = (h ^ b) * prime;
    }
    for (final b in body) {
      h = (h ^ b) * prime;
    }
    return 'c_${(h & 0x7fffffffffffffff).toRadixString(16)}_${(h >>> 63)}';
  }

  /// Removes cached files older than [age] (called once at start-up).
  Future<void> prune({Duration age = const Duration(days: 120)}) async {
    final dir = _dir;
    if (dir == null) return;
    try {
      await for (final e in dir.list()) {
        if (e is File && DateTime.now().difference(await e.lastModified()) > age) await e.delete();
      }
    } catch (_) {}
  }

  @override
  void close() => _inner.close();
}
