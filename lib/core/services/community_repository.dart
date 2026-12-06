import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/community.dart';

/// Backend-agnostic community API.
abstract class CommunityRepository {
  /// True when posts are shared with other anglers (cloud backend).
  bool get isShared;

  Future<String> currentUserId();

  Future<List<CatchPost>> catches();
  Future<CatchPost> addCatch(CatchDraft draft, {required String authorName, Uint8List? photo});
  Future<void> deleteCatch(String id);
  Future<void> setLike(String catchId, {required bool liked});

  Future<List<CommunityComment>> comments(String parentId);
  Future<CommunityComment> addComment(String parentId, String body, {required String authorName});

  Future<List<ForumTopic>> topics();
  Future<ForumTopic> addTopic(String title, String body, {required String authorName});
  Future<void> deleteTopic(String id);

  Future<void> report({required String targetId, required String kind, String? reason});

  /// Permanently deletes the user's account and everything they posted
  /// (required by the App Store and Google Play when accounts exist).
  Future<void> deleteAccount();
}

/// Supabase backend. Enabled with:
///   --dart-define=SUPABASE_URL=https://xxxx.supabase.co
///   --dart-define=SUPABASE_ANON_KEY=eyJ...
/// Schema: supabase/schema.sql
class SupabaseCommunityRepository implements CommunityRepository {
  SupabaseCommunityRepository(this._client);

  static const url = String.fromEnvironment('SUPABASE_URL');
  static const anonKey = String.fromEnvironment('SUPABASE_ANON_KEY');
  static bool get isConfigured => url.isNotEmpty && anonKey.isNotEmpty;

  final SupabaseClient _client;

  @override
  bool get isShared => true;

  @override
  Future<String> currentUserId() async {
    final user = _client.auth.currentUser ?? (await _client.auth.signInAnonymously()).user;
    if (user == null) throw StateError('Sign-in failed');
    return user.id;
  }

  List<Map<String, Object?>> _rows(Object? data) =>
      (data as List).map((e) => (e as Map).map((k, v) => MapEntry('$k', v))).toList();

  @override
  Future<List<CatchPost>> catches() async {
    await currentUserId();
    final data = await _client.from('catches_feed').select().order('created_at', ascending: false).limit(100);
    return _rows(data).map(CatchPost.fromJson).toList();
  }

  @override
  Future<CatchPost> addCatch(CatchDraft draft, {required String authorName, Uint8List? photo}) async {
    final uid = await currentUserId();
    String? photoUrl;
    if (photo != null) {
      final path = '$uid/${DateTime.now().millisecondsSinceEpoch}.jpg';
      await _client.storage.from('catch-photos').uploadBinary(
            path,
            photo,
            fileOptions: const FileOptions(contentType: 'image/jpeg'),
          );
      photoUrl = _client.storage.from('catch-photos').getPublicUrl(path);
    }
    final row = await _client
        .from('catches')
        .insert({
          'author_id': uid,
          'author_name': authorName,
          'photo_url': photoUrl,
          'species_id': draft.speciesId,
          'species_name': draft.speciesName,
          'weight_kg': draft.weightKg,
          'length_cm': draft.lengthCm,
          'bait': draft.bait,
          'tackle': draft.tackle,
          'caption': draft.caption,
          'spot_name': draft.spotName,
          'conditions': draft.conditions.toJson(),
        })
        .select()
        .single();
    return CatchPost.fromJson(row.map((k, v) => MapEntry(k, v)));
  }

  @override
  Future<void> deleteCatch(String id) async {
    await _client.from('catches').delete().eq('id', id);
  }

  @override
  Future<void> setLike(String catchId, {required bool liked}) async {
    final uid = await currentUserId();
    if (liked) {
      await _client.from('likes').upsert({'catch_id': catchId, 'user_id': uid});
    } else {
      await _client.from('likes').delete().eq('catch_id', catchId).eq('user_id', uid);
    }
  }

  @override
  Future<List<CommunityComment>> comments(String parentId) async {
    final data = await _client.from('comments').select().eq('parent_id', parentId).order('created_at');
    return _rows(data).map(CommunityComment.fromJson).toList();
  }

  @override
  Future<CommunityComment> addComment(String parentId, String body, {required String authorName}) async {
    final uid = await currentUserId();
    final row = await _client
        .from('comments')
        .insert({'parent_id': parentId, 'author_id': uid, 'author_name': authorName, 'body': body})
        .select()
        .single();
    return CommunityComment.fromJson(row.map((k, v) => MapEntry(k, v)));
  }

  @override
  Future<List<ForumTopic>> topics() async {
    await currentUserId();
    final data = await _client.from('topics_feed').select().order('created_at', ascending: false).limit(100);
    return _rows(data).map(ForumTopic.fromJson).toList();
  }

  @override
  Future<ForumTopic> addTopic(String title, String body, {required String authorName}) async {
    final uid = await currentUserId();
    final row = await _client
        .from('topics')
        .insert({'author_id': uid, 'author_name': authorName, 'title': title, 'body': body})
        .select()
        .single();
    return ForumTopic.fromJson(row.map((k, v) => MapEntry(k, v)));
  }

  @override
  Future<void> deleteTopic(String id) async {
    await _client.from('topics').delete().eq('id', id);
  }

  @override
  Future<void> report({required String targetId, required String kind, String? reason}) async {
    final uid = await currentUserId();
    await _client.from('reports').insert({'reporter_id': uid, 'target_id': targetId, 'kind': kind, 'reason': reason});
  }

