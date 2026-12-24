import '../feed_search.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import 'package:provider/provider.dart';

import '../../config/theme_config.dart';
import '../../models/notice_model.dart';
import 'notice_categories.dart';
import '../../providers/auth_provider.dart';
import '../../services/api_client.dart';
import '../../services/api_error.dart';
import 'add_notice_screen.dart';
import 'notice_detail_screen.dart';

/// Notices collection path; local API URLs can already include the version prefix.
String noticesApiPath(Dio client) {
  final basePath = Uri.parse(client.options.baseUrl).path;
  final hasVersionPrefix = RegExp(r'/api/v1/?$').hasMatch(basePath);
  return hasVersionPrefix ? '/notices/' : '/api/v1/notices/';
}

class NoticesScreen extends StatefulWidget {
  const NoticesScreen({super.key, this.category, this.titleEn, this.titleHi});

  /// Backend NoticeCategory value (e.g. 'job', 'exam'); null shows all.
  final String? category;
  final String? titleEn;
  final String? titleHi;

  @override
  State<NoticesScreen> createState() => _NoticesScreenState();
}

class _NoticesScreenState extends State<NoticesScreen> {
  final _notices = <NoticeModel>[];
  int _nextPage = 1;
  bool _hasMore = true;
  bool _loading = false;
  Object? _error;
  bool _deleting = false;
  bool _needsRefresh = false;

  bool get _busy => _loading || _deleting;

  @override
  void initState() {
    super.initState();
    _loadPage();
  }

