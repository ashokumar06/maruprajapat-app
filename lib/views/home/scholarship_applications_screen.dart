import 'package:flutter/material.dart';
import '../../config/theme_config.dart';
import '../../services/api_client.dart';
import '../../services/api_error.dart';
import '../widgets/directory_app_bar.dart';
import '../widgets/route_owner.dart';

/// One application as seen by an admin (no applicant contact details).
class AdminScholarshipApplication {
  final int id;
  final String? applicantName;
  final String status;
  final String? appliedAt;
  final String? adminNote;

  const AdminScholarshipApplication({
    required this.id,
    this.applicantName,
    required this.status,
    this.appliedAt,
    this.adminNote,
  });

  factory AdminScholarshipApplication.fromJson(Map<String, dynamic> json) {
    return AdminScholarshipApplication(
      id: json['id'] as int,
      applicantName: json['applicant_name'] as String?,
      status: json['status']?.toString() ?? 'pending',
      appliedAt: json['applied_at'] as String?,
      adminNote: json['admin_note'] as String?,
    );
  }
}

/// Admin-only list of applications for one scholarship with approve/reject.
class ScholarshipApplicationsScreen extends StatefulWidget {
  final int scholarshipId;
  final String title;

  const ScholarshipApplicationsScreen({
    super.key,
    required this.scholarshipId,
    required this.title,
  });

  @override
  State<ScholarshipApplicationsScreen> createState() =>
      _ScholarshipApplicationsScreenState();
}

class _ScholarshipApplicationsScreenState
    extends State<ScholarshipApplicationsScreen>
    with RouteOwner<ScholarshipApplicationsScreen> {
  @override
  Widget buildOwnerView(BuildContext context) =>
      _ReviewQueue(widget, ownerUid!, () => isOwner);
}

class _ReviewQueue extends StatefulWidget {
  const _ReviewQueue(this.screen, this.uid, this.isOwner);

  final ScholarshipApplicationsScreen screen;
  final String uid;
  final bool Function() isOwner;

  @override
  State<_ReviewQueue> createState() => _ReviewQueueState();
}

class _ReviewQueueState extends State<_ReviewQueue> {
  bool get _active => mounted && widget.isOwner();

  static const int _perPage = 20;

  List<AdminScholarshipApplication> _items = [];
  bool _loading = true;
  bool _loadingMore = false;
  String? _loadError;
  String? _loadMoreError;
  int _page = 1;
  int _totalPages = 1;
  int _request = 0;
  final Set<int> _updating = {};

  bool get _english => Localizations.localeOf(context).languageCode == 'en';

  bool get _hasMore => _page < _totalPages;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<Map<String, dynamic>> _fetch(int page) async {
    final res = await ApiClient().dio.get(
      '/api/v1/scholarships/${widget.screen.scholarshipId}/applications',
      options: ApiClient.forUser(widget.uid),
      queryParameters: {'page': page, 'per_page': _perPage},
    );
    return res.data as Map<String, dynamic>;
  }

  List<AdminScholarshipApplication> _parse(Map<String, dynamic> data) =>
      (data['items'] as List)
          .map((e) => AdminScholarshipApplication.fromJson(e as Map<String, dynamic>))
          .toList();

  Future<void> _refresh() async {
    if (!_active || _updating.isNotEmpty) return;
    final request = ++_request;
    setState(() {
      _loading = true;
      _loadError = null;
      _loadMoreError = null;
      _loadingMore = false;
    });
    try {
      final data = await _fetch(1);
      if (!_active || request != _request) return;
      setState(() {
        _items = _parse(data);
        _page = 1;
        _totalPages = data['total_pages'] as int? ?? 1;
      });
    } catch (error) {
      if (_active && request == _request) {
        setState(() => _loadError = apiErrorText(error, isEnglish: _english));
      }
    } finally {
      if (_active && request == _request) setState(() => _loading = false);
    }
  }

  Future<void> _loadMore() async {
    if (!_active || _loading || _loadingMore || !_hasMore) return;
    final request = _request;
    setState(() {
      _loadingMore = true;
      _loadMoreError = null;
    });
    try {
      final data = await _fetch(_page + 1);
      if (!_active || request != _request) return;
      final known = _items.map((e) => e.id).toSet();
      setState(() {
        _items = [..._items, ..._parse(data).where((e) => known.add(e.id))];
        _page += 1;
        _totalPages = data['total_pages'] as int? ?? _totalPages;
      });
    } catch (error) {
      if (_active && request == _request) {
        setState(() => _loadMoreError = apiErrorText(error, isEnglish: _english));
      }
    } finally {
      if (_active && request == _request) setState(() => _loadingMore = false);
    }
  }