  @override
  Future<void> deleteAccount() async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) return;
    // 1. Photos in storage (the SQL function can't remove the files themselves).
    try {
      final bucket = _client.storage.from('catch-photos');
      final files = await bucket.list(path: uid);
      if (files.isNotEmpty) await bucket.remove([for (final f in files) '$uid/${f.name}']);
    } catch (_) {/* nothing uploaded */}
    // 2. Auth user → posts, comments, likes, topics and reports cascade.
    await _client.rpc('delete_my_account');
    await _client.auth.signOut();
  }
}

/// Device-only mode used until a backend is configured: everything works,
/// but posts are visible on this phone only.
class LocalCommunityRepository implements CommunityRepository {
  LocalCommunityRepository(this._prefs);

  static const _kCatches = 'community.catches.v1';
  static const _kComments = 'community.comments.v1';
  static const _kTopics = 'community.topics.v1';
  static const _kUser = 'community.local_user';
  final SharedPreferences _prefs;

  @override
  bool get isShared => false;

  @override
  Future<String> currentUserId() async {
    var id = _prefs.getString(_kUser);
    if (id == null) {
      id = 'local_${DateTime.now().microsecondsSinceEpoch}';
      await _prefs.setString(_kUser, id);
    }
    return id;
  }

  List<Map<String, Object?>> _read(String key) {
    final raw = _prefs.getString(key);
    if (raw == null) return [];
    try {
      return (jsonDecode(raw) as List).whereType<Map>().map((m) => m.map((k, v) => MapEntry('$k', v))).toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> _write(String key, List<Map<String, Object?>> rows) => _prefs.setString(key, jsonEncode(rows));

  String _newId() => '${DateTime.now().microsecondsSinceEpoch}';

  @override
  Future<List<CatchPost>> catches() async {
    final comments = _read(_kComments);
    return _read(_kCatches).map((j) {
      final post = CatchPost.fromJson(j);
      return post.copyWith(commentCount: comments.where((c) => c['parent_id'] == post.id).length);
    }).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  @override
  Future<CatchPost> addCatch(CatchDraft draft, {required String authorName, Uint8List? photo}) async {
    final uid = await currentUserId();
    final id = _newId();
    String? photoPath;
    if (photo != null) {
      final dir = await getApplicationDocumentsDirectory();
      final folder = Directory('${dir.path}/catches');
      if (!folder.existsSync()) folder.createSync(recursive: true);
      final file = File('${folder.path}/$id.jpg');
      await file.writeAsBytes(photo);
      photoPath = file.path;
    }
    final post = CatchPost(
      id: id,
      authorId: uid,
      authorName: authorName,
      createdAt: DateTime.now(),
      conditions: draft.conditions,
      photoPath: photoPath,
      speciesId: draft.speciesId,
      speciesName: draft.speciesName,
      weightKg: draft.weightKg,
      lengthCm: draft.lengthCm,
      bait: draft.bait,
      tackle: draft.tackle,
      caption: draft.caption,
      spotName: draft.spotName,
    );
    final rows = _read(_kCatches)..add(post.toJson());
    await _write(_kCatches, rows);
    return post;
  }

  @override
  Future<void> deleteCatch(String id) async {
    final rows = _read(_kCatches);
    for (final r in rows.where((r) => r['id'] == id)) {
      final path = r['photo_path'] as String?;
      if (path != null) {
        final f = File(path);
        if (f.existsSync()) f.deleteSync();
      }
    }
    await _write(_kCatches, rows.where((r) => r['id'] != id).toList());
  }

  @override
  Future<void> setLike(String catchId, {required bool liked}) async {
    final rows = _read(_kCatches);
    for (final r in rows) {
      if (r['id'] == catchId) {
        final count = (r['like_count'] as num?)?.toInt() ?? 0;
        final was = r['liked_by_me'] == true;
        if (was != liked) {
          r['liked_by_me'] = liked;
          r['like_count'] = count + (liked ? 1 : -1);
        }
      }
    }
    await _write(_kCatches, rows);
  }

  @override
  Future<List<CommunityComment>> comments(String parentId) async =>
      _read(_kComments).where((c) => c['parent_id'] == parentId).map(CommunityComment.fromJson).toList()
        ..sort((a, b) => a.createdAt.compareTo(b.createdAt));

  @override
  Future<CommunityComment> addComment(String parentId, String body, {required String authorName}) async {
    final c = CommunityComment(
      id: _newId(),
      parentId: parentId,
      authorId: await currentUserId(),
      authorName: authorName,
      body: body,
      createdAt: DateTime.now(),
    );
    await _write(_kComments, _read(_kComments)..add(c.toJson()));
    return c;
  }

  @override
  Future<List<ForumTopic>> topics() async {
    final comments = _read(_kComments);
    return _read(_kTopics).map((j) {
      final t = ForumTopic.fromJson(j);
      return t.copyWith(replyCount: comments.where((c) => c['parent_id'] == t.id).length);
    }).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  @override
  Future<ForumTopic> addTopic(String title, String body, {required String authorName}) async {
    final t = ForumTopic(
      id: _newId(),
      authorId: await currentUserId(),
      authorName: authorName,
      title: title,
      body: body,
      createdAt: DateTime.now(),
    );
    await _write(_kTopics, _read(_kTopics)..add(t.toJson()));
    return t;
  }

  @override
  Future<void> deleteTopic(String id) async {
    await _write(_kTopics, _read(_kTopics).where((r) => r['id'] != id).toList());
  }

  @override
  Future<void> report({required String targetId, required String kind, String? reason}) async {
    // Nothing to moderate locally; content is only on this device.
  }

  @override
  Future<void> deleteAccount() async {
    for (final k in [_kCatches, _kComments, _kTopics, _kUser]) {
      await _prefs.remove(k);
    }
  }
}
