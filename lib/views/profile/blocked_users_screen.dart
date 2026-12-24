import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../config/theme_config.dart';
import '../../providers/auth_provider.dart';
import '../../providers/news_provider.dart';
import '../../services/api_client.dart';
import '../../services/api_error.dart';
import '../home/photo_url.dart';

/// Lists users the current user has blocked, with an Unblock action.
class BlockedUsersScreen extends StatelessWidget {
  const BlockedUsersScreen({super.key});

  static String title(BuildContext context) =>
      Localizations.localeOf(context).languageCode == 'en'
          ? 'Blocked Users'
          : 'ब्लॉक किए गए उपयोगकर्ता';

  @override
  Widget build(BuildContext context) {
    final uid = context.select((AuthProvider auth) => auth.firebaseUser?.uid);
    final screenTitle = title(context);
    final height = MediaQuery.textScalerOf(context).scale(22) * 1.5 + 24;
    return Scaffold(
      backgroundColor: ThemeConfig.background,
      appBar: AppBar(
        toolbarHeight: height < kToolbarHeight ? kToolbarHeight : height,
        title: Tooltip(
          message: screenTitle,
          excludeFromSemantics: true,
          child: Text(
            screenTitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ),
      body: uid == null
          ? const SizedBox.shrink()
          : _BlockedUsers(key: ValueKey(uid), uid: uid),
    );
  }
}

class _BlockedUsers extends StatefulWidget {
  const _BlockedUsers({super.key, required this.uid});

  final String uid;

  @override
  State<_BlockedUsers> createState() => _BlockedUsersState();
}

class _BlockedUsersState extends State<_BlockedUsers> {
  bool get _isCurrent =>
      mounted && context.read<AuthProvider>().firebaseUser?.uid == widget.uid;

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
    if (!_isCurrent || _loading || _pending.isNotEmpty) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final response = await ApiClient().dio.get(
        '/api/v1/users/blocked',
        options: ApiClient.forUser(widget.uid),
      );
      final items = (response.data['items'] as List? ?? [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      if (!_isCurrent) return;
      setState(() {
        _users = items;
        _hasLoaded = true;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || !_isCurrent) return;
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
    if (!_isCurrent || _loading || _pending.contains(userId)) return;
    final messenger = ScaffoldMessenger.of(context);
    final news = context.read<NewsProvider>();
    setState(() => _pending.add(userId));
    try {
      await ApiClient().dio.delete(
        '/api/v1/users/$userId/block',
        options: ApiClient.forUser(widget.uid),
      );
      if (!_isCurrent) return;
      news.markAuthorUnblocked(userId);
      setState(() => _users.removeWhere((u) => u['id'] == userId));
      messenger.showSnackBar(
        SnackBar(
          content: Text(_isEnglish
              ? 'User unblocked.'
              : 'उपयोगकर्ता अनब्लॉक कर दिया गया।'),
        ),
      );
    } catch (e) {
      if (!_isCurrent) return;
      messenger.showSnackBar(
        SnackBar(content: Text(apiErrorText(e, isEnglish: _isEnglish))),
      );
    } finally {
      if (_isCurrent) setState(() => _pending.remove(userId));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && !_hasLoaded) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: SingleChildScrollView(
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
            subtitle: Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                onPressed: _loading || _pending.contains(id)
                    ? null
                    : () => _unblock(id),
                child: Text(_isEnglish ? 'Unblock' : 'अनब्लॉक'),
              ),
            ),
          );
        },
      ),
    );
  }
}