  Future<void> _setStatus(AdminScholarshipApplication item, String status) async {
    if (!_active || _loading || _updating.contains(item.id)) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _updating.add(item.id));
    String message;
    try {
      final res = await ApiClient().dio.patch(
        '/api/v1/scholarships/applications/${item.id}/status',
        options: ApiClient.forUser(widget.uid),
        data: {'status': status},
      );
      final updated =
          AdminScholarshipApplication.fromJson(res.data as Map<String, dynamic>);
      if (_active) {
        setState(() {
          _items = [for (final e in _items) e.id == updated.id ? updated : e];
        });
      }
      if (!_active) return;
      message = status == 'approved'
          ? (_english ? 'Application approved' : 'आवेदन स्वीकृत किया गया')
          : (_english ? 'Application rejected' : 'आवेदन अस्वीकृत किया गया');
    } catch (error) {
      if (!_active) return;
      message = apiErrorText(error, isEnglish: _english);
    }
    if (!_active) return;
    setState(() => _updating.remove(item.id));
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  String _statusLabel(String status) {
    switch (status) {
      case 'approved':
        return _english ? 'Approved' : 'स्वीकृत';
      case 'rejected':
        return _english ? 'Rejected' : 'अस्वीकृत';
      default:
        return _english ? 'Pending' : 'लंबित';
    }
  }

  static Color _statusColor(String status) {
    switch (status) {
      case 'approved':
        return ThemeConfig.success;
      case 'rejected':
        return ThemeConfig.error;
      default:
        return ThemeConfig.textSecondary;
    }
  }

  static String _formatDate(String? iso) {
    final d = iso == null ? null : DateTime.tryParse(iso)?.toLocal();
    if (d == null) return '';
    return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
  }

  @override
  Widget build(BuildContext context) {
    final canLeave = _updating.isEmpty;
    return PopScope(
      canPop: canLeave,
      child: Scaffold(
        appBar: directoryAppBar(
          context,
          _english
              ? 'Applications — ${widget.screen.title}'
              : 'आवेदन — ${widget.screen.title}',
          automaticallyImplyLeading: canLeave,
        ),
        body: _buildBody(),
      ),
    );
  }

  Widget _buildBody() {
    if (_loading && _items.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    final loadError = _loadError;
    if (loadError != null && _items.isEmpty) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(loadError, textAlign: TextAlign.center),
              TextButton(onPressed: _refresh, child: Text(_english ? 'Retry' : 'फिर से कोशिश करें')),
            ],
          ),
        ),
      );
    }
    if (_items.isEmpty) {
      return RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            const SizedBox(height: 120),
            Center(child: Text(_english ? 'No applications yet' : 'अभी कोई आवेदन नहीं')),
          ],
        ),
      );
    }
    final headerCount = loadError != null ? 1 : 0;
    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(12),
        itemCount:
            headerCount + _items.length + (_hasMore || _loadMoreError != null ? 1 : 0),
        itemBuilder: (context, index) {
          if (loadError != null && index == 0) {
            return ListTile(
              title: Text(loadError),
              subtitle: TextButton(
                onPressed: _updating.isEmpty ? _refresh : null,
                child: Text(_english ? 'Retry' : 'फिर से कोशिश करें'),
              ),
            );
          }
          final itemIndex = index - headerCount;
          if (itemIndex >= _items.length) return _buildFooter();
          return _buildCard(_items[itemIndex]);
        },
      ),
    );
  }

  Widget _buildFooter() {
    if (_loadingMore) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    final loadMoreError = _loadMoreError;
    if (loadMoreError != null) {
      return ListTile(
        title: Text(loadMoreError),
        subtitle: TextButton(
          onPressed: _loadMore,
          child: Text(_english ? 'Retry' : 'फिर से कोशिश करें'),
        ),
      );
    }
    return Center(
      child: TextButton(
        onPressed: _loadMore,
        child: Text(_english ? 'Show more' : 'और देखें'),
      ),
    );
  }

  Widget _buildCard(AdminScholarshipApplication item) {
    final busy = _updating.contains(item.id);
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              item.applicantName ??
                  (_english ? 'Member #${item.id}' : 'सदस्य #${item.id}'),
              style: const TextStyle(fontWeight: FontWeight.bold, color: ThemeConfig.textPrimary),
            ),
            const SizedBox(height: 4),
            Text(
              '${_statusLabel(item.status)}  •  ${_formatDate(item.appliedAt)}',
              style: TextStyle(color: _statusColor(item.status)),
            ),
            if (item.adminNote != null && item.adminNote!.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(item.adminNote!, style: const TextStyle(color: ThemeConfig.textSecondary)),
            ],
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.end,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 4,
                runSpacing: 4,
                children: [
                  if (busy)
                    const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  TextButton(
                    onPressed: _loading || busy || item.status == 'rejected'
                        ? null
                        : () => _setStatus(item, 'rejected'),
                    child: Text(_english ? 'Reject' : 'अस्वीकार'),
                  ),
                  ElevatedButton(
                    onPressed: _loading || busy || item.status == 'approved'
                        ? null
                        : () => _setStatus(item, 'approved'),
                    child: Text(_english ? 'Approve' : 'स्वीकार'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
