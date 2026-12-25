import 'package:flutter/material.dart';
import '../services/api_client.dart';
import '../models/notice_model.dart';
import '../models/post_model.dart';
import '../services/api_error.dart';

class HomeProvider extends ChangeNotifier {
  List<NoticeModel> _notices = [];
  List<PostModel> _posts = [];
  // A feed request started before deletion can still return the old post.
  final Set<int> _deletedPostIds = {};
  // Confirmed actions can arrive after the feed snapshot was taken.
  final _likesDuringRefresh = <int, ({bool liked, int count})>{};
  final _votesDuringRefresh = <int, PostModel>{};
  int _fetchVersion = 0;
  bool _isLoading = false;
  String? _error;

  List<NoticeModel> get notices => _notices;
  List<PostModel> get posts => _posts;
  bool get isLoading => _isLoading;
  String? get error => _error;

  Future<void> refreshAfterEdit(int postId) {
    // Hide stale content even if reload fails. Drafts can be republished.
    _posts.removeWhere((post) => post.id == postId);
    return fetchHomeData();
  }

  Future<void> fetchHomeData() async {
    final version = ++_fetchVersion;
    _likesDuringRefresh.clear();
    _votesDuringRefresh.clear();
    _isLoading = true;
    _error = null;
    notifyListeners();

    Future<void> load(String path, void Function(dynamic) apply) async {
      try {
        final response = await ApiClient().dio.get(path);
        if (version != _fetchVersion) return;
        if (response.statusCode != 200) {
          throw const FormatException('Unexpected Home response');
        }
        apply(response.data);
      } catch (e) {
        if (version == _fetchVersion) _error ??= apiErrorText(e);
      }
    }

    try {
      await Future.wait([
        load('/api/v1/notices/important', (data) {
          _notices = (data as List).map((e) => NoticeModel.fromJson(e)).toList();
        }),
        load('/api/v1/posts/feed?page=1&per_page=10', (data) {
          if (data is! Map || data['success'] != true) {
            throw const FormatException('Invalid Home feed');
          }
          _posts = (data['items'] as List)
              .map((e) => PostModel.fromJson(e))
              .where((post) => !_deletedPostIds.contains(post.id))
              .map((post) {
                final like = _likesDuringRefresh[post.id];
                if (like != null) {
                  post.isLiked = like.liked;
                  post.likesCount = like.count;
                }
                final vote = _votesDuringRefresh[post.id];
                return vote != null && post.postType == 'poll'
                    ? post.withPollResults(vote)
                    : post;
              })
              .toList();
        }),
      ]);
    } finally {
      if (version == _fetchVersion) {
        _likesDuringRefresh.clear();
        _votesDuringRefresh.clear();
        _isLoading = false;
        notifyListeners();
      }
    }
  }

  void removePostLocally(int postId) {
    _deletedPostIds.add(postId);
    final previousLength = _posts.length;
    _posts.removeWhere((post) => post.id == postId);
    if (_posts.length != previousLength) notifyListeners();
  }

  void updatePollLocally(PostModel updatedPost) {
    if (_isLoading) _votesDuringRefresh[updatedPost.id] = updatedPost;
    final index = _posts.indexWhere((p) => p.id == updatedPost.id);
    if (index != -1) {
      _posts[index] = _posts[index].withPollResults(updatedPost);
      notifyListeners();
    }
  }
  
  void toggleLikeLocally(int postId, {required bool isLiked, required int likesCount}) {
    if (_isLoading) {
      _likesDuringRefresh[postId] = (liked: isLiked, count: likesCount);
    }
    final index = _posts.indexWhere((p) => p.id == postId);
    if (index != -1) {
      var jsonMap = _posts[index].toJson();
      jsonMap['is_liked'] = isLiked;
      jsonMap['likes_count'] = likesCount;
      _posts[index] = PostModel.fromJson(jsonMap);
      notifyListeners();
    }
  }

  void incrementCommentCountLocally(int postId) {
    final index = _posts.indexWhere((p) => p.id == postId);
    if (index != -1) {
      var jsonMap = _posts[index].toJson();
      jsonMap['comments_count'] = (jsonMap['comments_count'] ?? 0) + 1;
      _posts[index] = PostModel.fromJson(jsonMap);
      notifyListeners();
    }
  }

  void decrementCommentCountLocally(int postId, int removedCount) {
    final index = _posts.indexWhere((p) => p.id == postId);
    if (index != -1) {
      final jsonMap = _posts[index].toJson();
      final current = (jsonMap['comments_count'] as int?) ?? 0;
      jsonMap['comments_count'] = current > removedCount ? current - removedCount : 0;
      _posts[index] = PostModel.fromJson(jsonMap);
      notifyListeners();
    }
  }
}
