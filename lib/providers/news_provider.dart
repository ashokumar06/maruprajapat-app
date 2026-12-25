import 'package:dio/dio.dart' show DioException, Response;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/api_client.dart';
import '../models/post_model.dart';
import '../services/api_error.dart';

class _Bookmarks {
  _Bookmarks(this.uid);

  final String uid;
  String get key => 'saved_posts_local_v2_$uid';
  List<PostModel> posts = [];
  Future<SharedPreferences?>? load;
}

class NewsProvider extends ChangeNotifier {
  // The endpoint toggles state. Overlapping taps across routes must share one POST.
  final _pendingLikes = <(String, int), Future<Response<dynamic>>>{};

  Future<Response<dynamic>> togglePostLike(String uid, int postId) {
    final key = (uid, postId);
    return _pendingLikes.putIfAbsent(key, () {
      return ApiClient().dio.post(
        '/api/v1/posts/$postId/like',
        options: ApiClient.forUser(uid),
      ).whenComplete(() {
        _pendingLikes.remove(key);
      });
    });
  }

  static String? communityPostsKey(int? communityId) {
    if (communityId == null) return null;
    final uid = FirebaseAuth.instance.currentUser?.uid;
    return uid == null ? null : 'cached_community_posts_v2_${communityId}_$uid';
  }

  String? get _trendingKey {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    return uid == null ? null : 'cached_trending_posts_v2_$uid';
  }

  String? _feedOwner;

  // A pending page may contain a snapshot from before a confirmed action.
  final _pageLikes = <int, ({bool liked, int count})>{};
  final _pageVotes = <int, PostModel>{};
  final _pageCommentCounts = <int, int>{};

  void _clearPageActions() {
    _pageLikes.clear();
    _pageVotes.clear();
    _pageCommentCounts.clear();
  }

  PostModel _mergePageActions(PostModel post) {
    final count = _pageCommentCounts[post.id];
    if (count != null) post = post.withCommentCount(count);
    final like = _pageLikes[post.id];
    if (like != null) {
      post.isLiked = like.liked;
      post.likesCount = like.count;
    }
    final vote = _pageVotes[post.id];
    return vote != null && post.postType == 'poll'
        ? post.withPollResults(vote)
        : post;
  }

  String? _prepareFeed() {
    final key = _trendingKey;
    if (_feedOwner != key) {
      _clearPageActions();
      _feedOwner = key;
      _feedRequestId++;
      _trendingPosts = [];
      _page = _totalPages = 0;
      _isLoading = _isLoadingMore = false;
      _loadMoreError = null;
      _error = null;
    }
    return key;
  }

