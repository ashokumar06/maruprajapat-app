import 'package:flutter/material.dart';
import '../../config/theme_config.dart';
import '../../models/post_model.dart';
import '../../services/api_client.dart';
import '../../services/api_error.dart';
import '../news/post_detail_screen.dart';
import '../widgets/directory_app_bar.dart';
import '../widgets/inline_youtube_player.dart';
import '../widgets/poll_view.dart';
import '../widgets/post_content_view.dart';
import '../widgets/post_image_fallback.dart';
import '../widgets/route_owner.dart';

class MyPostsScreen extends StatefulWidget {
  const MyPostsScreen({super.key});

  static String title(BuildContext context) =>
      Localizations.localeOf(context).languageCode == 'en'
          ? 'My Posts'
          : 'मेरी पोस्ट';

  @override
  State<MyPostsScreen> createState() => _MyPostsScreenState();
}

class _MyPostsScreenState extends State<MyPostsScreen>
    with RouteOwner<MyPostsScreen> {
  static const int _perPage = 20;

  final List<PostModel> _posts = [];
  int _page = 0;
  int _totalPages = 1;
  bool _isLoading = false;
  String? _refreshError;
  String? _pageError;

  bool get _hasMore => _page < _totalPages;

  @override
  void initState() {
    super.initState();
    _load(reset: true);
  }

  Future<void> _load({bool reset = false}) async {
    if (!isOwner || _isLoading) return;
    final beforeRefresh = {
      if (reset) for (final post in _posts) post.id: post,
    };
    final nextPage = reset ? 1 : _page + 1;
    setState(() {
      _isLoading = true;
      _pageError = null;
      if (reset) _refreshError = null;
    });
    try {
      final response = await ApiClient().dio.get(
        '/api/v1/posts/mine',
        options: ApiClient.forUser(ownerUid!),
        queryParameters: {'page': nextPage, 'per_page': _perPage},
      );
      final data = response.data;
      final List items = (data is Map ? data['items'] : null) ?? [];
      final posts = items.map((item) => PostModel.fromJson(item)).toList();
      final totalPages = (data is Map ? data['total_pages'] as int? : null) ?? 1;
      if (!isOwner) return;
      setState(() {
        if (reset) {
          // A vote or detail refresh can replace a card while this page loads.
          final changed = {
            for (final post in _posts)
              if (!identical(beforeRefresh[post.id], post)) post.id: post,
          };
          for (var i = 0; i < posts.length; i++) {
            posts[i] = changed[posts[i].id] ?? posts[i];
          }
          _posts.clear();
        }
        final seen = _posts.map((post) => post.id).toSet();
        _posts.addAll(posts.where((post) => seen.add(post.id)));
        _page = nextPage;
        _totalPages = totalPages;
      });
    } catch (error) {
      if (!mounted || !isOwner) return;
      final message = apiErrorText(
        error,
        isEnglish: Localizations.localeOf(context).languageCode == 'en',
      );
      if (reset) {
        setState(() => _refreshError = message);
      } else if (_posts.isNotEmpty) {
        setState(() => _pageError = message);
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget buildOwnerView(BuildContext context) {
    return Scaffold(
      backgroundColor: ThemeConfig.background,
      appBar: directoryAppBar(
        context,
        MyPostsScreen.title(context),
        backgroundColor: Colors.transparent,
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    final isEnglish = Localizations.localeOf(context).languageCode == 'en';
    final retry = isEnglish ? 'Try again' : 'फिर से कोशिश करें';
    final refreshError = _refreshError;
    if (_posts.isEmpty) {
      if (_isLoading && _page == 0) {
        return const Center(child: CircularProgressIndicator());
      }
      if (refreshError != null) {
        return Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(refreshError, textAlign: TextAlign.center),
                TextButton(
                  onPressed: () => _load(reset: true),
                  child: Text(retry),
                ),
              ],
            ),
          ),
        );
      }
      return RefreshIndicator(
        onRefresh: () => _load(reset: true),
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: Text(
                  isEnglish
                      ? "You haven't posted yet."
                      : 'आपने अभी तक कोई पोस्ट नहीं की है',
                  style: const TextStyle(color: ThemeConfig.textSecondary),
                ),
              ),
            ),
          ],
        ),
      );
    }
    final retryRows = refreshError != null ? 1 : 0;
    return RefreshIndicator(
      onRefresh: () => _load(reset: true),
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: retryRows + _posts.length + (_hasMore ? 1 : 0),
        itemBuilder: (context, index) {
          if (refreshError != null && index == 0) {
            return Column(
              children: [
                Text(refreshError, textAlign: TextAlign.center),
                TextButton(
                  onPressed: _isLoading ? null : () => _load(reset: true),
                  child: Text(retry),
                ),
              ],
            );
          }
          final postIndex = index - retryRows;
          if (postIndex == _posts.length) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Center(
                child: _isLoading
                    ? const CircularProgressIndicator()
                    : Column(
                        children: [
                          if (_pageError != null)
                            Text(_pageError!, textAlign: TextAlign.center),
                          TextButton(
                            onPressed: () => _load(),
                            child: Text(_pageError != null
                                ? retry
                                : (isEnglish ? 'Load more' : 'और देखें')),
                          ),
                        ],
                      ),
              ),
            );
          }
          return _buildPostCard(_posts[postIndex]);
        },
      ),
    );
  }

  final Map<int, Object> _pendingUpdates = {};

  Future<void> _refreshPost(int id) async {
    if (!isOwner) return;
    final request = Object();
    _pendingUpdates[id] = request;
    try {
      final response = await ApiClient().dio.get(
        '/api/v1/posts/$id',
        options: ApiClient.forUser(ownerUid!),
      );
      if (!isOwner || _pendingUpdates[id] != request) return;
      final updated = PostModel.fromJson(response.data);
      if (updated.id == id) _applyPost(updated);
    } catch (_) {
      // Keep the cached card until the next pull-to-refresh.
    } finally {
      if (_pendingUpdates[id] == request) _pendingUpdates.remove(id);
    }
  }

  void _applyPost(PostModel updated) {
    if (!isOwner) return;
    final index = _posts.indexWhere((post) => post.id == updated.id);
    if (index < 0) return;
    _pendingUpdates.remove(updated.id);
    setState(() => _posts[index] = updated);
  }

  Widget _buildPostCard(PostModel post) {
    final text = post.textContent;
    final videoUrl = post.youtubeUrl?.trim();
    final hasImage = post.postType == 'image' &&
        post.mediaUrl != null &&
        post.mediaUrl!.isNotEmpty;
    final created = post.createdAt?.toLocal();
    return Card(
      color: ThemeConfig.surface,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: ThemeConfig.divider),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          if (!isOwner) return;
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => PostDetailScreen(
                postId: post.id,
                onPostChanged: () => _refreshPost(post.id),
              ),
            ),
          );
        },
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!post.isVisible)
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
                          Localizations.localeOf(context).languageCode == 'en'
                              ? 'Hidden by admin'
                              : 'एडमिन ने छिपाई',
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
              if (post.isPinned || post.communityName != null || created != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    [
                      if (post.isPinned)
                        Localizations.localeOf(context).languageCode == 'en'
                            ? 'Pinned post'
                            : 'पिन की गई पोस्ट',
                      if (post.communityName != null) post.communityName!,
                      if (created != null)
                        '${created.day}/${created.month}/${created.year}',
                    ].join(' • '),
                    style: const TextStyle(
                      color: ThemeConfig.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                ),
              if (text != null && text.isNotEmpty) ...[
                PostContentView(
                  text: text,
                  style: const TextStyle(color: ThemeConfig.textPrimary),
                ),
                const SizedBox(height: 12),
              ],
              if (post.postType == 'poll')
                PollView(
                  key: ValueKey(post.id),
                  post: post,
                  onVoted: _applyPost,
                ),
              if (videoUrl != null && videoUrl.isNotEmpty) ...[
                InlineYoutubePlayer(key: ValueKey(videoUrl), videoUrl: videoUrl),
                const SizedBox(height: 12),
              ] else if (hasImage) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: PostImage(post.mediaUrl),
                ),
                const SizedBox(height: 12),
              ],
              Wrap(
                spacing: 16,
                runSpacing: 4,
                children: [
                  _postCount(Icons.favorite_border, post.likesCount),
                  _postCount(Icons.chat_bubble_outline, post.commentsCount),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _postCount(IconData icon, int count) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 18, color: ThemeConfig.textSecondary),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            '$count',
            style: const TextStyle(color: ThemeConfig.textSecondary),
          ),
        ),
      ],
    );
  }
}
