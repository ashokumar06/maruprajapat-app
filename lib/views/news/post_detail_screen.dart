import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart' show FirebaseAuth;
import 'package:flutter/material.dart';
import '../../services/share_text.dart';
import 'package:flutter/services.dart';
import '../../config/app_links.dart';
import '../../config/theme_config.dart';
import '../../models/post_model.dart';
import 'post_date.dart';
import '../../providers/news_provider.dart';
import '../../providers/home_provider.dart';
import 'package:provider/provider.dart';
import '../../services/api_client.dart';
import '../../services/api_error.dart';
import '../../providers/auth_provider.dart';
import 'block_user_action.dart';
import 'comment_pages.dart';
import 'comment_thread.dart';
import 'report_content_sheet.dart';
import '../widgets/inline_youtube_player.dart';
import '../widgets/post_author_avatar.dart';
import '../widgets/post_content_view.dart';
import '../widgets/poll_view.dart';
import '../widgets/post_location_link.dart';
import '../widgets/post_image_fallback.dart';

class PostDetailScreen extends StatefulWidget {
  final int postId;
  final VoidCallback? onPostChanged;
  /// Opened from the admin report queue: show the post even by a blocked author.
  final bool moderation;
  const PostDetailScreen({
    super.key,
    required this.postId,
    this.onPostChanged,
    this.moderation = false,
  });

  @override
  State<PostDetailScreen> createState() => _PostDetailScreenState();
}

class _PostDetailScreenState extends State<PostDetailScreen> {
  String _label(String english, String hindi) =>
      Localizations.localeOf(context).languageCode == 'en' ? english : hindi;

  PostModel? _post;
  int? _blockedAuthorId;
  List<dynamic> _comments = [];
  bool _isLoading = false;
  String? _postLoadError;
  bool _isLoadingComments = false;
  String? _commentsLoadError;
  int _commentsRequestId = 0;
  bool _commentPending = false;
  dynamic _replyTo;
  bool _replyUnavailable = false;

  void _loseReplyTarget() {
    _replyTo = null;
    _replyUnavailable = _commentController.text.trim().isNotEmpty;
  }

  void _selectReply(dynamic target) {
    setState(() {
      _replyUnavailable = false;
      _replyTo = target;
    });
  }

