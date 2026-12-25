import 'package:dio/dio.dart' show DioException;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/post_model.dart';
import '../../providers/news_provider.dart';
import '../../services/api_error.dart';
import '../../config/theme_config.dart';
import '../news/post_detail_screen.dart';
import '../widgets/directory_app_bar.dart';

class SavedPostsScreen extends StatefulWidget {
  const SavedPostsScreen({super.key});

  static String title(BuildContext context) =>
      Localizations.localeOf(context).languageCode == 'en'
      ? 'Saved Posts'
      : 'सेव की गई पोस्ट';

  @override
  State<SavedPostsScreen> createState() => _SavedPostsScreenState();
}

class _SavedPostsScreenState extends State<SavedPostsScreen> {
  late Future<bool> _restore;
  final Set<int> _removingPostIds = {};

  @override
  void initState() {
    super.initState();
    _restore = context.read<NewsProvider>().loadVisibleSavedPosts();
  }

  String _postTitle(PostModel post, bool english) {
    final caption = post.textContent?.trim() ?? '';
    if (caption.isNotEmpty) return caption;
    if (post.postType == 'poll') return english ? 'Poll' : 'पोल';
    if (post.youtubeUrl?.trim().isNotEmpty == true || post.postType == 'video') {
      return english ? 'Video' : 'वीडियो';
    }
    if (post.mediaUrl?.trim().isNotEmpty == true || post.postType == 'image') {
      return english ? 'Photo' : 'फ़ोटो';
    }
    return english ? 'Post' : 'पोस्ट';
  }

  @override
  Widget build(BuildContext context) {
    final english = Localizations.localeOf(context).languageCode == 'en';
    return Scaffold(
      backgroundColor: ThemeConfig.background,
      appBar: directoryAppBar(
        context,
        SavedPostsScreen.title(context),
        backgroundColor: Colors.transparent,
      ),
      body: FutureBuilder<bool>(
        future: _restore,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.data != true) {
            final error = snapshot.error;
            return _centeredMessage(
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    error is DioException
                        ? apiErrorText(error, isEnglish: english)
                        : english
                            ? 'Could not load saved posts.'
                            : 'सेव की गई पोस्ट लोड नहीं हो सकीं।',
                  ),
                  TextButton(
                    onPressed: () {
                      setState(() {
                        _restore = context
                            .read<NewsProvider>()
                            .loadVisibleSavedPosts();
                      });
                    },
                    child: Text(english ? 'Retry' : 'फिर से कोशिश करें'),
                  ),
                ],
              ),
            );
          }
          return _buildSavedPosts(english);
        },
      ),
    );
  }

  Future<void> _removeSavedPost(NewsProvider provider, PostModel post) async {
    if (_removingPostIds.contains(post.id)) return;
    final english = Localizations.localeOf(context).languageCode == 'en';
    final author = post.authorName?.trim() ?? '';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        title: Text(
          english ? 'Remove from saved posts?' : 'सेव की गई पोस्ट से हटाएँ?',
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (author.isNotEmpty) ...[
              Text(author, style: const TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
            ],
            Text(_postTitle(post, english)),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(english ? 'Cancel' : 'रद्द करें'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(english ? 'Remove' : 'हटाएँ'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true || !provider.savedPosts.contains(post)) {
      return;
    }
    setState(() => _removingPostIds.add(post.id));

    final result = await provider.removeSavedPost(post);
    if (!mounted) return;
    setState(() => _removingPostIds.remove(post.id));

    if (result == null) {
      final english = Localizations.localeOf(context).languageCode == 'en';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            english
                ? 'Could not remove the saved post.'
                : 'सेव की गई पोस्ट अपडेट नहीं हो सकी।',
          ),
        ),
      );
    }
  }

  Widget _centeredMessage(Widget child) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: child,
      ),
    );
  }

  Widget _buildSavedPosts(bool english) {
    return Consumer<NewsProvider>(
      builder: (context, newsProvider, child) {
        final posts = newsProvider.savedPosts;
        if (posts.isEmpty) {
          return _centeredMessage(
            Text(
              english ? 'No saved posts' : 'कोई सेव की गई पोस्ट नहीं है',
              style: const TextStyle(color: ThemeConfig.textSecondary),
            ),
          );
        }
        return ListView.builder(
          itemCount: posts.length,
          itemBuilder: (context, index) {
            final post = posts[index];
            final removing = _removingPostIds.contains(post.id);
            return ListTile(
              title: Text(
                _postTitle(post, english),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(
                post.authorName ?? (english ? 'Unknown' : 'अज्ञात'),
              ),
              trailing: IconButton(
                tooltip: removing
                    ? null
                    : english
                    ? 'Remove from saved posts'
                    : 'सेव की गई पोस्ट हटाएँ',
                icon: removing
                    ? SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          semanticsLabel: english
                              ? 'Removing from saved posts'
                              : 'पोस्ट हटाई जा रही है',
                        ),
                      )
                    : const Icon(
                        Icons.delete_outline,
                        color: ThemeConfig.error,
                      ),
                onPressed: removing
                    ? null
                    : () => _removeSavedPost(newsProvider, post),
              ),
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => PostDetailScreen(postId: post.id),
                  ),
                );
              },
            );
          },
        );
      },
    );
  }
}
