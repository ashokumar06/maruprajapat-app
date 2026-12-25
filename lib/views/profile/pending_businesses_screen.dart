import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/auth_provider.dart';
import '../../config/theme_config.dart';
import '../../models/business_model.dart';
import '../../services/api_client.dart';
import '../../services/api_error.dart';
import '../widgets/directory_app_bar.dart';

/// Admin-only list of submitted businesses awaiting approval.
class PendingBusinessesScreen extends StatelessWidget {
  const PendingBusinessesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final uid = context.select((AuthProvider auth) => auth.firebaseUser?.uid);
    return uid == null
        ? Scaffold(appBar: AppBar())
        : _PendingQueue(key: ValueKey(uid), uid: uid);
  }
}

class _PendingQueue extends StatefulWidget {
  const _PendingQueue({super.key, required this.uid});

  final String uid;

  @override
  State<_PendingQueue> createState() => _PendingBusinessesScreenState();
}

class _PendingBusinessesScreenState extends State<_PendingQueue> {
  bool get _isCurrent =>
      context.read<AuthProvider>().firebaseUser?.uid == widget.uid;

  bool get _english => Localizations.localeOf(context).languageCode == 'en';

  static const int _perPage = 20;

  final List<BusinessModel> _items = [];
  final Set<int> _approving = {};
  int _page = 1;
  int _nextOffset = 0;
  int _totalPages = 1;
  bool _isLoading = false;
  bool _isLoadingMore = false;
  Object? _error;
  Object? _pageError;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<List<BusinessModel>> _fetch(int page) async {
    final response = await ApiClient().dio.get(
      '/api/v1/businesses/pending',
      options: ApiClient.forUser(widget.uid),
      queryParameters: {'page': page, 'per_page': _perPage},
    );
    final data = response.data;
    if (response.statusCode != 200 || data is! Map || data['success'] != true) {
      throw const FormatException('Invalid pending business response');
    }
    final items = (data['items'] as List)
        .map((item) => BusinessModel.fromJson(Map<String, dynamic>.from(item as Map)))
        .toList();
    _totalPages = (data['total_pages'] as num?)?.toInt() ?? 1;
    return items;
  }

