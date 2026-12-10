import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/post_model.dart';
import '../../providers/news_provider.dart';
import '../../config/theme_config.dart';
import '../news/post_detail_screen.dart';

class SavedPostsScreen extends StatefulWidget {
  const SavedPostsScreen({super.key});

  @override
  State<SavedPostsScreen> createState() => _SavedPostsScreenState();
}

class _SavedPostsScreenState extends State<SavedPostsScreen> {
  late Future<bool> _restore;
  final Set<int> _removingPostIds = {};

  @override
  void initState() {
    super.initState();
    _restore = context.read<NewsProvider>().loadSavedPosts();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ThemeConfig.background,
      appBar: AppBar(
        title: const Text(
          'सेव की गई पोस्ट',
          style: TextStyle(color: ThemeConfig.textPrimary),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        iconTheme: const IconThemeData(color: ThemeConfig.textPrimary),
      ),
      body: FutureBuilder<bool>(
        future: _restore,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.data != true) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('सेव की गई पोस्ट लोड नहीं हो सकीं।'),
                  TextButton(
                    onPressed: () {
                      setState(() {
                        _restore = context
                            .read<NewsProvider>()
                            .loadSavedPosts();
                      });
                    },
                    child: const Text('फिर से कोशिश करें'),
                  ),
                ],
              ),
            );
          }
          return _buildSavedPosts();
        },
      ),
    );
  }

  Future<void> _removeSavedPost(NewsProvider provider, PostModel post) async {
    if (_removingPostIds.contains(post.id)) return;
    setState(() => _removingPostIds.add(post.id));

    final result = await provider.removeSavedPost(post);
    if (!mounted) return;
    setState(() => _removingPostIds.remove(post.id));

    if (result == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('सेव की गई पोस्ट अपडेट नहीं हो सकी।')),
      );
    }
  }

  Widget _buildSavedPosts() {
    return Consumer<NewsProvider>(
      builder: (context, newsProvider, child) {
        final posts = newsProvider.savedPosts
            .where((post) => !newsProvider.isBlocked(post.authorId))
            .toList();
        if (posts.isEmpty) {
          return const Center(
            child: Text(
              'कोई सेव की गई पोस्ट नहीं है',
              style: TextStyle(color: ThemeConfig.textSecondary),
            ),
          );
        }
        return ListView.builder(
          itemCount: posts.length,
          itemBuilder: (context, index) {
            final post = posts[index];
            final removing = _removingPostIds.contains(post.id);
            return ListTile(
              title: Text(post.textContent ?? 'पोस्ट'),
              subtitle: Text(post.authorName ?? 'अज्ञात'),
              trailing: IconButton(
                tooltip: removing ? null : 'सेव की गई पोस्ट हटाएँ',
                icon: removing
                    ? const SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          semanticsLabel: 'पोस्ट हटाई जा रही है',
                        ),
                      )
                    : const Icon(Icons.delete_outline, color: ThemeConfig.error),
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