  Future<void> loadCachedNewsFeed() async {
    final key = _prepareFeed();
    if (key == null) return;
    final requestId = _feedRequestId;
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonStr = prefs.getString(key);
      if (key == _trendingKey && jsonStr != null && requestId == _feedRequestId && !_isLoading) {
        final List decoded = json.decode(jsonStr);
        _trendingPosts = decoded
            .map((e) => PostModel.fromJson(e))
            .where((post) => !isDeleted(post.id) && !_blockedAuthorIds.contains(post.authorId))
            .toList();
        notifyListeners();
      }
    } catch (e) {
      print('Error loading cached news feed: $e');
    }
  }
  List<PostModel> _trendingPosts = [];
  bool _isLoading = false;
  int _feedRequestId = 0;
  ({String en, String hi})? _error;
  bool _isLoadingMore = false;
  ({String en, String hi})? _loadMoreError;
  int _page = 0;
  int _totalPages = 0;

  List<PostModel> get trendingPosts => _feedOwner == _trendingKey ? _trendingPosts : const [];
  bool get isLoading => _isLoading;
  String? get error => _error?.hi;
  String? errorFor(bool isEnglish) => isEnglish ? _error?.en : _error?.hi;

  bool get isLoadingMore => _isLoadingMore;
  String? loadMoreErrorFor(bool isEnglish) =>
      isEnglish ? _loadMoreError?.en : _loadMoreError?.hi;
  bool get hasMore => _feedOwner == _trendingKey && _error == null && _page > 0 && _page < _totalPages;

  final Set<int> _blockedAuthorIds = {};
  bool isBlocked(int authorId) => _blockedAuthorIds.contains(authorId);

  int _blockRevision = 0;

  Future<void> _updateCachedBlock(int authorId, bool blocked) async {
    _blockRevision++;
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = 'blocked_authors_$uid';
      final cached = prefs.getStringList(key)?.toSet();
      // A single change cannot establish a complete offline snapshot.
      if (cached == null) return;
      if (blocked) {
        cached.add('$authorId');
      } else {
        cached.remove('$authorId');
      }
      await prefs.setStringList(key, cached.toList());
    } catch (_) {
      debugPrint('Could not update cached author blocks');
    }
  }

  void markAuthorUnblocked(int authorId) {
    _updateCachedBlock(authorId, false);
    if (_blockedAuthorIds.remove(authorId)) notifyListeners();
  }

  Future<({List<PostModel> posts, int totalPages})> _fetchPage(int page) async {
    final response = await ApiClient().dio.get(
      '/api/v1/posts/trending',
      queryParameters: {'page': page, 'per_page': 20},
    );
    final data = response.data;
    if (response.statusCode != 200 || data is! Map || data['success'] != true) {
      throw const FormatException('Invalid trending feed response');
    }
    final posts = (data['items'] as List)
        .map((item) => PostModel.fromJson(item))
        .where((p) => !isDeleted(p.id) && !_blockedAuthorIds.contains(p.authorId))
        .toList();
    return (
      posts: posts,
      totalPages: data['total_pages'] as int,
    );
  }

  Future<void> loadMore() async {
    if (_isLoading || _isLoadingMore || !hasMore) return;
    final requestId = _feedRequestId;
    final key = _feedOwner;
    final nextPage = _page + 1;
    _clearPageActions();
    _isLoadingMore = true;
    _loadMoreError = null;
    notifyListeners();

    try {
      final result = await _fetchPage(nextPage);
      if (key != _trendingKey || requestId != _feedRequestId) return;
      final seenIds = _trendingPosts.map((post) => post.id).toSet();
      _trendingPosts = [
        ..._trendingPosts,
        ...result.posts
            .where((post) => seenIds.add(post.id))
            .map(_mergePageActions),
      ];
      _page = nextPage;
      _totalPages = result.totalPages;
    } catch (e) {
      if (requestId == _feedRequestId) {
        _loadMoreError = (
          en: apiErrorText(e, isEnglish: true),
          hi: apiErrorText(e),
        );
      }
    } finally {
      if (requestId == _feedRequestId) {
        _clearPageActions();
        _isLoadingMore = false;
        notifyListeners();
      }
    }
  }

  Future<void> fetchNewsFeed() async {
    final key = _prepareFeed();
    final requestId = ++_feedRequestId;
    _clearPageActions();
    _isLoading = true;
    _isLoadingMore = false;
    _loadMoreError = null;
    _error = null;
    notifyListeners();

    try {
      final result = await _fetchPage(1);
      if (key != _trendingKey || requestId != _feedRequestId) return;
      _trendingPosts = result.posts.map(_mergePageActions).toList();
      _page = 1;
      _totalPages = result.totalPages;

      await _cacheTrendingFeed(key, requestId);
    } catch (e) {
      if (requestId == _feedRequestId) {
        _error = (en: apiErrorText(e, isEnglish: true), hi: apiErrorText(e));
        debugPrint('Error loading news feed: $e');
      }
    } finally {
      if (requestId == _feedRequestId) {
        _clearPageActions();
        _isLoading = false;
        notifyListeners();
      }
    }
  }

  Future<bool> createPost({
    String? expectedUid,
    void Function(Object)? onError,
    required String text,
    String? mediaUrl,
    bool isDraft = false,
    String? youtubeUrl,
    String postType = 'text',
    bool isPinned = false,
    String? locationName,
    double? latitude,
    double? longitude,
    List<String>? pollOptions,
    int? communityId,
  }) async {
    try {
      final client = ApiClient().dio;
      final response = await client.post('/api/v1/posts/', options: expectedUid == null ? null : ApiClient.forUser(expectedUid), data: {
        'post_type': postType,
        'text_content': text,
        'media_url': mediaUrl,
        'is_draft': isDraft,
        'youtube_url': youtubeUrl,
        'is_pinned': isPinned,
        'location_name': locationName,
        'latitude': latitude,
        'longitude': longitude,
        'poll_options': pollOptions,
        'community_id': communityId,
      });

      if (response.statusCode == 201) {
        if (expectedUid != null && FirebaseAuth.instance.currentUser?.uid != expectedUid) return false;
        await fetchNewsFeed();
        return true;
      }
    } catch (e) {
      onError?.call(e);
    }
    return false;
  }

  // Older list responses can still contain drafts after a successful PUT.
  final Map<int, int> _publicationVersions = {};
  int _publicationVersion = 0;
  int get publicationVersion => _publicationVersion;

  bool publishedSince(int postId, int version) =>
      (_publicationVersions[postId] ?? 0) > version;

  Future<bool> updatePost(int postId, {
    required String expectedUid,
    void Function(Object)? onError,
    String? text,
    String? mediaUrl,
    bool? isDraft,
    String? youtubeUrl,
    bool? isPinned,
    String? locationName,
    double? latitude,
    double? longitude,
    List<String>? pollOptions,
  }) async {
    try {
      final client = ApiClient().dio;
      final bookmarks = _bookmarks;
      final trendingKey = _trendingKey;
      final response = await client.put('/api/v1/posts/$postId', options: ApiClient.forUser(expectedUid), data: {
        'text_content': text,
        'media_url': mediaUrl,
        'is_draft': isDraft,
        'youtube_url': youtubeUrl,
        'is_pinned': isPinned,
        'location_name': locationName,
        'latitude': latitude,
        'longitude': longitude,
        'poll_options': pollOptions,
      });
      if (response.statusCode == 200) {
        if (FirebaseAuth.instance.currentUser?.uid != expectedUid) return false;
        if (isDraft == false) {
          _publicationVersions[postId] = ++_publicationVersion;
          notifyListeners();
        }
        try {
          final edited = PostModel.fromJson(response.data);
          if (edited.id == postId) {
            if (bookmarks != null && bookmarks == _bookmarks) {
              // Preserve viewer reactions and comment totals in both feeds.
              final fields = <String, dynamic>{
                'text_content': edited.textContent,
                'media_url': edited.mediaUrl,
                'youtube_url': edited.youtubeUrl,
                'is_draft': edited.isDraft,
                'is_pinned': edited.isPinned,
                'location_name': edited.locationName,
                'latitude': edited.latitude,
                'longitude': edited.longitude,
                if (pollOptions != null) ...{
                  'poll_options': edited.pollOptions,
                  'poll_votes': edited.pollVotes,
                },
              };
              if (!edited.isDraft && trendingKey != null && !isDeleted(postId)) {
                if (_feedOwner == trendingKey) {
                  _feedRequestId++;
                  _trendingPosts = [
                    for (final post in _trendingPosts)
                      if (post.id == postId)
                        PostModel.fromJson({...post.toJson(), ...fields})
                      else
                        post,
                  ];
                  notifyListeners();
                }
                await _patchCachedPost(trendingKey, edited, fields);
              }
              final key = communityPostsKey(edited.communityId);
              if (key != null && bookmarks == _bookmarks) {
                await _patchCachedPost(key, edited, fields);
              }
            }
            if (await _updateSavedPosts(bookmarks, postId, replacement: edited) == null) {
              debugPrint('Could not refresh saved post');
            }
          }
        } catch (_) {
          // A local cache failure must not turn a successful edit into a retry.
          debugPrint('Could not cache edited post');
        }
        if (isDraft == true && trendingKey != null) {
          if (_feedOwner == trendingKey) {
            // Invalidate older page responses before pruning the offline feed.
            _feedRequestId++;
            _trendingPosts = _trendingPosts.where((p) => p.id != postId).toList();
            notifyListeners();
          }
          await _pruneCachedPosts(trendingKey, draftId: postId);
        }
        await fetchNewsFeed();
        return true;
      }
    } catch (e) {
      onError?.call(e);
    }
    return false;
  }

  Future<bool> publishDraft(int postId, {void Function(Object)? onError}) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return false;
    return updatePost(postId, expectedUid: uid, isDraft: false, onError: onError);
  }

  /// Hides posts by [authorId] after the user blocks them.
  Future<void> removePostsByAuthor(int authorId) async {
    final key = _trendingKey;
    _updateCachedBlock(authorId, true);
    _blockedAuthorIds.add(authorId);
    _trendingPosts = _trendingPosts.where((p) => p.authorId != authorId).toList();
    notifyListeners();

    if (key == null) return;
    // Disk may contain posts even when the feed has not loaded yet.
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(key);
    } catch (e) {
      debugPrint('Error clearing news cache after block: $e');
    }
  }

  final Set<int> _deletedPostIds = {};

  bool isDeleted(int postId) => _deletedPostIds.contains(postId);

  Future<void> _pruneCachedPosts(String key, {int? draftId}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final cached = prefs.getString(key);
      if (cached == null) return;
      final rows = json.decode(cached) as List;
      final before = rows.length;
      rows.removeWhere((row) =>
          _deletedPostIds.contains(row['id']) ||
          (draftId != null && row['id'] == draftId));
      if (rows.length != before) {
        await prefs.setString(key, json.encode(rows));
      }
    } catch (_) {
      debugPrint('Could not prune cached posts');
    }
  }

  Future<bool> deletePost(int postId, {
    int? communityId,
    void Function(Object)? onError,
  }) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return false;
    try {
      final client = ApiClient().dio;
      final trendingKey = _trendingKey;
      final cacheKey = communityId == null ? null : communityPostsKey(communityId);
      final bookmarks = _bookmarks;
      final response = await client.delete(
        '/api/v1/posts/$postId',
        options: ApiClient.forUser(uid),
      );
      if (FirebaseAuth.instance.currentUser?.uid != uid) return false;
      if (response.statusCode == 200) {
        _deletedPostIds.add(postId);
        _trendingPosts = _trendingPosts.where((p) => p.id != postId).toList();
        notifyListeners();
        if (trendingKey != null) await _pruneCachedPosts(trendingKey);
        if (cacheKey != null) {
          await _pruneCachedPosts(cacheKey);
        }
        if (await _updateSavedPosts(bookmarks, postId) == null) {
          debugPrint('Could not remove deleted post from saved posts');
        }
        if (FirebaseAuth.instance.currentUser?.uid != uid) return false;
        await fetchNewsFeed();
        return true;
      }
    } catch (e) {
      onError?.call(e);
    }
    return false;
  }

  Future<void> cacheCommunityLike(
    String? key,
    int postId,
    int? communityId, {
    required bool isLiked,
    required int likesCount,
  }) async {
    if (key == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (key != communityPostsKey(communityId)) return;
      final cached = prefs.getString(key);
      if (cached == null) return;
      final rows = json.decode(cached) as List;
      for (final row in rows) {
        if (row['id'] != postId || (row['is_deleted'] == true)) continue;
        (row as Map<String, dynamic>)['is_liked'] = isLiked;
        row['likes_count'] = likesCount;
        await prefs.setString(key, json.encode(rows));
        return;
      }
    } catch (_) {
      debugPrint('Could not update cached community like');
    }
  }

  Future<void> _patchCachedPost(
    String key,
    PostModel post,
    Map<String, dynamic> fields, {
    int? commentDelta,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (isDeleted(post.id)) return;
      if (key != _trendingKey && key != communityPostsKey(post.communityId)) return;
      final cached = prefs.getString(key);
      if (cached == null) return;
      final rows = json.decode(cached) as List;
      for (final row in rows) {
        if (row['id'] != post.id) continue;
        (row as Map<String, dynamic>).addAll(fields);
        if (commentDelta != null) {
          final count = (row['comments_count'] as int? ?? 0) + commentDelta;
          row['comments_count'] = count < 0 ? 0 : count;
        }
        await prefs.setString(key, json.encode(rows));
        return;
      }
    } catch (_) {
      debugPrint('Could not update cached post');
    }
  }

  Future<PostModel?> votePoll(
    int postId,
    int optionIndex, {
    required String expectedUid,
    void Function(Object)? onError,
  }) async {
    if (FirebaseAuth.instance.currentUser?.uid != expectedUid) return null;
    final key = _trendingKey;
    try {
      final client = ApiClient().dio;
      final response = await client.post(
        '/api/v1/posts/$postId/vote',
        options: ApiClient.forUser(expectedUid),
        queryParameters: {'option_index': optionIndex},
      );
      if (response.statusCode == 200) {
        if (key != _trendingKey) return null;
        final updatedPost = PostModel.fromJson(response.data);
        final pollFields = {
          'poll_options': updatedPost.pollOptions,
          'poll_votes': updatedPost.pollVotes,
        };
        final communityKey = communityPostsKey(updatedPost.communityId);
        if (communityKey != null) {
          await _patchCachedPost(communityKey, updatedPost, pollFields);
          if (key != _trendingKey) return null;
        }
        if (_feedOwner == key && (_isLoading || _isLoadingMore)) {
          _pageVotes[postId] = updatedPost;
        }
        final index = trendingPosts.indexWhere((p) => p.id == postId);
        if (index != -1) {
          final requestId = _feedRequestId;
          _trendingPosts[index] = _trendingPosts[index].withPollResults(updatedPost);
          notifyListeners();
          await _cacheTrendingFeed(key, requestId);
        } else if (key != null) {
          // Votes from Home can precede the first News load.
          await _patchCachedPost(key, updatedPost, pollFields);
        }
        if (key != _trendingKey) return null;
        return updatedPost;
      }
    } catch (e) {
      onError?.call(e);
    }
    return null;
  }

  
  _Bookmarks? _activeBookmarks;

  _Bookmarks? get _bookmarks {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (_activeBookmarks?.uid != uid) {
      _activeBookmarks = uid == null ? null : _Bookmarks(uid);
    }
    return _activeBookmarks;
  }

  Future<bool?> _savedPostsUpdate = Future.value(null);

  // Filter only on read so unrelated writes preserve hidden bookmarks.
  List<PostModel> get savedPosts =>
      (_bookmarks?.posts ?? const <PostModel>[]).where(_isVisibleBookmark).toList();

  // Gate the saved screen only. Feed bookmark toggles stay local.
  Future<bool> loadVisibleSavedPosts() async {
    final account = _bookmarks;
    if (account == null) return false;
    final uid = account.uid;
    final revision = _blockRevision;
    final prefs = await (account.load ??= _restoreSavedPosts(account));
    if (prefs == null || account != _bookmarks) return false;
    if (account.posts.isEmpty) return true;

    final key = 'blocked_authors_$uid';
    Set<int> ids;
    try {
      final response = await ApiClient().dio.get('/api/v1/users/blocked');
      final data = response.data;
      if (data['success'] != true) throw const FormatException();
      ids = (data['items'] as List).map((item) => item['id'] as int).toSet();
    } catch (error) {
      final cached = prefs.getStringList(key);
      if (cached == null && error is DioException) rethrow;
      if (cached == null) return false;
      ids = cached.map(int.parse).toSet();
    }

    // A concurrent block or account change makes this snapshot stale.
    if (revision != _blockRevision || account != _bookmarks) {
      return false;
    }
    _blockedAuthorIds
      ..clear()
      ..addAll(ids);
    notifyListeners();
    try {
      await prefs.setStringList(key, ids.map((id) => '$id').toList());
    } catch (_) {
      debugPrint('Could not cache author blocks');
    }
    return true;
  }

  Future<bool> loadSavedPosts() async {
    final account = _bookmarks;
    if (account == null) return false;
    final prefs = await (account.load ??= _restoreSavedPosts(account));
    return prefs != null && account == _bookmarks;
  }

  Future<SharedPreferences?> _restoreSavedPosts(_Bookmarks account) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (account != _bookmarks) return null;
      final jsonStr = prefs.getString(account.key);
      if (jsonStr != null) {
        final List decoded = json.decode(jsonStr);
        account.posts = decoded
            .map((e) => PostModel.fromJson(e))
            .toList();
        notifyListeners();
      }
      return prefs;
    } catch (e) {
      account.load = null;
      debugPrint('Could not load saved posts');
      return null;
    }
  }

  Future<bool?> toggleSavePost(PostModel post) =>
      _updateSavedPosts(_bookmarks, post.id, toggle: post);

  Future<bool?> removeSavedPost(PostModel post) =>
      _updateSavedPosts(_bookmarks, post.id);

  // Only toggles can add bookmarks. Edits preserve position, deletes remove.
  Future<bool?> _updateSavedPosts(
    _Bookmarks? account,
    int postId, {
    PostModel? toggle,
    PostModel? replacement,
  }) {
    _savedPostsUpdate = _savedPostsUpdate.then((_) async {
      if (account == null || account != _bookmarks) return null;
      final prefs = await (account.load ??= _restoreSavedPosts(account));
      if (prefs == null || account != _bookmarks) return null;

      if (toggle != null && isDeleted(postId)) return null;
      final updated = List<PostModel>.of(account.posts);
      final index = updated.indexWhere((p) => p.id == postId);
      if (replacement != null) {
        if (index == -1) return false;
        updated[index] = replacement;
      } else if (index == -1) {
        if (toggle == null) return false;
        updated.add(toggle);
      } else {
        updated.removeAt(index);
      }

      try {
        updated.removeWhere((post) => isDeleted(post.id));
        final jsonStr = json.encode(updated.map((p) => p.toJson()).toList());
        if (!await prefs.setString(account.key, jsonStr)) return null;
      } catch (e) {
        debugPrint('Could not write saved posts');
        return null;
      }

      if (account != _bookmarks) return null;
      account.posts = updated;
      notifyListeners();
      return replacement != null || index == -1;
    });
    return _savedPostsUpdate;
  }

  bool _isVisibleBookmark(PostModel post) =>
      !isDeleted(post.id) && !isBlocked(post.authorId);

  bool isPostSaved(int postId) {
    return _bookmarks?.posts.any((p) => p.id == postId && _isVisibleBookmark(p)) ?? false;
  }

  // Capture the account before sending the comment request.
  void Function(int) commentCountUpdater(PostModel target) {
    final key = _trendingKey;
    return (delta) {
      if (key == null || key != _trendingKey || isDeleted(target.id)) return;
      final communityKey = communityPostsKey(target.communityId);
      if (communityKey != null) {
        _patchCachedPost(communityKey, target, const {}, commentDelta: delta);
      }
      final index = _feedOwner == key
          ? _trendingPosts.indexWhere((p) => p.id == target.id)
          : -1;
      if (index == -1) {
        _patchCachedPost(key, target, const {}, commentDelta: delta);
        return;
      }

      final requestId = _feedRequestId;
      final post = _trendingPosts[index];
      final updated = post.withCommentCount(post.commentsCount + delta);
      _trendingPosts[index] = updated;
      if (_isLoading) _pageCommentCounts[post.id] = updated.commentsCount;
      notifyListeners();
      _cacheTrendingFeed(key, requestId);
    };
  }

  // Capture the account before sending a like from outside News.
  void Function(bool, int) likeUpdater(PostModel post) {
    final key = _trendingKey;
    return (isLiked, likesCount) {
      if (key == null || key != _trendingKey || isDeleted(post.id)) return;
      if (_feedOwner == key && _trendingPosts.any((p) => p.id == post.id)) {
        toggleLikeLocally(post.id, isLiked: isLiked, likesCount: likesCount);
      } else {
        if (_feedOwner == key && (_isLoading || _isLoadingMore)) {
          _pageLikes[post.id] = (liked: isLiked, count: likesCount);
        }
        _patchCachedPost(key, post, {
          'is_liked': isLiked,
          'likes_count': likesCount,
        });
      }
    };
  }

  void toggleLikeLocally(int postId, {required bool isLiked, required int likesCount}) async {
    final key = _feedOwner;
    if (key != _trendingKey) return;
    if (_isLoading || _isLoadingMore) {
      _pageLikes[postId] = (liked: isLiked, count: likesCount);
    }
    final requestId = _feedRequestId;
    final index = _trendingPosts.indexWhere((p) => p.id == postId);
    if (index != -1) {
      var jsonMap = _trendingPosts[index].toJson();
      jsonMap['is_liked'] = isLiked;
      jsonMap['likes_count'] = likesCount;
      _trendingPosts[index] = PostModel.fromJson(jsonMap);
      notifyListeners();

      await _cacheTrendingFeed(key, requestId);
    }
  }

  Future<void> _cacheTrendingFeed(String? key, int requestId) async {
    if (key == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (key != _trendingKey || key != _feedOwner || requestId != _feedRequestId) {
        return;
      }
      final jsonStr = json.encode(_trendingPosts.map((p) => p.toJson()).toList());
      await prefs.setString(key, jsonStr);
    } catch (e) {
      debugPrint('Error caching news feed: $e');
    }
  }
}
