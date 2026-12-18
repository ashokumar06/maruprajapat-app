import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/auth_provider.dart';
import '../../config/theme_config.dart';
import '../../services/api_client.dart';
import '../../services/api_error.dart';

/// Admin list of open content reports with resolve / hide / delete actions.
class ContentReportsScreen extends StatelessWidget {
  const ContentReportsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final uid = context.select((AuthProvider auth) => auth.firebaseUser?.uid);
    return uid == null
        ? Scaffold(appBar: AppBar())
        : _ReportQueue(key: ValueKey(uid), uid: uid);
  }
}

class _ReportQueue extends StatefulWidget {
  const _ReportQueue({super.key, required this.uid});

  final String uid;

  @override
  State<_ReportQueue> createState() => _ContentReportsScreenState();
}

class _ContentReportsScreenState extends State<_ReportQueue> {
  bool get _isCurrent =>
      context.read<AuthProvider>().firebaseUser?.uid == widget.uid;

  String _label(String english, String hindi) =>
      Localizations.localeOf(context).languageCode == 'en' ? english : hindi;

  Map<String, String> get _reasonLabels => {
    'spam': _label('Spam', 'स्पैम'),
    'abuse': _label('Abuse', 'अपमानजनक'),
    'nudity': _label('Nudity', 'अश्लील'),
    'hate': _label('Hate', 'नफरत'),
    'other': _label('Other', 'अन्य'),
  };

  List<Map<String, dynamic>> _reports = [];
  bool _loading = false;
  Object? _error;
  final Set<int> _pending = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!mounted || !_isCurrent || _loading || _pending.isNotEmpty) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final response = await ApiClient().dio.get(
        '/api/v1/reports',
        options: ApiClient.forUser(widget.uid),
        queryParameters: {'status': 'open', 'per_page': 100},
      );
      final items = (response.data['items'] as List? ?? [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      if (!mounted || !_isCurrent) return;
      setState(() => _reports = items);
    } catch (e) {
      if (!mounted || !_isCurrent) return;
      if (_reports.isNotEmpty) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(apiErrorMessage(context, e))));
      } else {
        setState(() => _error = e);
      }
    } finally {
      if (mounted && _isCurrent) setState(() => _loading = false);
    }
  }

  Future<void> _act(Map<String, dynamic> report, String action) async {
    final id = report['id'] as int;
    if (!mounted || !_isCurrent || _loading || _pending.contains(id)) return;

    setState(() => _pending.add(id));
    try {
      if (action == 'delete') {
        final commentId = report['comment_id'];
        final postId = report['post_id'];
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialogContext) {
            final uid = dialogContext.select(
              (AuthProvider auth) => auth.firebaseUser?.uid,
            );
            if (!mounted || uid != widget.uid) {
              return AlertDialog(
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(dialogContext, false),
                    child: Text(
                      MaterialLocalizations.of(dialogContext).closeButtonLabel,
                    ),
                  ),
                ],
              );
            }
            return AlertDialog(
              scrollable: true,
              title: Text(
                commentId != null
                    ? _label(
                        'Delete comment #$commentId?',
                        'टिप्पणी #$commentId हटाएँ?',
                      )
                    : _label('Delete post #$postId?', 'पोस्ट #$postId हटाएँ?'),
              ),
              content: Text(
                _label(
                  'This removes the reported content for everyone.',
                  'रिपोर्ट की गई सामग्री सभी के लिए हट जाएगी।',
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext, false),
                  child: Text(_label('Cancel', 'रद्द करें')),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext, true),
                  child: Text(
                    _label('Delete', 'हटाएँ'),
                    style: const TextStyle(color: ThemeConfig.error),
                  ),
                ),
              ],
            );
          },
        );
        if (!mounted || !_isCurrent || confirmed != true) return;
      }
      await ApiClient().dio.patch(
        '/api/v1/reports/$id',
        options: ApiClient.forUser(widget.uid),
        data: {'action': action},
      );
      if (!mounted || !_isCurrent) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_label('Report handled.', 'रिपोर्ट निपटा दी गई।')),
        ),
      );
      setState(() => _reports.removeWhere((item) => item['id'] == id));
    } catch (e) {
      if (!mounted || !_isCurrent) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(apiErrorMessage(context, e))));
    } finally {
      if (mounted && _isCurrent) setState(() => _pending.remove(id));
    }
    if (mounted && _isCurrent) await _load();
  }

  Widget _buildReport(Map<String, dynamic> report) {
    final id = report['id'] as int;
    final isComment = report['comment_id'] != null;
    final busy = _pending.contains(id);
    final note = report['note'] as String?;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${isComment ? _label('Comment', 'टिप्पणी') : _label('Post', 'पोस्ट')} #${isComment ? report['comment_id'] : report['post_id']}'
              ' · ${_reasonLabels[report['reason']] ?? report['reason']}',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            Text(
              report['target_preview'] as String? ??
                  _label('(No text)', '(कोई टेक्स्ट नहीं)'),
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
            ),
            if (note != null && note.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                _label('Note: $note', 'नोट: $note'),
                style: const TextStyle(color: ThemeConfig.textSecondary),
              ),
            ],
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                TextButton(
                  onPressed: busy ? null : () => _act(report, 'resolve'),
                  child: Text(_label('Resolve', 'ठीक है (Resolve)')),
                ),
                if (!isComment)
                  TextButton(
                    onPressed: busy ? null : () => _act(report, 'hide'),
                    child: Text(_label('Hide', 'छिपाएँ (Hide)')),
                  ),
                TextButton(
                  onPressed: busy ? null : () => _act(report, 'delete'),
                  child: Text(
                    _label('Delete', 'हटाएँ (Delete)'),
                    style: const TextStyle(color: ThemeConfig.error),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    Widget body;
    if (_loading && _reports.isEmpty) {
      body = const Center(child: CircularProgressIndicator());
    } else if (_error != null && _reports.isEmpty) {
      body = ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          const SizedBox(height: 120),
          Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    apiErrorMessage(context, _error!),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: ThemeConfig.textSecondary),
                  ),
                  const SizedBox(height: 12),
                  ElevatedButton(
                    onPressed: _loading ? null : _load,
                    child: Text(_label('Retry', 'पुनः प्रयास करें')),
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    } else if (_reports.isEmpty) {
      body = ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          const SizedBox(height: 160),
          Center(
            child: Text(
              _label('No open reports.', 'कोई खुली रिपोर्ट नहीं है।'),
              style: const TextStyle(color: ThemeConfig.textSecondary),
            ),
          ),
        ],
      );
    } else {
      body = ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(12),
        children: [for (final r in _reports) _buildReport(r)],
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(_label('Reported content', 'रिपोर्ट की गई सामग्री')),
      ),
      body: RefreshIndicator(onRefresh: _load, child: body),
    );
  }
}
