import 'post_detail_screen.dart';
import '../feed_search.dart';
import '../widgets/directory_app_bar.dart';
import 'package:firebase_auth/firebase_auth.dart' show FirebaseAuth;
import 'package:dio/dio.dart' show DioException;
import 'package:flutter/material.dart';
import 'post_deletion.dart';
import 'poll_validation.dart';
import '../../services/share_text.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../config/app_links.dart';
import '../../config/theme_config.dart';
import '../../providers/news_provider.dart';
import '../../providers/home_provider.dart';
import '../../providers/auth_provider.dart';
import '../../models/post_model.dart';
import 'post_date.dart';
import '../../services/api_client.dart';
import 'comment_pages.dart';
import 'comment_thread.dart';
import '../../services/api_error.dart';
import '../widgets/inline_youtube_player.dart';
import '../widgets/post_author_avatar.dart';
import '../widgets/post_content_view.dart';
import '../widgets/post_location_link.dart';
import '../widgets/post_image_fallback.dart';
import '../widgets/poll_view.dart';
import 'create_post_screen.dart';
import 'block_user_action.dart';
import 'report_content_sheet.dart';

class NewsScreen extends StatelessWidget {
  const NewsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final uid = context.select<AuthProvider, String?>(
      (auth) => auth.firebaseUser?.uid,
    );
    return _AccountNewsScreen(key: ValueKey(uid), uid: uid);
  }
}

class _AccountNewsScreen extends StatefulWidget {
  const _AccountNewsScreen({required super.key, required this.uid});

  final String? uid;

  @override
  State<_AccountNewsScreen> createState() => _NewsScreenState();
}

class _NewsScreenState extends State<_AccountNewsScreen> {
  bool _showDrafts = false;
  List<PostModel> _drafts = [];
  int _draftsVersion = 0;
  bool _isLoadingDrafts = false;
  int _draftRequest = 0;
  int _draftPage = 0;
  bool _moreDrafts = false;
  bool _loadingMoreDrafts = false;
  bool? _failedDraftAppend;
  final Set<int> _pendingBookmarks = {};
  final Set<int> _pendingPostMenuUpdates = {};

  String _t(BuildContext context, String hi, String en) {
    return Localizations.localeOf(context).languageCode == 'en' ? en : hi;
  }

