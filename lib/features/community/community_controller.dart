import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/models/community.dart';
import '../../core/services/community_repository.dart';

class CommunityController extends ChangeNotifier {
  CommunityController({required CommunityRepository repository, required SharedPreferences prefs})
      : _repo = repository,
        _prefs = prefs {
    _displayName = prefs.getString(_kName) ?? '';
    _blocked = (prefs.getStringList(_kBlocked) ?? const []).toSet();
    _hidden = (prefs.getStringList(_kHidden) ?? const []).toSet();
  }

  static const _kName = 'community.display_name';
  static const _kBlocked = 'community.blocked';
  static const _kHidden = 'community.hidden';

  final CommunityRepository _repo;
  final SharedPreferences _prefs;

  String _displayName = '';
  Set<String> _blocked = {};
  Set<String> _hidden = {};
  String? _myId;
  List<CatchPost> _catches = const [];
  List<ForumTopic> _topics = const [];
  bool _loading = false;
  bool _loaded = false;
  bool _error = false;

  bool get isShared => _repo.isShared;
  String get displayName => _displayName;
  bool get hasName => _displayName.trim().isNotEmpty;
  String? get myId => _myId;
  bool get loading => _loading;
  bool get hasError => _error;

  List<CatchPost> get catches =>
      _catches.where((c) => !_blocked.contains(c.authorId) && !_hidden.contains(c.id)).toList();
  List<ForumTopic> get topics =>
      _topics.where((t) => !_blocked.contains(t.authorId) && !_hidden.contains(t.id)).toList();

  bool isMine(String authorId) => authorId == _myId;

  Future<void> ensureLoaded() async {
    if (!_loaded) await refresh();
  }

  Future<void> refresh() async {
    if (_loading) return;
    _loading = true;
    _error = false;
    notifyListeners();
    try {
      _myId = await _repo.currentUserId();
      final catchesFuture = _repo.catches();
      final topicsFuture = _repo.topics();
      _catches = await catchesFuture;
      _topics = await topicsFuture;
      _loaded = true;
    } catch (e) {
      debugPrint('Community load failed: $e');
      _error = true;
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<void> setDisplayName(String name) async {
    _displayName = name.trim();
    notifyListeners();
    await _prefs.setString(_kName, _displayName);
  }

  Future<void> postCatch(CatchDraft draft, {Uint8List? photo}) async {
    final post = await _repo.addCatch(draft, authorName: _displayName, photo: photo);
    _catches = [post, ..._catches];
    notifyListeners();
  }

  /// Deletes the community account and all posts, then resets local state.
  Future<void> deleteAccount() async {
    await _repo.deleteAccount();
    _catches = const [];
    _topics = const [];
    _myId = null;
    _loaded = false;
    notifyListeners();
  }

  Future<void> deleteCatch(String id) async {
    await _repo.deleteCatch(id);
    _catches = _catches.where((c) => c.id != id).toList();
    notifyListeners();
  }

  Future<void> toggleLike(CatchPost post) async {
    final liked = !post.likedByMe;
    _catches = [
      for (final c in _catches)
        c.id == post.id ? c.copyWith(likedByMe: liked, likeCount: c.likeCount + (liked ? 1 : -1)) : c,
    ];
    notifyListeners();
    try {
      await _repo.setLike(post.id, liked: liked);
    } catch (_) {
      _catches = [for (final c in _catches) c.id == post.id ? post : c];
      notifyListeners();
    }
  }

  Future<List<CommunityComment>> comments(String parentId) async {
    final list = await _repo.comments(parentId);
    return list.where((c) => !_blocked.contains(c.authorId)).toList();
  }

  Future<CommunityComment> addComment(String parentId, String body) async {
    final c = await _repo.addComment(parentId, body.trim(), authorName: _displayName);
    _catches = [for (final p in _catches) p.id == parentId ? p.copyWith(commentCount: p.commentCount + 1) : p];
    _topics = [for (final t in _topics) t.id == parentId ? t.copyWith(replyCount: t.replyCount + 1) : t];
    notifyListeners();
    return c;
  }

  Future<void> postTopic(String title, String body) async {
    final t = await _repo.addTopic(title.trim(), body.trim(), authorName: _displayName);
    _topics = [t, ..._topics];
    notifyListeners();
  }

  Future<void> deleteTopic(String id) async {
    await _repo.deleteTopic(id);
    _topics = _topics.where((t) => t.id != id).toList();
    notifyListeners();
  }

  /// Reports content to moderators and hides it for this user immediately.
  Future<void> report(String targetId, String kind) async {
    _hidden = {..._hidden, targetId};
    notifyListeners();
    await _prefs.setStringList(_kHidden, _hidden.toList());
    try {
      await _repo.report(targetId: targetId, kind: kind);
    } catch (_) {
      // Hidden locally even if the report could not be sent.
    }
  }

  Future<void> block(String authorId) async {
    _blocked = {..._blocked, authorId};
    notifyListeners();
    await _prefs.setStringList(_kBlocked, _blocked.toList());
  }
}
