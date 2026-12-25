import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../config/theme_config.dart';
import '../../services/api_client.dart';
import '../../services/api_error.dart';
import '../widgets/route_owner.dart';

/// Admin response list or one submission owned by the current user.
class FormResponsesScreen extends StatefulWidget {
  final int? formId;
  final int? responseId;
  final String title;
  final Map<String, String> fieldLabels;
  final Set<String> attachmentFieldIds;

  const FormResponsesScreen({
    super.key,
    required int this.formId,
    required this.title,
    this.fieldLabels = const {},
    this.attachmentFieldIds = const {},
  }) : responseId = null;

  const FormResponsesScreen.mine({
    super.key,
    required int this.responseId,
    required this.title,
  })  : formId = null,
        fieldLabels = const {},
        attachmentFieldIds = const {};

  @override
  State<FormResponsesScreen> createState() => _FormResponsesScreenState();
}

class _FormResponsesScreenState extends State<FormResponsesScreen>
    with RouteOwner<FormResponsesScreen> {
  @override
  Widget buildOwnerView(BuildContext context) => _Responses(widget, ownerUid!);
}

class _Responses extends StatefulWidget {
  const _Responses(this.form, this.uid);

  final FormResponsesScreen form;
  final String uid;

  @override
  State<_Responses> createState() => _ResponsesState();
}

class _ResponsesState extends State<_Responses> {
  bool get _isEnglish => Localizations.localeOf(context).languageCode == 'en';

  String _label(String en, String hi) =>
      _isEnglish ? en : hi;

  static const int _perPage = 20;

  List<Map<String, dynamic>> _items = [];
  bool _isLoading = false;
  bool _isLoadingMore = false;
  String? _error;
  String? _loadMoreError;
  int _page = 1;
  int _totalPages = 1;
  int _total = 0;
  int _request = 0;
  late Map<String, String> _labels = widget.form.fieldLabels;
  late Set<String> _attachments = widget.form.attachmentFieldIds;