  Future<void> _loadPage({bool refresh = false}) async {
    final reload = refresh || _needsRefresh;
    if (_busy || (!reload && !_hasMore)) return;

    final page = reload ? 1 : _nextPage;

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final client = ApiClient().dio;
      final response = await client.get<Map<String, dynamic>>(
        noticesApiPath(client),
        queryParameters: {
          'page': page,
          if (widget.category != null) 'category': widget.category,
        },
      );
      final data = response.data;
      if (data == null || data['success'] != true) {
        throw const FormatException('Invalid notices response');
      }
      final notices = (data['items'] as List)
          .cast<Map<String, dynamic>>()
          .map(NoticeModel.fromJson)
          .toList();
      final totalPages = data['total_pages'] as int;

      if (!mounted) return;
      setState(() {
        if (reload) _notices.clear();
        final seen = _notices.map((notice) => notice.id).toSet();
        _notices.addAll(notices.where((notice) => seen.add(notice.id)));
        _hasMore = page < totalPages;
        _nextPage = page + 1;
        _needsRefresh = false;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (!reload || _needsRefresh || _notices.isEmpty) _error = error;
        if (reload && _notices.isEmpty) {
          _nextPage = 1;
          _hasMore = true;
        }
      });
      if (reload && !_needsRefresh && _notices.isNotEmpty) {
        final isEnglish = Localizations.localeOf(context).languageCode == 'en';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _noticeLoadError(
                error,
                isEnglish,
                fallback: isEnglish
                    ? 'Could not refresh notices.'
                    : 'सूचनाएं रीफ़्रेश नहीं हो सकीं।',
              ),
            ),
          ),
        );
      }
    }
  }

  String? get _adminUid => noticeAdminUid(context.read<AuthProvider>());

  Future<void> _openAddNotice() async {
    final uid = _adminUid;
    if (_busy || uid == null) return;
    final added = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) =>
            AddNoticeScreen(uid: uid, initialCategory: widget.category),
      ),
    );
    if (added != true || !mounted || uid != _adminUid) return;
    setState(() => _needsRefresh = true);
    await _loadPage();
  }

  Future<void> _editNotice(NoticeModel notice) async {
    final uid = _adminUid;
    if (_busy || uid == null) return;
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => AddNoticeScreen(uid: uid, initial: notice),
      ),
    );
    if (saved != true || !mounted || uid != _adminUid) return;
    setState(() => _needsRefresh = true);
    await _loadPage();
  }

  Future<void> _deleteNotice(NoticeModel notice) async {
    final uid = _adminUid;
    if (_busy || uid == null) return;
    final isEnglish = Localizations.localeOf(context).languageCode == 'en';
    final messenger = ScaffoldMessenger.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        title: Text(isEnglish ? 'Delete notice?' : 'सूचना हटाएं?'),
        content: Text(notice.title),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(isEnglish ? 'Cancel' : 'रद्द करें'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(isEnglish ? 'Delete' : 'हटाएं'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted || uid != _adminUid || _busy) return;
    setState(() => _deleting = true);
    try {
      final client = ApiClient().dio;
      await client.delete<dynamic>(
        '${noticesApiPath(client)}${notice.id}',
        options: ApiClient.forUser(uid),
      );
      if (!mounted || uid != _adminUid) return;
      setState(() {
        _notices.removeWhere((n) => n.id == notice.id);
        _needsRefresh = true;
      });
      messenger.showSnackBar(
        SnackBar(
          content: Text(isEnglish ? 'Notice deleted.' : 'सूचना हटा दी गई।'),
        ),
      );
    } catch (error) {
      if (!mounted || uid != _adminUid) return;
      final detail = _noticeError(
        error,
        isEnglish,
        fallback: isEnglish
            ? 'Could not delete notice.'
            : 'सूचना हटाई नहीं जा सकी।',
      );
      messenger.showSnackBar(SnackBar(content: Text(detail)));
      return;
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
    if (mounted) await _loadPage();
  }

  @override
  Widget build(BuildContext context) {
    final isEnglish = Localizations.localeOf(context).languageCode == 'en';
    final isAdmin = noticeAdminUid(context.watch<AuthProvider>()) != null;
    final titleSize = Theme.of(context).appBarTheme.titleTextStyle?.fontSize ??
        Theme.of(context).textTheme.titleLarge?.fontSize ?? 22;
    final height = MediaQuery.textScalerOf(context).scale(titleSize) * 1.6 + 16;
    final scaffold = Scaffold(
      floatingActionButton: isAdmin
          ? FloatingActionButton(
              tooltip: isEnglish ? 'Add notice' : 'सूचना जोड़ें',
              onPressed: _busy ? null : _openAddNotice,
              child: const Icon(Icons.add),
            )
          : null,
      backgroundColor: ThemeConfig.background,
      appBar: AppBar(
        toolbarHeight: height < kToolbarHeight ? kToolbarHeight : height,
        actions: [
          if (!_deleting)
            SearchButton(search: FeedSearch(
              path: noticesApiPath(ApiClient().dio),
              category: widget.category,
              hint: isEnglish ? 'Search notices' : 'सूचनाएं खोजें',
              itemBuilder: (context, row, query) {
                final notice = NoticeModel.fromJson(row);
                return ListTile(
                  title: Text(notice.title),
                  subtitle: Text(searchPreview(notice.content, query), maxLines: 3,
                      overflow: TextOverflow.ellipsis),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => NoticeDetailScreen(
                        noticeId: notice.id, notice: notice),
                  )),
                );
              },
            )),
        ],
        automaticallyImplyLeading: !_deleting,
        title: Text(
          isEnglish
              ? (widget.titleEn ?? 'Notices')
              : (widget.titleHi ?? 'समाज सूचनाएं'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        backgroundColor: Colors.transparent,
      ),
      body: RefreshIndicator(
        onRefresh: () => _loadPage(refresh: true),
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            if (_notices.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Center(child: _buildPageStatus(isEnglish)),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.all(16),
                sliver: SliverList.builder(
                  itemCount:
                      _notices.length + (_hasMore || _needsRefresh ? 1 : 0),
                  itemBuilder: (context, index) {
                    if (index == _notices.length) {
                      return Center(child: _buildPageStatus(isEnglish));
                    }
                    return _buildNoticeCard(context, _notices[index], isAdmin);
                  },
                ),
              ),
          ],
        ),
      ),
    );
    return PopScope(canPop: !_deleting, child: scaffold);
  }

  String _noticeLoadError(
    Object error,
    bool isEnglish, {
    required String fallback,
  }) {
    if (error is DioException && error.response?.statusCode == 401) {
      return isEnglish
          ? 'Sign in to view notices.'
          : 'सूचनाएं देखने के लिए साइन इन करें।';
    }
    return _noticeError(error, isEnglish, fallback: fallback);
  }

  String _noticeError(
    Object error,
    bool isEnglish, {
    required String fallback,
  }) {
    if (error is DioException) {
      switch (error.type) {
        case DioExceptionType.connectionError:
        case DioExceptionType.connectionTimeout:
        case DioExceptionType.sendTimeout:
        case DioExceptionType.receiveTimeout:
          return isEnglish
              ? 'Check your internet connection and try again.'
              : 'इंटरनेट कनेक्शन जांचें और फिर कोशिश करें।';
        default:
          break;
      }
    }
    return apiServerErrorText(error) ?? fallback;
  }

  Widget _buildPageStatus(bool isEnglish) {
    if (_loading) return const CircularProgressIndicator();

    final error = _error;
    if (error != null) {
      final message = _noticeLoadError(
        error,
        isEnglish,
        fallback: isEnglish
            ? 'Could not load notices.'
            : 'सूचनाएं लोड नहीं हो सकीं।',
      );

      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(message, textAlign: TextAlign.center),
          TextButton(
            onPressed: _busy ? null : _loadPage,
            child: Text(isEnglish ? 'Retry' : 'फिर कोशिश करें'),
          ),
        ],
      );
    }

    if (_hasMore) {
      return TextButton(
        onPressed: _busy ? null : _loadPage,
        child: Text(isEnglish ? 'Load more' : 'और लोड करें'),
      );
    }

    return Text(isEnglish ? 'No notices yet.' : 'अभी कोई सूचना नहीं है।');
  }

  Widget _buildNoticeCard(
    BuildContext context,
    NoticeModel notice,
    bool isAdmin,
  ) {
    final isEnglish = Localizations.localeOf(context).languageCode == 'en';
    final createdAt = notice.createdAt;
    return Card(
      clipBehavior: Clip.antiAlias,
      margin: const EdgeInsets.only(bottom: 16),
      color: ThemeConfig.surface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: ThemeConfig.border),
      ),
      child: InkWell(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) =>
                NoticeDetailScreen(noticeId: notice.id, notice: notice),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 4,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: ThemeConfig.primaryLight.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      noticeCategoryLabel(notice.category, isEnglish),
                      style: const TextStyle(
                        color: ThemeConfig.primary,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  if (createdAt != null)
                    Text(
                      MaterialLocalizations.of(
                        context,
                      ).formatCompactDate(createdAt.toLocal()),
                      style: const TextStyle(
                        fontSize: 12,
                        color: ThemeConfig.textHint,
                      ),
                    ),
                  if (isAdmin)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: isEnglish ? 'Edit' : 'संपादित करें',
                          icon: const Icon(Icons.edit_outlined, size: 20),
                          onPressed: _busy ? null : () => _editNotice(notice),
                        ),
                        IconButton(
                          tooltip: isEnglish ? 'Delete' : 'हटाएं',
                          icon: const Icon(Icons.delete_outline, size: 20),
                          onPressed: _busy ? null : () => _deleteNotice(notice),
                        ),
                      ],
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                notice.title,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: ThemeConfig.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                notice.content,
                style: const TextStyle(
                  fontSize: 13,
                  color: ThemeConfig.textSecondary,
                  height: 1.45,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