  Future<void> _load() async {
    if (!mounted || !_isCurrent || _isLoading || _isLoadingMore || _approving.isNotEmpty) return;
    setState(() {
      _isLoading = true;
      _error = null;
      _pageError = null;
    });
    try {
      final items = await _fetch(1);
      if (!mounted || !_isCurrent) return;
      setState(() {
        _page = 1;
        _nextOffset = items.length;
        _items
          ..clear()
          ..addAll(items);
      });
    } catch (e) {
      if (!mounted || !_isCurrent) return;
      if (_items.isEmpty) {
        setState(() => _error = e);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(apiErrorText(e, isEnglish: _english))),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _loadMore() async {
    if (!mounted || !_isCurrent || _isLoading || _isLoadingMore || _approving.isNotEmpty || _page >= _totalPages) return;
    setState(() {
      _pageError = null;
      _isLoadingMore = true;
    });
    try {
      // New submissions can push seen rows onto the next server page.
      // Deduplicated list length then understates the offset.
      final nextPage = _nextOffset ~/ _perPage + 1;
      final items = await _fetch(nextPage);
      if (!mounted || !_isCurrent) return;
      final existing = _items.map((b) => b.id).toSet();
      setState(() {
        _page = nextPage;
        _nextOffset = (nextPage - 1) * _perPage + items.length;
        _items.addAll(items.where((b) => !existing.contains(b.id)));
      });
    } catch (e) {
      if (mounted && _isCurrent) {
        setState(() => _pageError = e);
      }
    } finally {
      if (mounted) setState(() => _isLoadingMore = false);
    }
  }

  void _removePending(int id) {
    setState(() {
      _items.removeWhere((business) => business.id == id);
      // Approval and rejection shift later rows back one position.
      if (_nextOffset > 0) _nextOffset--;
    });
  }

  Future<void> _approve(BusinessModel business) async {
    if (!mounted || !_isCurrent || _isLoading || _isLoadingMore || _approving.contains(business.id)) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _approving.add(business.id));
    try {
      final response = await ApiClient().dio.patch(
        '/api/v1/businesses/${business.id}/approve',
        options: ApiClient.forUser(widget.uid),
      );
      if (!mounted || !_isCurrent) return;
      if (response.statusCode == 200) {
        _removePending(business.id);
        messenger.showSnackBar(
          SnackBar(content: Text(_english ? 'Approved "${business.businessName}"' : '"${business.businessName}" अनुमोदित किया गया')),
        );
      } else {
        messenger.showSnackBar(
          SnackBar(content: Text(_english ? 'Could not approve. Please try again.' : 'अनुमोदन नहीं हो सका। कृपया पुनः प्रयास करें।')),
        );
      }
    } catch (e) {
      if (mounted && _isCurrent) {
        messenger.showSnackBar(SnackBar(content: Text(apiErrorText(e, isEnglish: _english))));
      }
    } finally {
      if (mounted) setState(() => _approving.remove(business.id));
    }
  }

  Future<String?> _askRejectReason(BusinessModel business) async {
    final english = _english;
    var reason = '';
    return showDialog<String>(
      context: context,
      builder: (dialogContext) {
        final uid = dialogContext.select((AuthProvider auth) => auth.firebaseUser?.uid);
        if (!mounted || uid != widget.uid) {
          return AlertDialog(
            scrollable: true,
            title: Text(english ? 'Account changed' : 'खाता बदल गया है'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: Text(english ? 'Close' : 'बंद करें'),
              ),
            ],
          );
        }
        return PopScope<String>(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) async {
            if (didPop) return;
            final discard = reason.trim().isEmpty ||
                await showDialog<bool>(
                  context: dialogContext,
                  builder: (prompt) => AlertDialog(
                    scrollable: true,
                    title: Text(english ? 'Discard rejection reason?' : 'अस्वीकृति का कारण हटाएँ?'),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(prompt, false),
                        child: Text(english ? 'Keep editing' : 'लिखना जारी रखें'),
                      ),
                      TextButton(
                        onPressed: () => Navigator.pop(prompt, true),
                        child: Text(english ? 'Discard' : 'हटाएँ'),
                      ),
                    ],
                  ),
                ) == true;
            if (discard && dialogContext.mounted) Navigator.pop(dialogContext);
          },
          child: AlertDialog(
            scrollable: true,
            title: Text(english ? 'Reject business?' : 'व्यवसाय अस्वीकृत करें?'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(english ? '"${business.businessName}" will be removed from the pending list.' : '"${business.businessName}" लंबित सूची से हट जाएगा।'),
                const SizedBox(height: 12),
                TextField(
                  onChanged: (value) => reason = value,
                  maxLength: 500,
                  maxLines: 3,
                  minLines: 1,
                  decoration: InputDecoration(labelText: english ? 'Reason (optional)' : 'कारण (वैकल्पिक)'),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).maybePop(),
                child: Text(english ? 'Cancel' : 'रद्द करें'),
              ),
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(reason.trim()),
                style: TextButton.styleFrom(foregroundColor: Colors.red),
                child: Text(english ? 'Reject' : 'अस्वीकृत करें'),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _reject(BusinessModel business) async {
    if (!mounted || !_isCurrent || _isLoading || _isLoadingMore || _approving.contains(business.id)) return;
    final reason = await _askRejectReason(business);
    if (reason == null || !mounted || !_isCurrent || _approving.contains(business.id)) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _approving.add(business.id));
    try {
      final response = await ApiClient().dio.patch(
        '/api/v1/businesses/${business.id}/reject',
        options: ApiClient.forUser(widget.uid),
        data: reason.isEmpty ? null : {'reason': reason},
      );
      if (!mounted || !_isCurrent) return;
      if (response.statusCode == 200) {
        _removePending(business.id);
        messenger.showSnackBar(
          SnackBar(content: Text(_english ? 'Rejected "${business.businessName}"' : '"${business.businessName}" अस्वीकृत किया गया')),
        );
      } else {
        messenger.showSnackBar(
          SnackBar(content: Text(_english ? 'Could not reject. Please try again.' : 'अस्वीकृत नहीं हो सका। कृपया पुनः प्रयास करें।')),
        );
      }
    } catch (e) {
      if (mounted && _isCurrent) {
        messenger.showSnackBar(SnackBar(content: Text(apiErrorText(e, isEnglish: _english))));
      }
    } finally {
      if (mounted) setState(() => _approving.remove(business.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ThemeConfig.background,
      appBar: directoryAppBar(
        context,
        _english ? 'Pending businesses' : 'लंबित व्यवसाय',
      ),
      body: _buildBody(context),
    );
  }

  Widget _buildBody(BuildContext context) {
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
              Text(
                apiErrorText(_error!, isEnglish: _english),
                textAlign: TextAlign.center,
                style: const TextStyle(color: ThemeConfig.textSecondary),
              ),
              const SizedBox(height: 12),
              ElevatedButton(onPressed: _load, child: Text(_english ? 'Retry' : 'पुनः प्रयास करें')),
            ],
          ),
        ),
      );
    }
    final hasMore = _page < _totalPages;
    if (_items.isEmpty && !hasMore) {
      return RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            const SizedBox(height: 160),
            Center(
              child: Text(
                _english ? 'No businesses pending approval.' : 'कोई लंबित व्यवसाय नहीं है।',
                style: const TextStyle(color: ThemeConfig.textSecondary),
              ),
            ),
          ],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        itemCount: _items.length + (hasMore ? 1 : 0),
        itemBuilder: (context, index) {
          if (index >= _items.length) {
            return Center(
              child: _isLoadingMore
                  ? const Padding(
                      padding: EdgeInsets.all(12),
                      child: CircularProgressIndicator(),
                    )
                  : TextButton(
                      onPressed: _isLoading || _approving.isNotEmpty
                          ? null
                          : _loadMore,
                      child: _pageError == null
                          ? Text(_english ? 'Show more' : 'और देखें')
                          : Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  apiErrorText(_pageError!, isEnglish: _english),
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(color: ThemeConfig.textSecondary),
                                ),
                                const SizedBox(height: 8),
                                Text(_english ? 'Retry' : 'पुनः प्रयास करें'),
                              ],
                            ),
                    ),
            );
          }
          return _buildCard(_items[index]);
        },
      ),
    );
  }

  Widget _buildCard(BusinessModel business) {
    final isApproving = _approving.contains(business.id);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: ThemeConfig.divider),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              business.businessName,
              style: const TextStyle(
                color: ThemeConfig.textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '${business.ownerName} • ${business.category}',
              style: const TextStyle(color: ThemeConfig.textSecondary),
            ),
            if (business.mobile != null && business.mobile!.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(business.mobile!, style: const TextStyle(color: ThemeConfig.textSecondary)),
            ],
            if (business.address != null && business.address!.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(business.address!, style: const TextStyle(color: ThemeConfig.textSecondary)),
            ],
            if (business.description != null && business.description!.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(business.description!, style: const TextStyle(color: ThemeConfig.textPrimary)),
            ],
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: isApproving || _isLoading || _isLoadingMore
                        ? null
                        : () => _reject(business),
                    style: OutlinedButton.styleFrom(foregroundColor: Colors.red),
                    icon: const Icon(Icons.close),
                    label: Text(_english ? 'Reject' : 'अस्वीकृत करें'),
                  ),
                  ElevatedButton.icon(
                    onPressed: isApproving || _isLoading || _isLoadingMore
                        ? null
                        : () => _approve(business),
                    icon: isApproving
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.check),
                    label: Text(_english ? 'Approve' : 'अनुमोदित करें'),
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
