import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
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

  Widget _buildSavedPosts() {
    return Consumer<NewsProvider>(
      builder: (context, newsProvider, child) {
        final posts = newsProvider.savedPosts;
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
            return ListTile(
              title: Text(post.textContent ?? 'पोस्ट'),
              subtitle: Text(post.authorName ?? 'अज्ञात'),
              trailing: IconButton(
                icon: const Icon(
                  Icons.delete_outline,
                  color: ThemeConfig.error,
                ),
                onPressed: () async {
                  final result = await newsProvider.removeSavedPost(post);
                  if (result != null || !context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('सेव की गई पोस्ट अपडेट नहीं हो सकी।'),
                    ),
                  );
                },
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
