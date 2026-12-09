import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import '../../config/theme_config.dart';
import '../../models/notice_model.dart';
import '../../services/api_client.dart';

class NoticesScreen extends StatefulWidget {
  const NoticesScreen({
    super.key,
    this.category,
    this.titleEn,
    this.titleHi,
  });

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

  @override
  void initState() {
    super.initState();
    _loadPage();
  }

  Future<void> _loadPage({bool refresh = false}) async {
    if (_loading || (!refresh && !_hasMore)) return;

    final page = refresh ? 1 : _nextPage;

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final client = ApiClient().dio;
      // Local API URLs can already include the version prefix.
      final basePath = Uri.parse(client.options.baseUrl).path;
      final hasVersionPrefix = RegExp(r'/api/v1/?$').hasMatch(basePath);
      final response = await client.get<Map<String, dynamic>>(
        hasVersionPrefix ? '/notices/' : '/api/v1/notices/',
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
        if (refresh) _notices.clear();
        _notices.addAll(notices);
        _hasMore = page < totalPages;
        _nextPage = page + 1;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (!refresh || _notices.isEmpty) _error = error;
        if (refresh && _notices.isEmpty) {
          _nextPage = 1;
          _hasMore = true;
        }
      });
      if (refresh && _notices.isNotEmpty) {
        final isEnglish = Localizations.localeOf(context).languageCode == 'en';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isEnglish
                  ? 'Could not refresh notices.'
                  : 'सूचनाएं रीफ़्रेश नहीं हो सकीं।',
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEnglish = Localizations.localeOf(context).languageCode == 'en';
    return Scaffold(
      backgroundColor: ThemeConfig.background,
      appBar: AppBar(
        title: Text(
          isEnglish
              ? (widget.titleEn ?? 'Notices')
              : (widget.titleHi ?? 'समाज सूचनाएं'),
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
                  itemCount: _notices.length + (_hasMore ? 1 : 0),
                  itemBuilder: (context, index) {
                    if (index == _notices.length) {
                      return Center(child: _buildPageStatus(isEnglish));
                    }
                    return _buildNoticeCard(context, _notices[index]);
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildPageStatus(bool isEnglish) {
    if (_loading) return const CircularProgressIndicator();

    final error = _error;
    if (error != null) {
      final needsSignIn =
          error is DioException && error.response?.statusCode == 401;
      final message = needsSignIn
          ? (isEnglish
                ? 'Sign in to view notices.'
                : 'सूचनाएं देखने के लिए साइन इन करें।')
          : (isEnglish
                ? 'Could not load notices.'
                : 'सूचनाएं लोड नहीं हो सकीं।');

      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(message, textAlign: TextAlign.center),
          TextButton(
            onPressed: _loadPage,
            child: Text(isEnglish ? 'Retry' : 'फिर कोशिश करें'),
          ),
        ],
      );
    }

    if (_hasMore) {
      return TextButton(
        onPressed: _loadPage,
        child: Text(isEnglish ? 'Load more' : 'और लोड करें'),
      );
    }

    return Text(isEnglish ? 'No notices yet.' : 'अभी कोई सूचना नहीं है।');
  }

  Widget _buildNoticeCard(BuildContext context, NoticeModel notice) {
    final createdAt = notice.createdAt;
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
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
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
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
                    notice.category.replaceAll('_', ' '),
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
    );
  }
}
