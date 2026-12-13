import 'package:flutter/material.dart';
import '../../config/theme_config.dart';
import '../../services/api_client.dart';
import '../../services/api_error.dart';

/// Admin list of open content reports with resolve / hide / delete actions.
class ContentReportsScreen extends StatefulWidget {
  const ContentReportsScreen({super.key});

  @override
  State<ContentReportsScreen> createState() => _ContentReportsScreenState();
}

class _ContentReportsScreenState extends State<ContentReportsScreen> {
  static const _reasonLabels = {
    'spam': 'स्पैम',
    'abuse': 'अपमानजनक',
    'nudity': 'अश्लील',
    'hate': 'नफरत',
    'other': 'अन्य',
  };

  List<Map<String, dynamic>> _reports = [];
  bool _loading = true;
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
      final response = await ApiClient().dio.get(
        '/api/v1/reports',
        queryParameters: {'status': 'open', 'per_page': 100},
      );
      final items = (response.data['items'] as List? ?? [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      if (!mounted) return;
      setState(() => _reports = items);
    } catch (e) {
      if (!mounted) return;
      if (_reports.isNotEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(apiErrorText(e))),
        );
      } else {
        setState(() => _error = apiErrorText(e));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _act(Map<String, dynamic> report, String action) async {
    final id = report['id'] as int;
    if (_loading || _pending.contains(id)) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _pending.add(id));
    try {
      await ApiClient().dio.patch(
        '/api/v1/reports/$id',
        data: {'action': action},
      );
      messenger.showSnackBar(
        const SnackBar(content: Text('रिपोर्ट निपटा दी गई।')),
      );
      await _load();
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(apiErrorText(e))));
    } finally {
      if (mounted) setState(() => _pending.remove(id));
    }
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
              '${isComment ? 'टिप्पणी' : 'पोस्ट'} #${isComment ? report['comment_id'] : report['post_id']}'
              ' · ${_reasonLabels[report['reason']] ?? report['reason']}',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            Text(
              report['target_preview'] as String? ?? '(कोई टेक्स्ट नहीं)',
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
            ),
            if (note != null && note.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                'नोट: $note',
                style: const TextStyle(color: ThemeConfig.textSecondary),
              ),
            ],
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                TextButton(
                  onPressed: busy ? null : () => _act(report, 'resolve'),
                  child: const Text('ठीक है (Resolve)'),
                ),
                if (!isComment)
                  TextButton(
                    onPressed: busy ? null : () => _act(report, 'hide'),
                    child: const Text('छिपाएँ (Hide)'),
                  ),
                TextButton(
                  onPressed: busy ? null : () => _act(report, 'delete'),
                  child: const Text(
                    'हटाएँ (Delete)',
                    style: TextStyle(color: ThemeConfig.error),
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
                    _error!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: ThemeConfig.textSecondary),
                  ),
                  const SizedBox(height: 12),
                  ElevatedButton(
                    onPressed: _loading ? null : _load,
                    child: const Text('पुनः प्रयास करें'),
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
        children: const [
          SizedBox(height: 160),
          Center(
            child: Text(
              'कोई खुली रिपोर्ट नहीं है।',
              style: TextStyle(color: ThemeConfig.textSecondary),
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
      appBar: AppBar(title: const Text('रिपोर्ट की गई सामग्री')),
      body: RefreshIndicator(onRefresh: _load, child: body),
    );
  }
}
