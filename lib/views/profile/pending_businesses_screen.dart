import 'package:flutter/material.dart';
import '../../config/theme_config.dart';
import '../../models/business_model.dart';
import '../../services/api_client.dart';
import '../../services/api_error.dart';

/// Admin-only list of submitted businesses awaiting approval.
class PendingBusinessesScreen extends StatefulWidget {
  const PendingBusinessesScreen({super.key});

  @override
  State<PendingBusinessesScreen> createState() => _PendingBusinessesScreenState();
}

class _PendingBusinessesScreenState extends State<PendingBusinessesScreen> {
  static const int _perPage = 20;

  final List<BusinessModel> _items = [];
  final Set<int> _approving = {};
  int _page = 1;
  int _totalPages = 1;
  bool _isLoading = false;
  bool _isLoadingMore = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<List<BusinessModel>> _fetch(int page) async {
    final response = await ApiClient().dio.get(
      '/api/v1/businesses/pending',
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
    if (_isLoading || _isLoadingMore || _approving.isNotEmpty) return;
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final items = await _fetch(1);
      if (!mounted) return;
      setState(() {
        _page = 1;
        _items
          ..clear()
          ..addAll(items);
      });
    } catch (e) {
      if (!mounted) return;
      if (_items.isEmpty) {
        setState(() => _error = e);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(apiErrorMessage(context, e))),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _loadMore() async {
    if (_isLoading || _isLoadingMore || _approving.isNotEmpty || _page >= _totalPages) return;
    setState(() => _isLoadingMore = true);
    try {
      // Approvals shrink the server-side pending list, so page numbers shift.
      // Fetch the page holding the next unseen row (offset = loaded count).
      final nextPage = _items.length ~/ _perPage + 1;
      final items = await _fetch(nextPage);
      if (!mounted) return;
      final existing = _items.map((b) => b.id).toSet();
      setState(() {
        _page = nextPage;
        _items.addAll(items.where((b) => !existing.contains(b.id)));
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(apiErrorMessage(context, e))),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoadingMore = false);
    }
  }

  Future<void> _approve(BusinessModel business) async {
    if (_isLoading || _isLoadingMore || _approving.contains(business.id)) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _approving.add(business.id));
    try {
      final response = await ApiClient().dio.patch('/api/v1/businesses/${business.id}/approve');
      if (!mounted) return;
      if (response.statusCode == 200) {
        setState(() => _items.removeWhere((b) => b.id == business.id));
        messenger.showSnackBar(
          SnackBar(content: Text('"${business.businessName}" अनुमोदित किया गया')),
        );
      } else {
        messenger.showSnackBar(
          const SnackBar(content: Text('अनुमोदन नहीं हो सका। कृपया पुनः प्रयास करें।')),
        );
      }
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(SnackBar(content: Text(apiErrorMessage(context, e))));
      }
    } finally {
      if (mounted) setState(() => _approving.remove(business.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ThemeConfig.background,
      appBar: AppBar(
        title: const Text(
          'लंबित व्यवसाय',
          style: TextStyle(color: ThemeConfig.textPrimary, fontWeight: FontWeight.bold),
        ),
        backgroundColor: Colors.white,
        elevation: 0,
        iconTheme: const IconThemeData(color: ThemeConfig.textPrimary),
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
              ElevatedButton(onPressed: _load, child: const Text('पुनः प्रयास करें')),
            ],
          ),
        ),
      );
    }
    if (_items.isEmpty) {
      return RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: const [
            SizedBox(height: 160),
            Center(
              child: Text(
                'कोई लंबित व्यवसाय नहीं है।',
                style: TextStyle(color: ThemeConfig.textSecondary),
              ),
            ),
          ],
        ),
      );
    }
    final hasMore = _page < _totalPages;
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
                      child: const Text('और देखें'),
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
            Align(
              alignment: Alignment.centerRight,
              child: ElevatedButton.icon(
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
                label: const Text('अनुमोदित करें'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
