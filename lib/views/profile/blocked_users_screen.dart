import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../config/theme_config.dart';
import '../../providers/news_provider.dart';
import '../../services/api_client.dart';
import '../../services/api_error.dart';
import '../home/photo_url.dart';

/// Lists users the current user has blocked, with an Unblock action.
class BlockedUsersScreen extends StatefulWidget {
  const BlockedUsersScreen({super.key});

  static String title(BuildContext context) =>
      Localizations.localeOf(context).languageCode == 'en'
          ? 'Blocked Users'
          : 'ब्लॉक किए गए उपयोगकर्ता';

  @override
  State<BlockedUsersScreen> createState() => _BlockedUsersScreenState();
}

class _BlockedUsersScreenState extends State<BlockedUsersScreen> {
  bool get _isEnglish => Localizations.localeOf(context).languageCode == 'en';

  List<Map<String, dynamic>> _users = [];
  bool _loading = false;
  bool _hasLoaded = false;
  String? _error;
  final Set<int> _pending = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_loading || _pending.isNotEmpty) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final response = await ApiClient().dio.get('/api/v1/users/blocked');
      final items = (response.data['items'] as List? ?? [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      if (!mounted) return;
      setState(() {
        _users = items;
        _hasLoaded = true;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      final message = apiErrorText(e, isEnglish: _isEnglish);
      if (_hasLoaded) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(message)),
        );
      }
      setState(() {
        if (!_hasLoaded) _error = message;
        _loading = false;
      });
    }
  }

  Future<void> _unblock(int userId) async {
    if (_loading || _pending.contains(userId)) return;
    final messenger = ScaffoldMessenger.of(context);
    final news = context.read<NewsProvider>();
    setState(() => _pending.add(userId));
    try {
      await ApiClient().dio.delete('/api/v1/users/$userId/block');
      news.markAuthorUnblocked(userId);
      if (!mounted) return;
      setState(() => _users.removeWhere((u) => u['id'] == userId));
      messenger.showSnackBar(
        SnackBar(
          content: Text(_isEnglish
              ? 'User unblocked.'
              : 'उपयोगकर्ता अनब्लॉक कर दिया गया।'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text(apiErrorText(e, isEnglish: _isEnglish))),
      );
    } finally {
      if (mounted) setState(() => _pending.remove(userId));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ThemeConfig.background,
      appBar: AppBar(title: Text(BlockedUsersScreen.title(context))),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_loading && !_hasLoaded) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_error!, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            TextButton(
              onPressed: _load,
              child: Text(_isEnglish ? 'Try again' : 'फिर से कोशिश करें'),
            ),
          ],
        ),
      );
    }
    if (_users.isEmpty) {
      return RefreshIndicator(
        onRefresh: _load,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: Text(_isEnglish
                    ? "You haven't blocked anyone."
                    : 'आपने किसी को ब्लॉक नहीं किया है।'),
              ),
            ),
          ],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: _users.length,
        separatorBuilder: (_, _) => const Divider(height: 1),
        itemBuilder: (context, index) {
          final user = _users[index];
          final id = user['id'] as int;
          final rawPhoto = user['photo'];
          final photo = rawPhoto is String ? validatedPhotoUrl(rawPhoto) : null;
          return ListTile(
            leading: CircleAvatar(
              foregroundImage: photo == null ? null : NetworkImage(photo),
              onForegroundImageError: photo == null ? null : (_, _) {},
              child: const Icon(Icons.person),
            ),
            title: Text(user['name'] as String? ??
                (_isEnglish ? 'Unknown' : 'अज्ञात')),
            trailing: TextButton(
              onPressed: _loading || _pending.contains(id)
                  ? null
                  : () => _unblock(id),
              child: Text(_isEnglish ? 'Unblock' : 'अनब्लॉक'),
            ),
          );
        },
      ),
    );
  }
}
