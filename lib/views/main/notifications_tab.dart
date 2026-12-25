import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../config/theme_config.dart';
import '../../services/api_client.dart';
import '../../services/api_error.dart';
import '../../services/push_routes.dart';

class NotificationItem {
  final int id;
  final String title;
  final String? body;
  final String? topic;
  final DateTime? createdAt;
  final Map<String, dynamic>? dataPayload;

  const NotificationItem({
    required this.id,
    required this.title,
    this.body,
    this.topic,
    this.createdAt,
    this.dataPayload,
  });

  factory NotificationItem.fromJson(Map<String, dynamic> json) {
    return NotificationItem(
      id: (json['id'] as num?)?.toInt() ?? 0,
      title: json['title']?.toString() ?? '',
      body: json['body']?.toString(),
      topic: json['topic']?.toString(),
      createdAt: DateTime.tryParse(json['created_at']?.toString() ?? '')
          ?.toLocal(),
      dataPayload: json['data_payload'] is Map
          ? Map<String, dynamic>.from(json['data_payload'] as Map)
          : null,
    );
  }
}

/// Legacy device-wide last-seen key (pre per-user); removed on first read.
const String _kLegacyLastSeenNotificationIdKey = 'notifications_last_seen_id';

/// Per-user SharedPreferences key holding the newest notification id seen,
/// or null when no user is signed in. Also drops the legacy global key.
Future<String?> lastSeenNotificationKey(SharedPreferences prefs, String? uid) async {
  if (prefs.containsKey(_kLegacyLastSeenNotificationIdKey)) {
    await prefs.remove(_kLegacyLastSeenNotificationIdKey);
  }
  if (uid == null || uid.isEmpty) return null;
  return '${_kLegacyLastSeenNotificationIdKey}_$uid';
}

class NotificationsTab extends StatelessWidget {
  const NotificationsTab({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = FirebaseAuth.instance;
    return StreamBuilder<User?>(
      stream: auth.authStateChanges(),
      initialData: auth.currentUser,
      builder: (context, snapshot) {
        final uid = snapshot.data?.uid;
        return _Inbox(key: ValueKey(uid), uid: uid);
      },
    );
  }
}

class _Inbox extends StatefulWidget {
  const _Inbox({super.key, required this.uid});

  final String? uid;

  @override
  State<_Inbox> createState() => _NotificationsTabState();
}

class _NotificationsTabState extends State<_Inbox> {
  bool get _isCurrent =>
      mounted && FirebaseAuth.instance.currentUser?.uid == widget.uid;

  static const int _pageSize = 20;

