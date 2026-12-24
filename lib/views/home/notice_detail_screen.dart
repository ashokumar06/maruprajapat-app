import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/share_text.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../config/app_links.dart';
import '../../config/theme_config.dart';
import '../../models/notice_model.dart';
import '../widgets/directory_app_bar.dart';
import '../widgets/link_failure_dialog.dart';
import 'notice_categories.dart';
import '../../services/api_client.dart';
import 'notices_screen.dart';

/// One notice by id (push deeplink target). Offers retry or the list on error.
class NoticeDetailScreen extends StatefulWidget {
  const NoticeDetailScreen({super.key, required this.noticeId, this.notice});

  final int noticeId;

  /// Already-loaded notice (from the list); skips the fetch.
  final NoticeModel? notice;

  @override
  State<NoticeDetailScreen> createState() => _NoticeDetailScreenState();
}

class _NoticeDetailScreenState extends State<NoticeDetailScreen> {
  NoticeModel? _notice;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _notice = widget.notice;
    if (_notice == null) _load();
  }

  Future<void> _load() async {
    try {
      final client = ApiClient().dio;
      final response = await client.get<Map<String, dynamic>>(
        '${noticesApiPath(client)}${widget.noticeId}',
      );
      final data = response.data;
      if (data == null) throw const FormatException('Invalid notice response');
      if (!mounted) return;
      setState(() => _notice = NoticeModel.fromJson(data));
    } catch (e) {
      debugPrint('Notice ${widget.noticeId} load failed: $e');
      if (!mounted) return;
      setState(() => _failed = true);
    }
  }

  Widget _buildLoadState(bool isEnglish) {
    if (!_failed) return const Center(child: CircularProgressIndicator());
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(isEnglish ? 'Could not load notice.' : 'सूचना लोड नहीं हो सकी।'),
            FilledButton(
              onPressed: () {
                if (!_failed) return;
                setState(() => _failed = false);
                _load();
              },
              child: Text(isEnglish ? 'Retry' : 'फिर कोशिश करें'),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pushReplacement(
                MaterialPageRoute(builder: (_) => const NoticesScreen()),
              ),
              child: Text(isEnglish ? 'All notices' : 'सभी सूचनाएँ'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openMedia(String url) async {
    final uri = Uri.tryParse(url.trim());
    try {
      if (uri != null &&
          uri.hasScheme &&
          await launchUrl(uri, mode: LaunchMode.externalApplication)) {
        return;
      }
    } on PlatformException {
      // Some platforms throw instead of returning false.
    }
    if (mounted) await showLinkFailureDialog(context, url.trim());
  }

  void _share(NoticeModel notice, bool isEnglish) {
    final body = notice.content.trim();
    final shortBody = shareExcerpt(body);
    final textToShare = [
      notice.title,
      if (shortBody.isNotEmpty) shortBody,
      '',
      isEnglish ? 'Download the app: $playStoreUrl' : 'ऐप डाउनलोड करें: $playStoreUrl',
    ].join('\n');
    shareText(context, textToShare);
  }

  @override
  Widget build(BuildContext context) {
    final isEnglish = Localizations.localeOf(context).languageCode == 'en';
    final notice = _notice;
    return Scaffold(
      appBar: directoryAppBar(
        context,
        isEnglish ? 'Notice' : 'सूचना',
        actions: [
          if (notice != null)
            IconButton(
              icon: const Icon(Icons.share_outlined),
              tooltip: isEnglish ? 'Share' : 'शेयर करें',
              onPressed: () => _share(notice, isEnglish),
            ),
        ],
      ),
      body: notice == null
          ? _buildLoadState(isEnglish)
          : ListView(
              padding: const EdgeInsets.all(16),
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
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    if (notice.createdAt != null)
                      Text(
                        MaterialLocalizations.of(
                          context,
                        ).formatMediumDate(notice.createdAt!.toLocal()),
                        style: const TextStyle(
                          fontSize: 12,
                          color: ThemeConfig.textHint,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                Text(
                  notice.title,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: ThemeConfig.textPrimary,
                  ),
                ),
                if (notice.authorName != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    notice.authorName!,
                    style: const TextStyle(
                      fontSize: 12,
                      color: ThemeConfig.textHint,
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                SelectableText(
                  notice.content,
                  style: const TextStyle(
                    fontSize: 14,
                    color: ThemeConfig.textSecondary,
                    height: 1.5,
                  ),
                ),
                if (notice.mediaUrl != null && notice.mediaUrl!.trim().isNotEmpty) ...[
                  const SizedBox(height: 16),
                  OutlinedButton.icon(
                    onPressed: () => _openMedia(notice.mediaUrl!),
                    icon: const Icon(Icons.attach_file),
                    label: Text(
                      isEnglish ? 'Open attachment' : 'संलग्नक खोलें',
                    ),
                  ),
                ],
              ],
            ),
    );
  }
}