  int? _deletingCommentId;
  bool get _commentBusy => _commentPending || _deletingCommentId != null;
  final _commentUid = FirebaseAuth.instance.currentUser?.uid;
  final _authChanges = FirebaseAuth.instance.authStateChanges();
  final _commentController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _fetchPostDetails();
  }

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  int _likeRevision = 0;
  int _voteRevision = 0;

  Future<void> _fetchPostDetails() async {
    final likeRevision = _likeRevision;
    final voteRevision = _voteRevision;
    setState(() {
      _isLoading = true;
      _postLoadError = null;
      _blockedAuthorId = null;
    });
    try {
      final dio = ApiClient().dio;
      final response = await dio.get(
        '/api/v1/posts/${widget.postId}',
        options: ApiClient.forViewer(_commentUid),
      );
      if (!mounted || _commentUid != FirebaseAuth.instance.currentUser?.uid) return;
      if (response.statusCode != 200 || response.data == null) {
        throw const FormatException('Invalid post response');
      }
      var post = PostModel.fromJson(response.data);
      if (!widget.moderation &&
          context.read<NewsProvider>().isBlocked(post.authorId)) {
        setState(() {
          _post = null;
          _blockedAuthorId = post.authorId;
        });
        return;
      }
      // Keep actions confirmed after this refresh started.
      final current = _post;
      if (current != null && current.id == post.id) {
        if (_likeRevision != likeRevision) {
          post.isLiked = current.isLiked;
          post.likesCount = current.likesCount;
        }
        if (_voteRevision != voteRevision && post.postType == 'poll') {
          post = post.withPollResults(current);
        }
      }
      setState(() => _post = post);
      _fetchComments();
    } catch (e) {
      if (!mounted || _commentUid != FirebaseAuth.instance.currentUser?.uid) return;
      final missing = e is DioException && e.response?.statusCode == 404;
      final message = missing ? null : apiFailureText(context, e) ??
          _label('Could not load post details', 'पोस्ट विवरण लोड करने में विफल');
      if (message == null || _post == null) {
        setState(() {
          _post = null;
          _postLoadError = message;
        });
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: ThemeConfig.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _fetchComments() async {
    if (_post?.isDraft != false) return;
    final requestId = ++_commentsRequestId;
    bool isCurrent() =>
        mounted &&
        requestId == _commentsRequestId &&
        _commentUid == FirebaseAuth.instance.currentUser?.uid;
    setState(() {
      _isLoadingComments = true;
      _commentsLoadError = null;
    });
    try {
      final comments = await fetchCommentPages(
        widget.postId,
        _commentUid,
        isCurrent,
      );
      if (!isCurrent() || comments == null) return;
      removeBlockedComments(comments, context.read<NewsProvider>().isBlocked);
      setState(() {
        _comments = comments;
        if (_replyTo != null &&
            !_comments.any((comment) => comment['id'] == _replyTo['id'])) {
          _loseReplyTarget();
        }
      });
    } catch (error) {
      if (isCurrent()) {
        setState(() {
          _commentsLoadError = apiFailureText(context, error) ??
              _label('Could not load comments.', 'टिप्पणियाँ लोड नहीं हो सकीं।');
        });
      }
    } finally {
      if (mounted && requestId == _commentsRequestId) {
        setState(() => _isLoadingComments = false);
      }
    }
  }

  bool _likePending = false;

  Future<void> _toggleLike() async {
    if (_post == null || _likePending) return;
    final post = _post!;
    final onPostChanged = widget.onPostChanged;
    final newsProvider = context.read<NewsProvider>();
    final homeProvider = context.read<HomeProvider>();
    final communityKey = NewsProvider.communityPostsKey(post.communityId);
    final uid = _commentUid;
    if (uid == null || uid != FirebaseAuth.instance.currentUser?.uid) return;
    final updateNewsLike = newsProvider.likeUpdater(post);
    setState(() => _likePending = true);
    try {
      final response = await newsProvider.togglePostLike(uid, post.id);
      if (uid != FirebaseAuth.instance.currentUser?.uid) return;
      if (response.statusCode != 200 || response.data == null) {
        throw const FormatException('Invalid like response');
      }
      final likesCount = int.tryParse(response.data['likes_count'].toString());
      final action = response.data['action'];
      if (likesCount == null || likesCount < 0 || (action != 'liked' && action != 'unliked')) {
        throw const FormatException('Invalid like response');
      }
      final isLiked = action == 'liked';
      newsProvider.cacheCommunityLike(
        communityKey,
        post.id,
        post.communityId,
        isLiked: action == 'liked',
        likesCount: likesCount,
      );
      updateNewsLike(isLiked, likesCount);
      homeProvider.toggleLikeLocally(
        post.id, isLiked: isLiked, likesCount: likesCount,
      );
      onPostChanged?.call();
      if (!mounted || _post?.id != post.id) return;
      setState(() {
        _likeRevision++;
        _post!.isLiked = isLiked;
        _post!.likesCount = likesCount;
      });
    } catch (error) {
      if (!mounted || uid != FirebaseAuth.instance.currentUser?.uid) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(apiFailureText(context, error) ??
              _label('Could not update your like. Please try again.', 'पोस्ट की पसंद बदलने में विफल। फिर से कोशिश करें।')),
          backgroundColor: ThemeConfig.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _likePending = false);
    }
  }

  void _sharePost() {
    final postLink = 'maruprajapat://posts/${widget.postId}';
    final textToShare = _label('Check out this post on the Shri Maru Prajapat Samaj app!\n\nPost link: $postLink\nDownload the app: $playStoreUrl', 'इस बेहतरीन पोस्ट को श्री मारू प्रजापत समाज ऐप पर देखें!\n\nपोस्ट लिंक: $postLink\nऐप डाउनलोड करें: $playStoreUrl');
    shareText(context, textToShare);
  }

  Future<void> _submitComment() async {
    if (_commentBusy || _replyUnavailable) return;
    final text = _commentController.text.trim();
    if (text.isEmpty) return;

    if (_comments.length >= 100) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _label('Each post can have up to 100 comments.', 'एक पोस्ट पर अधिकतम 100 टिप्पणियाँ ही जोड़ी जा सकती हैं।'),
          ),
          backgroundColor: ThemeConfig.error,
        ),
      );
      return;
    }

    final postId = widget.postId;
    final onPostChanged = widget.onPostChanged;
    final newsProvider = context.read<NewsProvider>();
    final homeProvider = context.read<HomeProvider>();
    final post = _post;
    if (post == null) return;
    final uid = _commentUid;
    if (uid == null || uid != FirebaseAuth.instance.currentUser?.uid) return;
    final updateCounts = newsProvider.commentCountUpdater(post);
    setState(() => _commentPending = true);
    try {
      final dio = ApiClient().dio;
      final response = await dio.post(
        '/api/v1/posts/$postId/comments',
        options: ApiClient.forUser(uid),
        data: {
          'content': text,
          if (_replyTo?['id'] is int) 'parent_comment_id': _replyTo['id'],
        },
      );

      if (uid != FirebaseAuth.instance.currentUser?.uid) return;
      if (response.statusCode == 201) {
        updateCounts(1);
        homeProvider.incrementCommentCountLocally(postId);
        onPostChanged?.call();
        if (!mounted) return;
        _commentController.clear();
        _selectReply(null);
        await _fetchComments();
      }
    } catch (e) {
      if (!mounted || uid != FirebaseAuth.instance.currentUser?.uid) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(apiFailureText(context, e) ?? _label('Could not add comment', 'टिप्पणी जोड़ने में विफल')),
          backgroundColor: ThemeConfig.error,
        ),
      );
      // A reply target may have disappeared or the thread may be full.
      if (e is DioException && e.response?.statusCode == 400) {
        await _fetchComments();
      }
    } finally {
      if (mounted) setState(() => _commentPending = false);
    }
  }

  Future<void> _deleteComment(dynamic item) async {
    final commentId = item['id'] as int?;
    if (commentId == null || _commentBusy) return;
    final uid = _commentUid;
    if (uid == null || uid != FirebaseAuth.instance.currentUser?.uid) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        title: Text(_label('Delete comment?', 'टिप्पणी हटाएँ?')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_label(
              'This comment and all replies to it will be deleted.',
              'यह टिप्पणी और इसके सभी जवाब हटा दिए जाएँगे।',
            )),
            const Divider(height: 24),
            Text(
              item['author_name'] ?? _label('Unknown', 'अज्ञात'),
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            Text(item['content'] ?? ''),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(_label('Cancel', 'रद्द करें')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(
              _label('Delete', 'हटाएँ'),
              style: const TextStyle(color: ThemeConfig.error),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted || _commentBusy ||
        uid != FirebaseAuth.instance.currentUser?.uid) {
      return;
    }

    final messenger = ScaffoldMessenger.of(context);
    final onPostChanged = widget.onPostChanged;
    final newsProvider = context.read<NewsProvider>();
    final homeProvider = context.read<HomeProvider>();
    final postId = widget.postId;
    final post = _post;
    if (post == null) return;
    final updateCounts = newsProvider.commentCountUpdater(post);
    setState(() => _deletingCommentId = commentId);
    try {
      await ApiClient().dio.delete(
        '/api/v1/posts/$postId/comments/$commentId',
        options: ApiClient.forUser(uid),
      );
      if (uid != FirebaseAuth.instance.currentUser?.uid) return;
      final removed = commentWithReplyIds(_comments, commentId);
      updateCounts(-removed.length);
      homeProvider.decrementCommentCountLocally(postId, removed.length);
      onPostChanged?.call();
      if (!mounted) return;
      setState(() {
        _comments =
            _comments.where((c) => !removed.contains(c['id'])).toList();
        if (removed.contains(_replyTo?['id'])) _loseReplyTarget();
      });
      // Supersede any refresh that could still return the deleted thread.
      if (_isLoadingComments) _fetchComments();
    } catch (e) {
      if (!mounted || uid != FirebaseAuth.instance.currentUser?.uid) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(apiFailureText(context, e) ?? _label('Could not delete comment', 'टिप्पणी हटाने में त्रुटि')),
          backgroundColor: ThemeConfig.error,
        ),
      );
      if (e is DioException && e.response?.statusCode == 404) {
        await _fetchComments();
      }
    } finally {
      if (mounted) setState(() => _deletingCommentId = null);
    }
  }

  Future<void> _onCommentMenu(String value, dynamic item) async {
    if (value == 'delete') {
      await _deleteComment(item);
      return;
    }
    if (value == 'reply') {
      if (_commentBusy || !_comments.any((c) => c['id'] == item['id'])) {
        return;
      }
      _selectReply(item);
      return;
    }
    if (value == 'report') {
      await showReportContentSheet(
        context,
        postId: widget.postId,
        commentId: item['id'] as int,
      );
      return;
    }
    final authorId = int.tryParse(item['author_id'].toString());
    if (authorId == null) return;
    final newsProvider = context.read<NewsProvider>();
    final blocked = await confirmAndBlockUser(
      context,
      userId: authorId,
      userName: item['author_name'] as String?,
    );
    if (!blocked) return;
    newsProvider.removePostsByAuthor(authorId);
    if (!mounted) return;
    setState(() {
      if (int.tryParse(_replyTo?['author_id'].toString() ?? '') == authorId) {
        _loseReplyTarget();
      }
      _comments = _comments
          .where((c) => int.tryParse(c['author_id'].toString()) != authorId)
          .toList();
    });
  }

  Future<void> _onPop(bool didPop, Object? result) async {
    if (didPop || _commentPending) return;
    final discard = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        scrollable: true,
        title: Text(_label('Discard comment?', 'टिप्पणी छोड़ें?')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: Text(_label('Keep editing', 'संपादन जारी रखें')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(_label('Discard', 'छोड़ें')),
          ),
        ],
      ),
    );
    if (mounted && discard == true) Navigator.pop(context, result);
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder(
      stream: _authChanges,
      builder: (context, _) {
        if (_commentUid != FirebaseAuth.instance.currentUser?.uid) {
          final message = Text(
            _label('Account changed. Reopen post.', 'खाता बदल गया। पोस्ट फिर खोलें।'),
          );
          return Scaffold(appBar: AppBar(), body: Center(child: message));
        }
        return _buildThread(context);
      },
    );
  }

  Widget _buildThread(BuildContext context) {
    return ListenableBuilder(
      listenable: _commentController,
      builder: (context, child) => PopScope(
        canPop: !_commentPending && _commentController.text.trim().isEmpty,
        onPopInvokedWithResult: _onPop,
        child: child!,
      ),
      child: _buildPage(context),
    );
  }

  Widget _buildPage(BuildContext context) {
    if (_isLoading && _post == null) {
      return const Scaffold(
        body: Center(
          child: CircularProgressIndicator(color: ThemeConfig.primary),
        ),
      );
    }

    final height = MediaQuery.textScalerOf(context).scale(22) * 1.5 + 24;
    final toolbarHeight = height < kToolbarHeight ? kToolbarHeight : height;
    final title = _label('Post details', 'पोस्ट विवरण');
    Widget header(String label, {TextStyle? style}) => Tooltip(
      message: label,
      excludeFromSemantics: true,
      child: Text(label, style: style, maxLines: 1, overflow: TextOverflow.ellipsis),
    );

    final authorId = _post?.authorId ?? _blockedAuthorId;
    if (!widget.moderation &&
        authorId != null &&
        context.select<NewsProvider, bool>((news) => news.isBlocked(authorId))) {
      return Scaffold(
        appBar: AppBar(toolbarHeight: toolbarHeight, title: header(title)),
        body: Center(
          child: Text(_label('You blocked this author.', 'आपने इस लेखक को ब्लॉक किया है।')),
        ),
      );
    }

    if (_post == null) {
      return Scaffold(
        appBar: AppBar(
          toolbarHeight: toolbarHeight,
          title: header(_label('Error', 'त्रुटि')),
        ),
        body: Center(
          child: _postLoadError != null || _blockedAuthorId != null
              ? ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.all(16),
                  children: [
                    Text(
                      _postLoadError ?? _label('Could not load post details', 'पोस्ट विवरण लोड करने में विफल'),
                      textAlign: TextAlign.center,
                    ),
                    TextButton(
                      onPressed: _fetchPostDetails,
                      child: Text(_label('Try again', 'फिर कोशिश करें')),
                    ),
                  ],
                )
              : Text(_label('Post not found or deleted.', 'पोस्ट नहीं मिली या हटा दी गई है।')),
        ),
      );
    }

    final published = !_post!.isDraft;
    final hasHitLimit = _comments.length >= 100;
    final currentUser = context.read<AuthProvider>().currentUserModel;
    final onPostChanged = widget.onPostChanged;
    final currentUserId = currentUser?.id;
    final canModerate =
        currentUser?.role == 'admin' || currentUser?.role == 'superadmin';
    final threaded = threadComments(_comments);

    return Scaffold(
      backgroundColor: ThemeConfig.background,
      appBar: AppBar(
        toolbarHeight: toolbarHeight,
        title: header(
          title,
          style: const TextStyle(
            color: ThemeConfig.textPrimary,
            fontWeight: FontWeight.bold,
          ),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        iconTheme: const IconThemeData(color: ThemeConfig.textPrimary),
      ),
      body: RefreshIndicator(
        onRefresh: _fetchPostDetails,
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Post Details Card
                    Card(
                      color: ThemeConfig.surface,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                        side: const BorderSide(color: ThemeConfig.border),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(16.0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (!_post!.isVisible)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: Row(
                                  children: [
                                    const Icon(
                                      Icons.visibility_off,
                                      color: ThemeConfig.error,
                                      size: 16,
                                    ),
                                    const SizedBox(width: 4),
                                    Flexible(
                                      child: Text(
                                        _label('Hidden by admin', 'एडमिन ने छिपाई'),
                                        style: const TextStyle(
                                          color: ThemeConfig.error,
                                          fontSize: 12,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            if (_post!.isPinned) ...[
                              Row(
                                children: [
                                  const Icon(
                                    Icons.push_pin,
                                    color: Colors.orange,
                                    size: 14,
                                  ),
                                  const SizedBox(width: 4),
                                  Flexible(
                                    child: Text(
                                      _label('Pinned post', 'पिन की गई पोस्ट'),
                                      style: TextStyle(
                                        color: Colors.orange.shade800,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                            ],
                            Row(
                              children: [
                                PostAuthorAvatar(_post!.authorPhoto),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        _post!.authorName ?? _label('Unknown', 'अज्ञात'),
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 15,
                                        ),
                                      ),
                                      PostDate(
                                        _post!.createdAt,
                                        draftLabel: _post!.isDraft
                                            ? _label('Draft', 'ड्राफ्ट मोड')
                                            : null,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            if (_post!.textContent != null &&
                                _post!.textContent!.isNotEmpty) ...[
                              PostContentView(
                                text: _post!.textContent!,
                                style: const TextStyle(
                                  fontSize: 15,
                                  color: ThemeConfig.textPrimary,
                                  height: 1.4,
                                ),
                              ),
                              const SizedBox(height: 12),
                            ],
                            if (_post!.postType == 'poll')
                              PollView(
                                post: _post!,
                                onVoted: (updated) {
                                  onPostChanged?.call();
                                  final current = _post;
                                  if (!mounted || current == null ||
                                      current.id != updated.id) {
                                    return;
                                  }
                                  if (current.postType != 'poll') return;
                                  setState(() {
                                    _voteRevision++;
                                    _post = current.withPollResults(updated);
                                  });
                                },
                              ),
                            if (_post!.youtubeUrl != null &&
                                _post!.youtubeUrl!.isNotEmpty) ...[
                              InlineYoutubePlayer(videoUrl: _post!.youtubeUrl!),
                              const SizedBox(height: 12),
                            ] else if (_post!.mediaUrl != null &&
                                _post!.mediaUrl!.isNotEmpty) ...[
                              ClipRRect(
                                borderRadius: BorderRadius.circular(12),
                                child: PostImage(_post!.mediaUrl),
                              ),
                              const SizedBox(height: 12),
                            ],
                            if (_post!.locationName != null &&
                                _post!.locationName!.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              InkWell(
                                onTap: () => openPostLocation(context, _post!),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.location_on,
                                      color: Colors.blue,
                                      size: 14,
                                    ),
                                    const SizedBox(width: 4),
                                    Flexible(
                                      child: Text(
                                        _post!.locationName!,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: Colors.blue,
                                          fontWeight: FontWeight.w600,
                                          decoration: TextDecoration.underline,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 4),
                            ],
                            if (published) const Divider(color: ThemeConfig.divider),
                            if (published) SizedBox(
                              width: double.infinity,
                              child: Wrap(
                                alignment: WrapAlignment.spaceBetween,
                                spacing: 8,
                                children: [
                                  Text(
                                    _label(_post!.likesCount == 1 ? '1 like' : '${_post!.likesCount} likes', '${_post!.likesCount} लाइक्स'),
                                    style: const TextStyle(
                                      color: ThemeConfig.textSecondary,
                                      fontSize: 12,
                                    ),
                                  ),
                                  Text(
                                    _label(_comments.length == 1 ? '1 comment' : '${_comments.length} comments', '${_comments.length} टिप्पणियाँ'),
                                    style: const TextStyle(
                                      color: ThemeConfig.textSecondary,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (published) const SizedBox(height: 8),
                            if (published) SizedBox(
                              width: double.infinity,
                              child: Wrap(
                                alignment: WrapAlignment.spaceEvenly,
                                spacing: 8,
                                children: [
                                  TextButton.icon(
                                    onPressed: _likePending ? null : _toggleLike,
                                    icon: Icon(
                                      _post!.isLiked
                                          ? Icons.thumb_up
                                          : Icons.thumb_up_outlined,
                                      color: _post!.isLiked
                                          ? ThemeConfig.primary
                                          : ThemeConfig.textSecondary,
                                      size: 18,
                                    ),
                                    label: Text(
                                      _label('Like', 'लाइक'),
                                      style: const TextStyle(
                                        color: ThemeConfig.textSecondary,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ),
                                  TextButton.icon(
                                    onPressed: _sharePost,
                                    icon: const Icon(
                                      Icons.share_outlined,
                                      color: ThemeConfig.textSecondary,
                                      size: 18,
                                    ),
                                    label: Text(
                                      _label('Share', 'शेयर'),
                                      style: const TextStyle(
                                        color: ThemeConfig.textSecondary,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (published) ...[
                    const SizedBox(height: 16),

                    // Comments Header
                    Text(
                      _label('Comments', 'टिप्पणियाँ'),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: ThemeConfig.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Comments List
                    if (_commentsLoadError != null)
                      Column(
                        children: [
                          Text(_commentsLoadError!),
                          TextButton(
                            onPressed: _fetchComments,
                            child: Text(_label('Try again', 'फिर से कोशिश करें')),
                          ),
                        ],
                      ),
                    if (_isLoadingComments && _comments.isEmpty)
                      const Center(
                        child: CircularProgressIndicator(
                          color: ThemeConfig.primary,
                        ),
                      )
                    else if (_comments.isEmpty && _commentsLoadError == null)
                      Card(
                        elevation: 0,
                        child: Padding(
                          padding: const EdgeInsets.all(24.0),
                          child: Center(
                            child: Text(
                              _label('No comments yet. Be the first to comment!', 'कोई टिप्पणी नहीं है। पहली टिप्पणी लिखें!'),
                            ),
                          ),
                        ),
                      )
                    else if (_comments.isNotEmpty)
                      ListView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: threaded.length,
                        itemBuilder: (context, index) {
                          final item = threaded[index].item;
                          final isOwn = item['author_id'] == currentUserId;
                          final canDelete = isOwn || canModerate;
                          final isDeleting = _deletingCommentId == item['id'];
                          return Card(
                            margin: EdgeInsets.only(
                              bottom: 8,
                              left: threaded[index].depth * 24.0,
                            ),
                            color: ThemeConfig.surface,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                              side: const BorderSide(color: ThemeConfig.border),
                            ),
                            child: ListTile(
                              title: Text(
                                item['author_name'] ?? _label('Unknown', 'अज्ञात'),
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12,
                                ),
                              ),
                              subtitle: Text(
                                item['content'] ?? '',
                                style: const TextStyle(
                                  color: ThemeConfig.textPrimary,
                                  fontSize: 13,
                                ),
                              ),
                              enabled: !isDeleting,
                              trailing: isDeleting
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : item['id'] is int
                                  ? PopupMenuButton<String>(
                                      icon: const Icon(
                                        Icons.more_vert,
                                        size: 18,
                                        color: ThemeConfig.textHint,
                                      ),
                                      itemBuilder: (_) => [
                                        if (!hasHitLimit)
                                          PopupMenuItem(
                                            enabled: !_commentBusy,
                                            value: 'reply',
                                            child: Text(_label('Reply', 'जवाब दें')),
                                          ),
                                        if (canDelete)
                                          PopupMenuItem(
                                            enabled: !_commentBusy,
                                            value: 'delete',
                                            child: Text(_label('Delete', 'हटाएँ')),
                                          ),
                                        if (!isOwn) ...[
                                          PopupMenuItem(
                                            value: 'report',
                                            child:
                                                Text(_label('Report', 'रिपोर्ट करें')),
                                          ),
                                          PopupMenuItem(
                                            value: 'block',
                                            child: Text(
                                              _label('Block user', 'ब्लॉक करें'),
                                            ),
                                          ),
                                        ],
                                      ],
                                      onSelected: (value) =>
                                          _onCommentMenu(value, item),
                                    )
                                  : null,
                            ),
                          );
                        },
                      ),
                    ],
                  ],
                ),
              ),
            ),

            // Message input bar
            if (published) Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.05),
                    blurRadius: 10,
                    offset: const Offset(0, -5),
                  ),
                ],
              ),
              child: SafeArea(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (hasHitLimit)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8.0),
                        child: Text(
                          _label('This post has reached the limit of 100 comments.', 'टिप्पणियों की अधिकतम सीमा (100) पूरी हो चुकी है।'),
                          style: const TextStyle(
                            color: ThemeConfig.error,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    if (_replyUnavailable)
                      MissingReplyNotice(
                        onContinue: _commentPending ? null : () => _selectReply(null),
                      )
                    else if (_replyTo != null)
                      ReplyingToChip(
                        name: (_replyTo['author_name'] ?? _label('Unknown', 'अज्ञात')).toString(),
                        onCancel: _commentPending
                            ? null
                            : () => _selectReply(null),
                      ),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _commentController,
                            minLines: 1,
                            maxLines: 3,
                            keyboardType: TextInputType.text,
                            inputFormatters: [
                              FilteringTextInputFormatter.singleLineFormatter,
                            ],
                            enabled: !_commentPending &&
                                (!hasHitLimit || _commentController.text.isNotEmpty),
                            readOnly: hasHitLimit,
                            decoration: InputDecoration(
                              hintText: hasHitLimit
                                  ? _label('Limit reached (100)', 'सीमा समाप्त (100)')
                                  : _label('Write a comment...', 'टिप्पणी लिखें...'),
                              hintStyle: const TextStyle(
                                color: ThemeConfig.textHint,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(30),
                              ),
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 8,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        CircleAvatar(
                          backgroundColor: hasHitLimit || _commentBusy || _replyUnavailable
                              ? Colors.grey
                              : ThemeConfig.primary,
                          child: IconButton(
                            tooltip: _replyTo == null
                                ? _label('Send comment', 'टिप्पणी भेजें')
                                : _label('Send reply', 'जवाब भेजें'),
                            icon: const Icon(Icons.send, color: Colors.white),
                            onPressed: hasHitLimit || _commentBusy || _replyUnavailable
                                ? null
                                : _submitComment,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