  final List<NotificationItem> _items = [];
  int _nextSkip = 0;
  bool _isLoading = true;
  bool _isLoadingMore = false;
  bool _hasMore = true;
  ({String? en, String? hi})? _loadError;
  bool get _hasError => _loadError != null;
  ({String? en, String? hi})? _moreError;
  bool get _moreFailed => _moreError != null;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<List<NotificationItem>> _fetch(int skip) async {
    final response = await ApiClient().dio.get(
      '/notifications/',
      options: ApiClient.forViewer(widget.uid),
      queryParameters: {'skip': skip, 'limit': _pageSize},
    );
    final data = response.data;
    if (data is! List) throw const FormatException('Invalid notifications');
    return data
        .cast<Map>()
        .map((e) => NotificationItem.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<void> _refresh() async {
    final gen = ++_generation;
    setState(() {
      _isLoading = true;
      _loadError = null;
      _isLoadingMore = false;
    });
    try {
      final page = await _fetch(0);
      if (!_isCurrent || gen != _generation) return;
      setState(() {
        _items
          ..clear()
          ..addAll(page);
        _moreError = null;
        _nextSkip = page.length;
        _hasMore = page.length == _pageSize;
        _isLoading = false;
      });
      _markSeen(page);
    } catch (e) {
      debugPrint('Notifications load error: $e');
      if (!_isCurrent || gen != _generation) return;
      setState(() {
        _loadError = (en: apiFailureReason(e, true), hi: apiFailureReason(e, false));
        _isLoading = false;
      });
    }
  }

  Future<void> _markSeen(List<NotificationItem> page) async {
    if (page.isEmpty) return;
    final newest = page.map((e) => e.id).reduce((a, b) => a > b ? a : b);
    try {
      final uid = widget.uid;
      final prefs = await SharedPreferences.getInstance();
      final key = await lastSeenNotificationKey(prefs, uid);
      if (key == null || FirebaseAuth.instance.currentUser?.uid != uid) return;
      final prev = prefs.getInt(key) ?? 0;
      if (newest > prev) {
        await prefs.setInt(key, newest);
      }
    } catch (e) {
      debugPrint('Notifications mark seen error: $e');
    }
  }

  Future<void> _loadMore() async {
    if (_isLoadingMore || !_hasMore || _isLoading) return;
    final gen = _generation;
    setState(() {
      _moreError = null;
      _isLoadingMore = true;
    });
    try {
      final page = await _fetch(_nextSkip);
      if (!_isCurrent || gen != _generation) return;
      setState(() {
        // New arrivals can shift older rows onto the next offset page.
        _nextSkip += page.length;
        final seen = _items.map((item) => item.id).toSet();
        _items.addAll(page.where((item) => seen.add(item.id)));
        _hasMore = page.length == _pageSize;
        _isLoadingMore = false;
      });
    } catch (e) {
      debugPrint('Notifications load more error: $e');
      if (!_isCurrent || gen != _generation) return;
      setState(() {
        _moreError = (en: apiFailureReason(e, true), hi: apiFailureReason(e, false));
        _isLoadingMore = false;
      });
    }
  }

  String _formatDate(DateTime? d) {
    if (d == null) return '';
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(d.day)}/${two(d.month)}/${d.year} ${two(d.hour)}:${two(d.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    final isEnglish = Localizations.localeOf(context).languageCode == 'en';
    final screenTitle = isEnglish ? 'Notifications' : 'सूचनाएं';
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
            style: const TextStyle(
              color: ThemeConfig.textPrimary,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        backgroundColor: Colors.white,
        elevation: 0,
      ),
      body: _buildBody(isEnglish),
    );
  }

  Widget _retryRow(bool isEnglish, {required bool refresh}) {
    final error = refresh ? _loadError : _moreError;
    final message = (isEnglish ? error?.en : error?.hi) ?? (refresh
        ? (isEnglish ? 'Could not refresh notifications' : 'सूचनाएं अपडेट नहीं हो सकीं')
        : (isEnglish ? 'Could not load more notifications' : 'और सूचनाएं लोड नहीं हो सकीं'));
    return Center(
      child: TextButton.icon(
        onPressed: refresh ? _refresh : _loadMore,
        icon: const Icon(Icons.refresh),
        label: Text("$message\n${isEnglish ? 'Retry' : 'पुनः प्रयास करें'}"),
      ),
    );
  }

  Widget _buildBody(bool isEnglish) {
    if (_isLoading && _items.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_hasError && _items.isEmpty) {
      return Center(
        child: SingleChildScrollView(
          child: _buildMessage(
            icon: Icons.error_outline,
            text: (isEnglish ? _loadError?.en : _loadError?.hi) ??
                (isEnglish
                    ? 'Could not load notifications'
                    : 'सूचनाएं लोड नहीं हो सकीं'),
            action: TextButton.icon(
              onPressed: _refresh,
              icon: const Icon(Icons.refresh),
              label: Text(isEnglish ? 'Retry' : 'पुनः प्रयास करें'),
            ),
          ),
        ),
      );
    }
    if (_items.isEmpty) {
      return RefreshIndicator(
        onRefresh: _refresh,
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: _buildMessage(
                icon: Icons.notifications_none,
                text: isEnglish
                    ? 'No notifications yet'
                    : 'अभी कोई सूचना नहीं है',
              ),
            ),
          ),
        ),
      );
    }
    final headerCount = _hasError ? 1 : 0;
    final footerCount = _isLoadingMore || _moreFailed ? 1 : 0;
    return RefreshIndicator(
      onRefresh: _refresh,
      child: NotificationListener<ScrollNotification>(
        onNotification: (n) {
          if (!_moreFailed && n.metrics.pixels >= n.metrics.maxScrollExtent - 200) {
            _loadMore();
          }
          return false;
        },
        child: ListView.separated(
          physics: const AlwaysScrollableScrollPhysics(),
          itemCount: headerCount + _items.length + footerCount,
          separatorBuilder: (_, _) => const Divider(height: 1),
          itemBuilder: (context, position) {
            if (position < headerCount) return _retryRow(isEnglish, refresh: true);
            final index = position - headerCount;
            if (index >= _items.length) {
              if (_moreFailed) return _retryRow(isEnglish, refresh: false);
              return const Padding(
                padding: EdgeInsets.all(16),
                child: Center(child: CircularProgressIndicator()),
              );
            }
            final item = _items[index];
            return ListTile(
              tileColor: Colors.white,
              onTap: () {
                final screen = routeForPayload(item.dataPayload);
                if (screen == null) return;
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => screen),
                );
              },
              leading: const CircleAvatar(
                backgroundColor: ThemeConfig.background,
                child: Icon(
                  Icons.notifications,
                  color: ThemeConfig.textSecondary,
                ),
              ),
              title: Text(
                item.title,
                style: const TextStyle(
                  color: ThemeConfig.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (item.body != null && item.body!.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        item.body!,
                        style: const TextStyle(
                          color: ThemeConfig.textSecondary,
                        ),
                      ),
                    ),
                  const SizedBox(height: 4),
                  Text(
                    _formatDate(item.createdAt),
                    style: const TextStyle(
                      color: ThemeConfig.textHint,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildMessage({
    required IconData icon,
    required String text,
    Widget? action,
  }) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 64,
            color: ThemeConfig.textHint.withValues(alpha: 0.5),
          ),
          const SizedBox(height: 16),
          Text(
            text,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: ThemeConfig.textSecondary,
              fontSize: 16,
            ),
          ),
          if (action != null) ...[
            const SizedBox(height: 8),
            action,
          ],
        ],
      ),
    );
  }
}