  void _readFields(Map data) {
    final fields = (data['fields'] as List).whereType<Map>();
    _labels = {
      for (final field in fields)
        if ((field['label'] as String).trim().isNotEmpty)
          '${field['id']}': field['label'].trim(),
    };
    _attachments = {
      for (final field in fields)
        if (const {'file', 'upload', 'image'}
            .contains(field['field_type'].toString().toLowerCase()))
          '${field['id']}',
    };
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  List<Map<String, dynamic>> _parseItems(dynamic data) {
    final raw = data is Map ? data['items'] : null;
    return (raw is List ? raw : const [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  Future<Response<dynamic>> _fetch(int page) => ApiClient().dio.get(
        '/api/v1/forms/${widget.form.formId}/responses',
        options: ApiClient.forUser(widget.uid),
        queryParameters: {'page': page, 'per_page': _perPage},
      );

  Future<void> _load() async {
    if (_isLoading) return;
    final request = ++_request;
    setState(() {
      _isLoading = true;
      _isLoadingMore = false;
      _error = null;
      _loadMoreError = null;
    });
    try {
      final responseId = widget.form.responseId;
      if (responseId != null) {
        final result = await ApiClient().dio.get<Map<String, dynamic>>(
          '/api/v1/forms/responses/my/$responseId',
          options: ApiClient.forUser(widget.uid),
        );
        if (!mounted || request != _request) return;
        final item = result.data!;
        _readFields(item);
        setState(() {
          _items = [item];
          _isLoading = false;
        });
        return;
      }
      if (_labels.isEmpty) {
        final result = await ApiClient().dio.get<Map<String, dynamic>>(
          '/api/v1/forms/${widget.form.formId}',
          options: ApiClient.forUser(widget.uid),
        );
        if (!mounted || request != _request) return;
        _readFields(result.data!);
      }
      final r = await _fetch(1);
      final data = r.data;
      if (!mounted || request != _request) return;
      setState(() {
        _items = _parseItems(data);
        _page = 1;
        _totalPages = (data is Map ? (data['total_pages'] as num?)?.toInt() : null) ?? 1;
        _total = (data is Map ? (data['total'] as num?)?.toInt() : null) ?? _items.length;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted || request != _request) return;
      setState(() {
        _error = apiErrorText(e, isEnglish: _isEnglish);
        _isLoading = false;
      });
    }
  }

  Future<void> _loadMore() async {
    if (_isLoading || _isLoadingMore || _error != null || _page >= _totalPages) return;
    final request = _request;
    setState(() {
      _isLoadingMore = true;
      _loadMoreError = null;
    });
    try {
      final r = await _fetch(_page + 1);
      final data = r.data;
      if (!mounted || request != _request) return;
      final seen = _items.map((e) => e['id']).toSet();
      setState(() {
        _items = [..._items, ..._parseItems(data).where((e) => !seen.contains(e['id']))];
        _page += 1;
        _totalPages = (data is Map ? (data['total_pages'] as num?)?.toInt() : null) ?? _totalPages;
        _isLoadingMore = false;
      });
    } catch (e) {
      if (!mounted || request != _request) return;
      setState(() {
        _isLoadingMore = false;
        _loadMoreError = apiErrorText(e, isEnglish: _isEnglish);
      });
    }
  }

  String _formatDate(dynamic raw) {
    final d = raw is String ? DateTime.tryParse(raw)?.toLocal() : null;
    return d == null ? '-' : '${d.day}/${d.month}/${d.year}';
  }

  String _formatValue(dynamic v) {
    if (v == null) return '-';
    if (v is List) return v.isEmpty ? '-' : v.map((e) => e?.toString() ?? '').join(', ');
    final s = v.toString().trim();
    return s.isEmpty ? '-' : s;
  }

  /// Answers come from members, so only plain https links can be opened.
  Uri? _attachmentUri(dynamic v) {
    final uri = v is String ? Uri.tryParse(v.trim()) : null;
    return uri != null && uri.isScheme('https') && uri.host.isNotEmpty && uri.userInfo.isEmpty
        ? uri
        : null;
  }

  Future<void> _openAttachment(Uri uri) async {
    try {
      if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
    } on PlatformException {
      // Some platforms throw instead of returning false.
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(_label('Could not open the file', 'फ़ाइल नहीं खुल सकी'))),
    );
  }

  Widget _buildValue(dynamic value, bool isAttachment) {
    final uri = isAttachment ? _attachmentUri(value) : null;
    return SelectableText(
      _formatValue(value),
      onTap: uri == null ? null : () => _openAttachment(uri),
      style: TextStyle(
        color: uri == null ? ThemeConfig.textPrimary : ThemeConfig.primary,
        fontSize: 14,
        decoration: uri == null ? null : TextDecoration.underline,
      ),
    );
  }

  Widget _buildCard(Map<String, dynamic> item) {
    final name = item['user_name']?.toString();
    final userId = item['user_id'];
    final answers = item['answers'] is Map ? Map<String, dynamic>.from(item['answers'] as Map) : <String, dynamic>{};
    final files = item['file_urls'] is Map ? Map<String, dynamic>.from(item['file_urls'] as Map) : <String, dynamic>{};
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      color: ThemeConfig.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: ThemeConfig.divider),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.form.responseId == null) ...[
              Text(
                (name == null || name.isEmpty) ? _label('User #$userId', 'उपयोगकर्ता #$userId') : '$name (#$userId)',
                style: const TextStyle(fontWeight: FontWeight.bold, color: ThemeConfig.textPrimary),
              ),
              const SizedBox(height: 4),
            ],
            Text('${_label('Submitted', 'जमा तिथि')}: ${_formatDate(item['submitted_at'])}',
                style: const TextStyle(color: ThemeConfig.textHint, fontSize: 11)),
            const Divider(color: ThemeConfig.divider),
            if (answers.isEmpty && files.isEmpty)
              Text(_label('No answers', 'कोई जवाब नहीं'), style: const TextStyle(color: ThemeConfig.textSecondary)),
            for (final (entry, isAttachment) in [
              for (final e in answers.entries) (e, _attachments.contains(e.key)),
              for (final e in files.entries) (e, true),
            ])
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _labels.containsKey(entry.key)
                          ? '${_labels[entry.key]} (#${entry.key})'
                          : entry.key,
                      style: const TextStyle(color: ThemeConfig.textSecondary, fontSize: 12),
                    ),
                    _buildValue(entry.value, isAttachment),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_isLoading && _items.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _items.isEmpty) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error!, textAlign: TextAlign.center),
              TextButton(onPressed: _load, child: Text(_label('Retry', 'फिर से कोशिश करें'))),
            ],
          ),
        ),
      );
    }
    if (_items.isEmpty) {
      return RefreshIndicator(
        onRefresh: _load,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: Text(
                  _label('No responses yet.', 'अभी तक कोई जवाब नहीं आया।'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 15, color: ThemeConfig.textSecondary),
                ),
              ),
            ),
          ],
        ),
      );
    }
    final error = _error;
    final showLoadMore = !_isLoading && error == null && _page < _totalPages;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        itemCount: _items.length + (error != null || showLoadMore ? 1 : 0),
        itemBuilder: (context, index) {
          if (error != null) {
            if (index == 0) {
              return Column(
                children: [
                  Text(error, textAlign: TextAlign.center),
                  TextButton(onPressed: _load, child: Text(_label('Retry', 'फिर से कोशिश करें'))),
                ],
              );
            }
            return _buildCard(_items[index - 1]);
          }
          if (index >= _items.length) {
            final loadMoreError = _loadMoreError;
            if (_isLoadingMore) {
              return const Center(
                child: Padding(
                  padding: EdgeInsets.all(12),
                  child: CircularProgressIndicator(),
                ),
              );
            }
            return Column(
              children: [
                if (loadMoreError != null)
                  Text(loadMoreError, textAlign: TextAlign.center),
                TextButton(
                  onPressed: _loadMore,
                  child: Text(loadMoreError == null
                      ? _label('Load more', 'और देखें')
                      : _label('Retry', 'फिर से कोशिश करें')),
                ),
              ],
            );
          }
          return _buildCard(_items[index]);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final headerTitle = widget.form.responseId != null ||
            (_items.isEmpty && (_isLoading || _error != null))
        ? widget.form.title
        : '${widget.form.title} ($_total)';
    final headerHeight = MediaQuery.textScalerOf(context).scale(22) * 1.5 + 24;
    return Scaffold(
      backgroundColor: ThemeConfig.background,
      appBar: AppBar(
        toolbarHeight: headerHeight < kToolbarHeight ? kToolbarHeight : headerHeight,
        title: Tooltip(
          message: headerTitle,
          excludeFromSemantics: true,
          child: Text(
            headerTitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: ThemeConfig.textPrimary),
          ),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        iconTheme: const IconThemeData(color: ThemeConfig.textPrimary),
      ),
      body: _buildBody(),
    );
  }
}