  bool _isMemberOrAdmin(String? role) {
    return role == 'member' || role == 'admin' || role == 'superadmin';
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final newsProvider = context.read<NewsProvider>();
      newsProvider.loadSavedPosts();
      await newsProvider.loadCachedNewsFeed();
      newsProvider.fetchNewsFeed();
    });
  }

  Future<void> _fetchDrafts({bool append = false}) async {
    if (!mounted) return;
    final uid = widget.uid;
    if (uid == null || FirebaseAuth.instance.currentUser?.uid != uid) return;
    if (append && (_isLoadingDrafts || _loadingMoreDrafts || !_moreDrafts)) {
      return;
    }
    final request = ++_draftRequest;
    bool isCurrent() => mounted &&
        request == _draftRequest &&
        FirebaseAuth.instance.currentUser?.uid == uid;
    final page = append ? _draftPage + 1 : 1;
    final version = context.read<NewsProvider>().publicationVersion;
    setState(() {
      _isLoadingDrafts = !append;
      _loadingMoreDrafts = append;
      _failedDraftAppend = null;
    });
    try {
      final response = await ApiClient().dio.get(
        '/api/v1/posts/drafts',
        options: ApiClient.forUser(uid),
        queryParameters: {'page': page},
      );
      if (!isCurrent()) return;
      final items = response.data['items'] as List;
      final pages = response.data['total_pages'] as int;
      final posts = <int, PostModel>{
        if (append) for (final post in _drafts) post.id: post,
      };
      for (final item in items) {
        final post = PostModel.fromJson(item);
        posts[post.id] = post;
      }
      setState(() {
        _drafts = posts.values.toList();
        if (!append) _draftsVersion = version;
        _draftPage = page;
        _moreDrafts = page < pages;
      });
    } catch (_) {
      if (!isCurrent()) return;
      setState(() => _failedDraftAppend = append);
    } finally {
      if (mounted && request == _draftRequest) {
        setState(() {
          _isLoadingDrafts = false;
          _loadingMoreDrafts = false;
        });
      }
    }
  }

  Future<void> _onTabChanged(bool showDrafts) async {
    setState(() {
      _showDrafts = showDrafts;
    });
    if (showDrafts) {
      await _fetchDrafts();
    } else {
      await context.read<NewsProvider>().fetchNewsFeed();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ThemeConfig.background,
      appBar: directoryAppBar(
        context,
        _t(context, 'समाज फीड', 'Community Feed'),
        actions: [
          if (!_showDrafts)
            SearchButton(search: FeedSearch(
              path: '/api/v1/posts/feed',
              hint: _t(context, 'पोस्ट खोजें', 'Search posts'),
              isVisible: (context, row) {
                final news = context.watch<NewsProvider>();
                final authorId = int.tryParse(row['author_id'].toString()) ?? 0;
                return !news.isDeleted(row['id'] as int) &&
                    !news.isBlocked(authorId);
              },
              itemBuilder: (context, row, query) {
                final post = PostModel.fromJson(row);
                return ListTile(
                  title: Text(post.authorName ?? ''),
                  subtitle: Text(searchPreview(post.textContent ?? '', query), maxLines: 4,
                      overflow: TextOverflow.ellipsis),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => PostDetailScreen(postId: post.id),
                  )),
                );
              },
            )),
        ],
        backgroundColor: Colors.transparent,
        centerTitle: false,
      ),
      body: Consumer<AuthProvider>(
        builder: (context, authProvider, child) {
          final role = authProvider.currentUserModel?.role;
          return Column(
            children: [
              // Toggle Tabs
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16.0,
                  vertical: 8.0,
                ),
                child: Row(
                  children: [
                    _buildTabButton(
                      label: _t(context, 'सभी पोस्ट', 'All Posts'),
                      active: !_showDrafts,
                      onTap: () => _onTabChanged(false),
                    ),
                    if (_isMemberOrAdmin(role)) ...[
                      const SizedBox(width: 8),
                      _buildTabButton(
                        label: _t(context, 'मेरे ड्राफ्ट', 'My Drafts'),
                        active: _showDrafts,
                        onTap: () => _onTabChanged(true),
                      ),
                    ],
                  ],
                ),
              ),
              const Divider(height: 1, color: ThemeConfig.divider),
              const SizedBox(height: 8),

              // Main Feed List
              Expanded(
                child: _showDrafts ? _buildDraftsList() : _buildPublicFeedList(),
              ),
            ],
          );
        },
      ),
      floatingActionButton: Consumer<AuthProvider>(
        builder: (context, authProvider, child) {
          final role = authProvider.currentUserModel?.role;
          if (role == 'member' || role == 'admin' || role == 'superadmin') {
            return FloatingActionButton.extended(
              onPressed: () => _openEditor(),
              backgroundColor: ThemeConfig.primary,
              icon: const Icon(Icons.add, color: Colors.white, size: 18),
              label: Text(
                _t(context, 'पोस्ट', 'Post'),
                style: const TextStyle(color: Colors.white, fontSize: 13),
              ),
            );
          }
          return const SizedBox.shrink();
        },
      ),
    );
  }

  Widget _buildTabButton({
    required String label,
    required bool active,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: Semantics(
        selected: active,
        child: TextButton(
          onPressed: onTap,
          style: TextButton.styleFrom(
            minimumSize: const Size(0, 48),
            padding: const EdgeInsets.symmetric(vertical: 10),
            backgroundColor: active ? ThemeConfig.primary : ThemeConfig.surface,
            foregroundColor: active ? Colors.white : ThemeConfig.textSecondary,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(
                color: active ? ThemeConfig.primary : ThemeConfig.border,
              ),
            ),
            textStyle: const TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 11.5,
            ),
          ),
          child: Text(label, textAlign: TextAlign.center),
        ),
      ),
    );
  }

  Widget _buildPublicFeedList() {
    return Consumer<NewsProvider>(
      builder: (context, newsProvider, child) {
        final posts = newsProvider.trendingPosts;
        final error = newsProvider.errorFor(
          Localizations.localeOf(context).languageCode == 'en',
        );
        if (newsProvider.isLoading && posts.isEmpty) {
          return const Center(
            child: CircularProgressIndicator(color: ThemeConfig.primary),
          );
        }

        if (posts.isEmpty && !newsProvider.hasMore) {
          return RefreshIndicator(
            onRefresh: () => newsProvider.fetchNewsFeed(),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(24),
              children: [
                const SizedBox(height: 160),
                if (error != null)
                  _buildFeedError(context, newsProvider, error)
                else
                  Center(
                    child: Text(
                      _t(context, 'कोई पोस्ट नहीं मिली।', 'No posts found.'),
                      style: const TextStyle(color: ThemeConfig.textSecondary),
                    ),
                  ),
              ],
            ),
          );
        }

        return RefreshIndicator(
          onRefresh: () => newsProvider.fetchNewsFeed(),
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(0, 8, 0, 80),
            physics: const AlwaysScrollableScrollPhysics(),
            itemCount: posts.length +
                (error != null ? 1 : 0) +
                (newsProvider.hasMore ? 1 : 0),
            itemBuilder: (context, index) {
              if (error != null) {
                if (index == 0) return _buildFeedError(context, newsProvider, error);
                index -= 1;
              }
              if (index == posts.length) {
                return _buildFeedPagination(context, newsProvider);
              }
              final post = posts[index];
              return _buildPostCard(post, isTrending: index < 3);
            },
          ),
        );
      },
    );
  }

  Widget _buildFeedPagination(BuildContext context, NewsProvider provider) {
    if (provider.isLoadingMore) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(16),
          child: CircularProgressIndicator(color: ThemeConfig.primary),
        ),
      );
    }

    return Center(
      child: TextButton(
        onPressed: provider.isLoading ? null : provider.loadMore,
        child: Text(
          provider.hasLoadMoreError
              ? _t(context, 'और पोस्ट लोड नहीं हुईं। फिर कोशिश करें',
                  'Could not load more posts. Retry')
              : _t(context, 'और पोस्ट देखें', 'Load more posts'),
        ),
      ),
    );
  }

  Widget _buildFeedError(
    BuildContext context,
    NewsProvider newsProvider,
    String message,
  ) {
    return Column(
      children: [
        Text(
          message,
          textAlign: TextAlign.center,
        ),
        TextButton(
          onPressed: newsProvider.fetchNewsFeed,
          child: Text(_t(context, 'फिर से कोशिश करें', 'Retry')),
        ),
      ],
    );
  }

  Widget _buildDraftsList() {
    if (_isLoadingDrafts) {
      return const Center(
        child: CircularProgressIndicator(color: ThemeConfig.primary),
      );
    }

    final news = context.watch<NewsProvider>();
    final drafts = _drafts
        .where((post) => !news.isDeleted(post.id) &&
            !news.publishedSince(post.id, _draftsVersion))
        .toList();
    if (drafts.isEmpty && !_moreDrafts && _failedDraftAppend == null) {
      return RefreshIndicator(
        onRefresh: _fetchDrafts,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(24),
          children: [
            const SizedBox(height: 160),
            Center(
              child: Text(
                _t(context, 'कोई ड्राफ्ट पोस्ट नहीं मिली।', 'No drafts found.'),
                style: const TextStyle(color: ThemeConfig.textSecondary),
              ),
            ),
          ],
        ),
      );
    }

    final failedAppend = _failedDraftAppend;
    final refreshFailed = failedAppend == false;
    return RefreshIndicator(
      onRefresh: _fetchDrafts,
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(0, 8, 0, 80),
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: drafts.length + (_moreDrafts || failedAppend != null ? 1 : 0),
        itemBuilder: (context, index) {
          if (failedAppend != null &&
              index == (refreshFailed ? 0 : drafts.length)) {
            return Column(
              children: [
                Text(
                  _t(context, 'ड्राफ्ट लोड नहीं हो सके।', 'Could not load drafts.'),
                  textAlign: TextAlign.center,
                ),
                TextButton(
                  onPressed: () => _fetchDrafts(append: failedAppend),
                  child: Text(_t(context, 'फिर से कोशिश करें', 'Retry')),
                ),
              ],
            );
          }
          if (refreshFailed) index -= 1;
          if (index == drafts.length) {
            if (_loadingMoreDrafts) {
              return const Center(child: CircularProgressIndicator());
            }
            return Center(
              child: TextButton(
                onPressed: () => _fetchDrafts(append: true),
                child: Text(_t(context, 'और ड्राफ्ट देखें', 'Load more drafts')),
              ),
            );
          }
          final post = drafts[index];
          return _buildPostCard(post, isTrending: false);
        },
      ),
    );
  }

  Future<void> _toggleBookmark(PostModel post) async {
    if (_pendingBookmarks.contains(post.id)) return;
    setState(() => _pendingBookmarks.add(post.id));

    try {
      final isSaved = await context.read<NewsProvider>().toggleSavePost(post);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(switch (isSaved) {
            true => _t(context, 'पोस्ट सेव की गई।', 'Post saved.'),
            false => _t(context, 'पोस्ट सेव की गई सूची से हटाई गई।', 'Post removed from saved posts.'),
            null => _t(context, 'सेव की गई पोस्ट अपडेट नहीं हो सकी।', 'Could not update saved posts.'),
          }),
          duration: const Duration(seconds: 1),
        ),
      );
    } finally {
      if (mounted) setState(() => _pendingBookmarks.remove(post.id));
    }
  }

  Widget _buildPostCard(PostModel post, {required bool isTrending}) {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    final pending = _pendingLikes[(uid, post.id)];
    final isLiked = pending?.liked ?? post.isLiked;
    final likesCount = pending?.count ?? post.likesCount;
    final currentUserId = context.read<AuthProvider>().currentUserModel?.id;
    final isAuthor = post.authorId == currentUserId;
    final isBookmarked = context.watch<NewsProvider>().isPostSaved(post.id);

    return Container(
      decoration: BoxDecoration(
        color: Colors.transparent,
        border: Border(
          bottom: BorderSide(
            color: isTrending
                ? ThemeConfig.error.withOpacity(0.4)
                : ThemeConfig.divider,
            width: isTrending ? 1.5 : 0.8,
          ),
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
            if (post.isPinned) ...[
              Row(
                children: [
                  const Icon(Icons.push_pin, color: Colors.orange, size: 14),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      _t(context, 'पिन की गई पोस्ट', 'Pinned post'),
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
            ] else if (isTrending) ...[
              Row(
                children: [
                  const Icon(
                    Icons.local_fire_department,
                    color: ThemeConfig.error,
                    size: 16,
                  ),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      _t(context, 'लोकप्रिय पोस्ट', 'Trending post'),
                      style: const TextStyle(
                        color: ThemeConfig.error,
                        fontWeight: FontWeight.bold,
                        fontSize: 11,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
            ],

            // Author Info Header
            Row(
              children: [
                PostAuthorAvatar(post.authorPhoto),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              post.authorName ?? _t(context, 'अज्ञात', 'Unknown'),
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (post.communityName != null && post.communityName!.isNotEmpty) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: ThemeConfig.primary.withOpacity(0.1),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                post.communityName!,
                                style: const TextStyle(
                                  color: ThemeConfig.primary,
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      PostDate(
                        post.createdAt,
                        draftLabel: post.isDraft
                            ? _t(context, 'ड्राफ्ट मोड', 'Draft')
                            : null,
                      ),
                    ],
                  ),
                ),

                // Author/Admin options popup menu
                Builder(
                  builder: (context) {
                    final isAdmin =
                        context.read<AuthProvider>().currentUserModel?.role ==
                        'admin';
                    return PopupMenuButton<String>(
                        key: ValueKey((uid, post.id)),
                        enabled: uid != null && !_pendingPostMenuUpdates.contains(post.id),
                        onSelected: (val) => _handlePostMenuOption(val, post, uid),
                        icon: const Icon(
                          Icons.more_vert,
                          color: ThemeConfig.textSecondary,
                        ),
                        itemBuilder: (context) => [
                          if (post.isDraft && isAuthor)
                            PopupMenuItem(
                              value: 'publish',
                              child: Text(_t(context, 'प्रकाशित करें', 'Publish')),
                            ),
                          if (isAuthor)
                            PopupMenuItem(
                              value: 'edit',
                              child: Text(_t(context, 'संपादित करें', 'Edit')),
                            ),
                          if (isAdmin)
                            PopupMenuItem(
                              value: 'pin',
                              child: Text(
                                post.isPinned
                                    ? _t(context, 'अनपिन करें', 'Unpin')
                                    : _t(context, 'पिन करें', 'Pin'),
                              ),
                            ),
                          if (isAuthor || isAdmin)
                            PopupMenuItem(
                              value: 'delete',
                              child: Text(
                                _t(context, 'हटाएं', 'Delete'),
                                style: const TextStyle(color: ThemeConfig.error),
                              ),
                            ),
                          if (!isAuthor)
                            PopupMenuItem(
                              value: 'report',
                              child: Text(_t(context, 'रिपोर्ट करें', 'Report')),
                            ),
                          if (!isAuthor)
                            PopupMenuItem(
                              value: 'block',
                              child: Text(_t(context, 'ब्लॉक करें', 'Block user')),
                            ),
                        ],
                      );
                  },
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Text Content (polls render their text inside PollView)
            if (post.textContent != null && post.textContent!.isNotEmpty) ...[
              Builder(
                builder: (context) {
                  final (:title, :body) = post.contentParts;
                  if (title != null) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: ThemeConfig.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 8),
                        PostContentView(
                          text: body,
                          style: const TextStyle(
                            fontSize: 14,
                            color: ThemeConfig.textSecondary,
                            height: 1.45,
                          ),
                        ),
                      ],
                    );
                  } else {
                    return PostContentView(
                      text: body,
                      style: const TextStyle(
                        fontSize: 14,
                        color: ThemeConfig.textPrimary,
                        height: 1.45,
                      ),
                    );
                  }
                },
              ),
              const SizedBox(height: 12),
            ],

            // Video Player
            if (post.youtubeUrl != null && post.youtubeUrl!.isNotEmpty) ...[
              InlineYoutubePlayer(videoUrl: post.youtubeUrl!),
              const SizedBox(height: 12),
            ]
            // Image Content
            else if (post.mediaUrl != null && post.mediaUrl!.isNotEmpty) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: PostImage(post.mediaUrl),
              ),
              const SizedBox(height: 12),
            ],

            if (post.postType == 'poll') ...[
              PollView(key: ValueKey(post.id), post: post),
              const SizedBox(height: 12),
            ],

            Builder(
              builder: (context) {
                final hasLocation = post.locationName != null && post.locationName!.isNotEmpty;
                final text = post.textContent ?? '';
                final hashtagRegex = RegExp(r'#\w+');
                final hashtags = hashtagRegex.allMatches(text).map((m) => m.group(0)!).toList();
                
                if (!hasLocation && hashtags.isEmpty) return const SizedBox.shrink();
                
                return Padding(
                  padding: const EdgeInsets.only(top: 12.0),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (hasLocation)
                        InkWell(
                          onTap: () => openPostLocation(context, post),
                          borderRadius: BorderRadius.circular(16),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            decoration: BoxDecoration(
                              color: Colors.orange.shade50.withOpacity(0.4),
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.location_on_outlined, color: Colors.brown, size: 14),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    post.locationName!,
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: Colors.brown.shade800,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ...hashtags.map((tag) {
                        return Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color: Colors.orange.shade50.withOpacity(0.4),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Text(
                            tag,
                            style: TextStyle(
                              fontSize: 11,
                              color: Colors.brown.shade800,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        );
                      }),
                    ],
                  ),
                );
              }
            ),

            const SizedBox(height: 12),

            // Likes/Comments indicators
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 28,
                      height: 18,
                      child: Stack(
                        children: [
                          Positioned(
                            left: 0,
                            child: Container(
                              padding: const EdgeInsets.all(1),
                              decoration: const BoxDecoration(
                                color: Colors.white,
                                shape: BoxShape.circle,
                              ),
                              child: const CircleAvatar(
                                radius: 7,
                                backgroundColor: Colors.blue,
                                child: Icon(
                                  Icons.thumb_up,
                                  size: 7,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                          Positioned(
                            left: 9,
                            child: Container(
                              padding: const EdgeInsets.all(1),
                              decoration: const BoxDecoration(
                                color: Colors.white,
                                shape: BoxShape.circle,
                              ),
                              child: const CircleAvatar(
                                radius: 7,
                                backgroundColor: Colors.red,
                                child: Icon(
                                  Icons.favorite,
                                  size: 7,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '$likesCount',
                      style: const TextStyle(
                        color: ThemeConfig.textSecondary,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                Text(
                  _t(
                    context,
                    '${post.commentsCount} टिप्पणियाँ',
                    post.commentsCount == 1 ? '1 comment' : '${post.commentsCount} comments',
                  ),
                  style: const TextStyle(
                    color: ThemeConfig.textSecondary,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
            if (!post.isDraft) const SizedBox(height: 12),

            // Action Buttons
            if (!post.isDraft) Wrap(
              alignment: WrapAlignment.spaceEvenly,
              children: [
                // Like Button
                TextButton.icon(
                  onPressed: pending != null
                      ? null
                      : () => _toggleLike(post.id),
                  icon: Icon(
                    isLiked ? Icons.thumb_up : Icons.thumb_up_outlined,
                    color: isLiked ? ThemeConfig.primary : ThemeConfig.textSecondary,
                    size: 18,
                  ),
                  label: Text(
                    _t(context, 'लाइक', 'Like'),
                    style: TextStyle(
                      color: isLiked ? ThemeConfig.primary : ThemeConfig.textSecondary,
                      fontSize: 11,
                      fontWeight: isLiked ? FontWeight.bold : FontWeight.normal,
                    ),
                  ),
                ),
                // Comment Button
                TextButton.icon(
                  onPressed: () => _showCommentsSheet(post),
                  icon: const Icon(
                    Icons.chat_bubble_outline,
                    color: ThemeConfig.textSecondary,
                    size: 18,
                  ),
                  label: Text(
                    _t(context, 'टिप्पणी', 'Comment'),
                    style: const TextStyle(
                      color: ThemeConfig.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                ),
                // Share Button
                TextButton.icon(
                  onPressed: () => _sharePost(post.id),
                  icon: const Icon(
                    Icons.share_outlined,
                    color: ThemeConfig.textSecondary,
                    size: 18,
                  ),
                  label: Text(
                    _t(context, 'शेयर', 'Share'),
                    style: const TextStyle(
                      color: ThemeConfig.textSecondary,
                      fontSize: 11,
                    ),
                  ),
                ),
                // Save Button
                TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: ThemeConfig.textSecondary,
                  ),
                  onPressed: _pendingBookmarks.contains(post.id)
                      ? null
                      : () => _toggleBookmark(post),
                  icon: Icon(
                    isBookmarked ? Icons.bookmark : Icons.bookmark_border,
                    size: 18,
                  ),
                  label: Text(
                    isBookmarked
                        ? _t(context, 'सेव से हटाएँ', 'Unsave')
                        : _t(context, 'सेव करें', 'Save'),
                    style: const TextStyle(fontSize: 11),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
  }

  void _handlePostMenuOption(String option, PostModel post, String? uid) async {
    if (uid == null || uid != FirebaseAuth.instance.currentUser?.uid) return;
    if (_pendingPostMenuUpdates.contains(post.id)) return;
    if (option == 'report') {
      await showReportContentSheet(context, postId: post.id);
      return;
    }
    if (option == 'block') {
      final newsProvider = context.read<NewsProvider>();
      final blocked = await confirmAndBlockUser(
        context,
        userId: post.authorId,
        userName: post.authorName,
      );
      if (blocked && uid == FirebaseAuth.instance.currentUser?.uid) {
        newsProvider.removePostsByAuthor(post.authorId);
      }
      return;
    }
    if (option == 'publish' || option == 'delete') {
      final newsProvider = context.read<NewsProvider>();
      setState(() => _pendingPostMenuUpdates.add(post.id));
      try {
        final isPublish = option == 'publish';
        if (isPublish) {
          if (post.postType == 'poll' &&
              hasInvalidPollOptions(context, post.pollOptions)) return;
          final confirmed = await confirmDraftPublication(context);
          if (!mounted || !confirmed) return;
        } else {
          final confirmed = await confirmPostDeletion(context, isDraft: post.isDraft);
          if (!mounted || !confirmed) return;
        }
        if (uid != FirebaseAuth.instance.currentUser?.uid) return;
        final homeProvider = context.read<HomeProvider>();
        final success = isPublish
            ? await newsProvider.publishDraft(post.id)
            : await newsProvider.deletePost(post.id, communityId: post.communityId);
        if (uid != FirebaseAuth.instance.currentUser?.uid) return;
        if (success && !isPublish) homeProvider.removePostLocally(post.id);
        if (!mounted) return;

        final String message;
        if (isPublish) {
          message = draftPublicationMessage(context, success: success);
        } else {
          message = postDeletionMessage(
            context,
            isDraft: post.isDraft,
            success: success,
          );
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(message),
            backgroundColor: success ? ThemeConfig.success : ThemeConfig.error,
          ),
        );
        if (success) {
          await _onTabChanged(_showDrafts);
        }
      } finally {
        if (mounted) setState(() => _pendingPostMenuUpdates.remove(post.id));
      }
    } else if (option == 'pin') {
      setState(() => _pendingPostMenuUpdates.add(post.id));
      try {
        bool success;
        try {
          final response = await ApiClient().dio.put(
            '/api/v1/posts/${post.id}',
            options: ApiClient.forUser(uid),
            data: {'is_pinned': !post.isPinned},
          );
          success = response.statusCode == 200;
        } catch (_) {
          success = false;
        }
        if (!mounted || uid != FirebaseAuth.instance.currentUser?.uid) return;
        final message = switch ((success, post.isPinned)) {
          (true, true) => _t(context, 'पोस्ट को अनपिन कर दिया गया है।', 'Post unpinned.'),
          (true, false) => _t(context, 'पोस्ट को पिन कर दिया गया है।', 'Post pinned.'),
          (false, true) => _t(context, 'पोस्ट अनपिन नहीं हो सकी।', 'Could not unpin post.'),
          (false, false) => _t(context, 'पोस्ट पिन नहीं हो सकी।', 'Could not pin post.'),
        };
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(message),
            backgroundColor: success ? ThemeConfig.success : ThemeConfig.error,
          ),
        );
        if (success) await _onTabChanged(_showDrafts);
      } finally {
        if (mounted) setState(() => _pendingPostMenuUpdates.remove(post.id));
      }
    } else if (option == 'edit') {
      await _openEditor(post);
    }
  }

  Future<void> _openEditor([PostModel? post]) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    final published = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => CreatePostScreen(postToEdit: post)),
    );
    // Both save paths refresh the public feed in NewsProvider.
    if (uid != FirebaseAuth.instance.currentUser?.uid) return;
    if (!mounted || published == null || !_showDrafts) return;
    if (!published || post?.isDraft == true) await _fetchDrafts();
  }

  final _pendingLikes = <(String?, int), ({bool liked, int count})>{};

  void _toggleLike(int postId) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    final pendingKey = (uid, postId);
    if (uid == null || _pendingLikes.containsKey(pendingKey)) return;
    final newsProvider = context.read<NewsProvider>();
    final homeProvider = context.read<HomeProvider>();
    final index = newsProvider.trendingPosts.indexWhere((p) => p.id == postId);
    if (index == -1) return;

    final post = newsProvider.trendingPosts[index];
    final updateNewsLike = newsProvider.likeUpdater(post);
    final communityKey = NewsProvider.communityPostsKey(post.communityId);
    setState(() {
      _pendingLikes[pendingKey] = (
        liked: !post.isLiked,
        count: post.likesCount + (post.isLiked ? -1 : 1),
      );
    });

    try {
      final response = await newsProvider.togglePostLike(uid, postId);
      if (response.statusCode != 200 || response.data == null) {
        throw const FormatException('Invalid like response');
      }
      final newLikesCount = int.tryParse(response.data['likes_count'].toString());
      final action = response.data['action'];
      if (newLikesCount == null || newLikesCount < 0 ||
          (action != 'liked' && action != 'unliked')) {
        throw const FormatException('Invalid like response');
      }
      if (uid != FirebaseAuth.instance.currentUser?.uid) return;
      newsProvider.cacheCommunityLike(
        communityKey,
        post.id,
        post.communityId,
        isLiked: action == 'liked',
        likesCount: newLikesCount,
      );
      updateNewsLike(action == 'liked', newLikesCount);
      homeProvider.toggleLikeLocally(
        postId,
        isLiked: action == 'liked',
        likesCount: newLikesCount,
      );
    } catch (error) {
      if (!mounted || uid != FirebaseAuth.instance.currentUser?.uid) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(apiFailureText(context, error) ??
              _t(context, 'पोस्ट की पसंद बदलने में विफल। फिर से कोशिश करें।', 'Could not update like. Try again.')),
          backgroundColor: ThemeConfig.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _pendingLikes.remove(pendingKey));
    }
  }

  void _sharePost(int postId) {
    final postLink = 'maruprajapat://posts/$postId';
    final textToShare = _t(
      context,
      'इस बेहतरीन पोस्ट को श्री मारू प्रजापत समाज ऐप पर देखें!\n\nपोस्ट लिंक: $postLink\nऐप डाउनलोड करें: $playStoreUrl',
      'Check out this post on the Shri Maru Prajapat Samaj app!\n\nPost link: $postLink\nDownload the app: $playStoreUrl',
    );
    shareText(context, textToShare);
  }

  void _showCommentsSheet(PostModel post) {
    showModalBottomSheet(
      context: context,
      // Native drag dismisses directly, bypassing the comment draft guard.
      enableDrag: false,
      showDragHandle: false,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom,
          ),
          child: CommentsSheetContent(post: post),
        );
      },
    );
  }
}

// Comments sheet dialog view
class CommentsSheetContent extends StatefulWidget {
  final PostModel post;
  final VoidCallback? onCommentsChanged;
  const CommentsSheetContent({
    super.key,
    required this.post,
    this.onCommentsChanged,
  });

  @override
  State<CommentsSheetContent> createState() => _CommentsSheetContentState();
}

class _CommentsSheetContentState extends State<CommentsSheetContent> {
  final List<dynamic> _comments = [];
  bool _isLoading = false;
  bool _commentPending = false;
  int _commentRequestId = 0;
  int? _deletingCommentId;
  bool get _commentBusy => _commentPending || _deletingCommentId != null;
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

  String? _error;
  String? _actionError;
  final _commentUid = FirebaseAuth.instance.currentUser?.uid;
  final _authChanges = FirebaseAuth.instance.authStateChanges();
  final _commentController = TextEditingController();

  String _t(BuildContext context, String hi, String en) {
    return Localizations.localeOf(context).languageCode == 'en' ? en : hi;
  }

  @override
  void initState() {
    super.initState();
    _fetchComments();
  }

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  Future<void> _fetchComments() async {
    final requestId = ++_commentRequestId;
    bool isCurrent() =>
        mounted &&
        requestId == _commentRequestId &&
        _commentUid == FirebaseAuth.instance.currentUser?.uid;
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final comments = await fetchCommentPages(
        widget.post.id,
        _commentUid,
        isCurrent,
      );
      if (!isCurrent() || comments == null) return;
      removeBlockedComments(comments, context.read<NewsProvider>().isBlocked);
      setState(() {
        _comments
          ..clear()
          ..addAll(comments);
        if (_replyTo != null &&
            !_comments.any((comment) => comment['id'] == _replyTo['id'])) {
          _loseReplyTarget();
        }
      });
    } catch (error) {
      if (!isCurrent()) return;
      setState(() {
        _error = apiFailureText(context, error) ??
            _t(context, 'टिप्पणियाँ लोड नहीं हो सकीं।', 'Could not load comments.');
      });
    } finally {
      if (mounted && requestId == _commentRequestId) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _submitComment() async {
    if (_commentBusy || _replyUnavailable) return;
    final text = _commentController.text.trim();
    if (text.isEmpty) return;

    if (_comments.length >= 100) {
      setState(() {
        _actionError = _t(context, 'एक पोस्ट पर अधिकतम 100 टिप्पणियाँ ही जोड़ी जा सकती हैं।', 'Each post can have up to 100 comments.');
      });
      return;
    }

    final news = context.read<NewsProvider>();
    final home = context.read<HomeProvider>();
    final postId = widget.post.id;
    final onChanged = widget.onCommentsChanged;
    final post = widget.post;
    final uid = _commentUid;
    if (uid == null || uid != FirebaseAuth.instance.currentUser?.uid) return;
    final updateCounts = news.commentCountUpdater(post);
    setState(() {
      _actionError = null;
      _commentPending = true;
    });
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
        home.incrementCommentCountLocally(postId);
        onChanged?.call();
        if (!mounted) return;
        _commentController.clear();
        _selectReply(null);
        _fetchComments();
      }
    } catch (e) {
      if (!mounted || uid != FirebaseAuth.instance.currentUser?.uid) return;
      setState(() {
        _actionError = apiFailureText(context, e) ??
            _t(context, 'टिप्पणी जोड़ने में त्रुटि', 'Could not add comment');
      });
      // A reply target may have disappeared or the thread may be full.
      if (e is DioException && e.response?.statusCode == 400) {
        await _fetchComments();
      }
    } finally {
      if (mounted) setState(() => _commentPending = false);
    }
  }

  Future<void> _confirmDeleteComment(dynamic item) async {
    final commentId = item['id'] as int?;
    if (commentId == null || _commentBusy) return;
    final uid = _commentUid;
    if (uid == null || uid != FirebaseAuth.instance.currentUser?.uid) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        title: Text(_t(dialogContext, 'टिप्पणी हटाएँ?', 'Delete comment?')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_t(
              dialogContext,
              'यह टिप्पणी और इसके सभी जवाब हटा दिए जाएँगे।',
              'This comment and all replies to it will be deleted.',
            )),
            const Divider(height: 24),
            Text(
              item['author_name'] ?? _t(dialogContext, 'अज्ञात', 'Unknown'),
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            Text(item['content'] ?? ''),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(_t(dialogContext, 'रद्द करें', 'Cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(
              _t(dialogContext, 'हटाएँ', 'Delete'),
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

    final failText = _t(context, 'टिप्पणी हटाने में त्रुटि', 'Could not delete comment');
    final news = context.read<NewsProvider>();
    final home = context.read<HomeProvider>();
    final postId = widget.post.id;
    final onChanged = widget.onCommentsChanged;
    final post = widget.post;
    final updateCounts = news.commentCountUpdater(post);
    setState(() {
      _actionError = null;
      _deletingCommentId = commentId;
    });
    try {
      await ApiClient().dio.delete(
        '/api/v1/posts/$postId/comments/$commentId',
        options: ApiClient.forUser(uid),
      );
      if (uid != FirebaseAuth.instance.currentUser?.uid) return;
      final removed = commentWithReplyIds(_comments, commentId);
      updateCounts(-removed.length);
      home.decrementCommentCountLocally(postId, removed.length);
      onChanged?.call();
      if (!mounted) return;
      setState(() {
        _comments.removeWhere((c) => removed.contains(c['id']));
        if (removed.contains(_replyTo?['id'])) _loseReplyTarget();
      });
      // Supersede any refresh that could still return the deleted thread.
      if (_isLoading) _fetchComments();
    } catch (e) {
      if (!mounted || uid != FirebaseAuth.instance.currentUser?.uid) return;
      setState(() => _actionError = apiFailureText(context, e) ?? failText);
      if (e is DioException && e.response?.statusCode == 404) {
        await _fetchComments();
      }
    } finally {
      if (mounted) setState(() => _deletingCommentId = null);
    }
  }

  Future<void> _onPop(bool didPop, Object? result) async {
    if (didPop || _commentPending) return;
    final discard = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        scrollable: true,
        title: Text(_t(context, 'टिप्पणी छोड़ें?', 'Discard comment?')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: Text(_t(context, 'संपादन जारी रखें', 'Keep editing')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(_t(context, 'छोड़ें', 'Discard')),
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
            _t(context, 'खाता बदल गया। टिप्पणियाँ फिर खोलें।', 'Account changed. Reopen comments.'),
          );
          return SafeArea(child: Padding(padding: const EdgeInsets.all(24), child: message));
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
      child: SafeArea(top: false, child: _buildContent(context)),
    );
  }

  Widget _buildContent(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        // Keep the composer visible when the keyboard leaves little room.
        reverse: true,
        primary: false,
        child: _buildSheet(context, constraints.maxHeight),
      ),
    );
  }

  Widget _buildSheet(BuildContext context, double availableHeight) {
    final listHeight = (availableHeight - 220.0).clamp(80.0, 250.0).toDouble();
    final hasHitLimit = _comments.length >= 100;
    final threaded = threadComments(_comments);
    final currentUser = context.read<AuthProvider>().currentUserModel;
    final canModerate =
        currentUser?.role == 'admin' || currentUser?.role == 'superadmin';

    return Padding(
      padding: const EdgeInsets.all(20.0),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  _t(context, 'टिप्पणियाँ (${_comments.length}/100)', 'Comments (${_comments.length}/100)'),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              IconButton(
                tooltip: _t(context, 'टिप्पणियाँ बंद करें', 'Close comments'),
                icon: const Icon(Icons.close),
                onPressed: _commentPending ? null : () => Navigator.maybePop(context),
              ),
            ],
          ),
          const Divider(),

          if (_error case final error?)
            Row(
              children: [
                Expanded(
                  child: Text(
                    error,
                    style: const TextStyle(color: ThemeConfig.textSecondary),
                  ),
                ),
                TextButton(
                  onPressed: _fetchComments,
                  child: Text(_t(context, 'फिर से कोशिश करें', 'Retry')),
                ),
              ],
            ),
          if (_isLoading && _comments.isEmpty)
            const SizedBox(
              height: 120,
              child: Center(
                child: CircularProgressIndicator(color: ThemeConfig.primary),
              ),
            )
          else if (_comments.isEmpty && _error == null)
            SizedBox(
              height: 120,
              child: Center(child: Text(_t(context, 'कोई टिप्पणी नहीं है। पहली टिप्पणी लिखें!', 'No comments yet. Be the first to comment!'))),
            )
          else if (_comments.isNotEmpty)
            SizedBox(
              height: listHeight,
              child: ListView.builder(
                primary: false,
                itemCount: threaded.length,
                itemBuilder: (context, index) {
                  final item = threaded[index].item;
                  final depth = threaded[index].depth;
                  final canDelete = canModerate ||
                      (currentUser != null &&
                          item['author_id'] == currentUser.id);
                  final isDeleting = _deletingCommentId == item['id'];
                  return ListTile(
                    contentPadding: EdgeInsets.only(left: depth * 24.0),
                    enabled: !isDeleting,
                    onLongPress: canDelete && !_commentBusy
                        ? () => _confirmDeleteComment(item)
                        : null,
                    trailing: isDeleting
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : null,
                    title: Text(
                      item['author_name'] ?? _t(context, 'अज्ञात', 'Unknown'),
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item['content'] ?? '',
                          style: const TextStyle(
                            color: ThemeConfig.textPrimary,
                            fontSize: 14,
                          ),
                        ),
                        if (item['id'] is int && !hasHitLimit && !_commentBusy)
                          TextButton(
                            onPressed: () => _selectReply(item),
                            style: TextButton.styleFrom(
                              minimumSize: const Size(48, 48),
                              foregroundColor: ThemeConfig.primary,
                              textStyle: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            child: Text(_t(context, 'जवाब दें', 'Reply')),
                          ),
                      ],
                    ),
                  );
                },
              ),
            ),

          const Divider(),
          if (hasHitLimit)
            Padding(
              padding: const EdgeInsets.only(bottom: 8.0),
              child: Text(
                _t(context, 'टिप्पणियों की अधिकतम सीमा (100) पूरी हो चुकी है।', 'Comment limit reached (100).'),
                style: const TextStyle(
                  color: ThemeConfig.error,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),
            ),

          if (_replyUnavailable)
            MissingReplyNotice(
              onContinue: _commentPending ? null : () => _selectReply(null),
            )
          else if (_replyTo != null)
            ReplyingToChip(
              name: (_replyTo['author_name'] ?? _t(context, 'अज्ञात', 'Unknown')).toString(),
              onCancel: _commentPending
                  ? null
                  : () => _selectReply(null),
            ),
          if (_actionError != null)
            Row(
              children: [
                Expanded(
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      _actionError!,
                      style: const TextStyle(color: ThemeConfig.error),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                  onPressed: () => setState(() => _actionError = null),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
          // Comment input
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
                        ? _t(context, 'सीमा समाप्त', 'Limit reached')
                        : _t(context, 'अपनी टिप्पणी लिखें...', 'Write a comment...'),
                    hintStyle: const TextStyle(color: ThemeConfig.textHint),
                    border: const OutlineInputBorder(),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                tooltip: _replyTo == null
                    ? _t(context, 'टिप्पणी भेजें', 'Send comment')
                    : _t(context, 'जवाब भेजें', 'Send reply'),
                icon: const Icon(Icons.send),
                color: ThemeConfig.primary,
                onPressed: hasHitLimit || _commentBusy || _replyUnavailable
                    ? null
                    : _submitComment,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
