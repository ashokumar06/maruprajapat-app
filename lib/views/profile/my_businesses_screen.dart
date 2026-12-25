import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../widgets/route_owner.dart';
import '../../providers/explore_provider.dart';
import '../../config/theme_config.dart';
import '../../models/business_model.dart';
import '../../services/api_client.dart';
import '../../services/api_error.dart';
import '../explore/create_business_screen.dart';
import '../widgets/directory_app_bar.dart';

/// Owner view of own business submissions: status, reject reason, edit, hide.
class MyBusinessesScreen extends StatefulWidget {
  const MyBusinessesScreen({super.key});

  @override
  State<MyBusinessesScreen> createState() => _MyBusinessesScreenState();
}

class _MyBusinessesScreenState extends State<MyBusinessesScreen> with RouteOwner<MyBusinessesScreen> {
  bool get _english => Localizations.localeOf(context).languageCode == 'en';

  static const int _perPage = 20;

  final List<BusinessModel> _items = [];
  final Set<int> _busy = {};
  int _page = 1;
  int _totalPages = 1;
  bool _isLoading = false;
  bool _isLoadingMore = false;
  Object? _error;
  Object? _pageError;

  bool get _canReload => !_isLoading && !_isLoadingMore && _busy.isEmpty;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<List<BusinessModel>> _fetch(int page) async {
    final response = await ApiClient().dio.get(
      '/api/v1/businesses/mine',
      options: ApiClient.forUser(ownerUid!),
      queryParameters: {'page': page, 'per_page': _perPage},
    );
    final data = response.data;
    if (response.statusCode != 200 || data is! Map || data['success'] != true) {
      throw const FormatException('Invalid my businesses response');
    }
    final items = (data['items'] as List)
        .map((item) => BusinessModel.fromJson(Map<String, dynamic>.from(item as Map)))
        .toList();
    _totalPages = (data['total_pages'] as num?)?.toInt() ?? 1;
    return items;
  }

  Future<void> _load() async {
    if (!isOwner || !_canReload) return;
    setState(() {
      _isLoading = true;
      _error = null;
      _pageError = null;
    });
    try {
      final items = await _fetch(1);
      if (!mounted || !isOwner) return;
      setState(() {
        _page = 1;
        _items
          ..clear()
          ..addAll(items);
      });
    } catch (e) {
      if (!mounted || !isOwner) return;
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
    if (!isOwner || _isLoading || _isLoadingMore || _page >= _totalPages) return;
    setState(() {
      _pageError = null;
      _isLoadingMore = true;
    });
    try {
      final items = await _fetch(_page + 1);
      if (!mounted || !isOwner) return;
      final existing = _items.map((b) => b.id).toSet();
      setState(() {
        _page += 1;
        _items.addAll(items.where((b) => !existing.contains(b.id)));
      });
    } catch (e) {
      if (mounted && isOwner) {
        setState(() => _pageError = e);
      }
    } finally {
      if (mounted) setState(() => _isLoadingMore = false);
    }
  }

  Future<void> _setHidden(BusinessModel business, bool hidden) async {
    if (!isOwner || _isLoading) return;
    if (_busy.contains(business.id)) return;
    final messenger = ScaffoldMessenger.of(context);
    final explore = context.read<ExploreProvider>();
    setState(() => _busy.add(business.id));
    try {
      final response = await ApiClient().dio.patch(
        '/api/v1/businesses/${business.id}/visibility',
        options: ApiClient.forUser(ownerUid!),
        data: {'hidden': hidden},
      );
      if (response.statusCode == 200) {
        explore.refreshAfterOwnerChange(business.id);
      }
      if (!mounted || !isOwner) return;
      final data = response.data;
      if (response.statusCode == 200 && data is Map) {
        final updated = BusinessModel.fromJson(Map<String, dynamic>.from(data));
        setState(() {
          final i = _items.indexWhere((b) => b.id == business.id);
          if (i != -1) _items[i] = updated;
        });
      } else {
        messenger.showSnackBar(
          SnackBar(content: Text(_english ? 'Could not update visibility. Please try again.' : 'बदलाव नहीं हो सका। कृपया पुनः प्रयास करें।')),
        );
      }
    } catch (e) {
      if (mounted && isOwner) {
        messenger.showSnackBar(SnackBar(content: Text(apiErrorText(e, isEnglish: _english))));
      }
    } finally {
      if (mounted) setState(() => _busy.remove(business.id));
    }
  }

  Future<void> _edit(BusinessModel business) async {
    if (!isOwner || !_canReload) return;
    BusinessModel? saved;
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => CreateBusinessScreen(
          editUid: ownerUid!,
          existing: business,
          onUpdated: (updated) => saved = updated,
        ),
      ),
    );
    if (changed != true || !isOwner) return;
    final updated = saved;
    final index = _items.indexWhere((item) => item.id == business.id);
    if (updated == null || index < 0) {
      await _load();
      return;
    }
    setState(() => _items[index] = updated);
  }

  ({String label, Color color}) _status(BusinessModel b) {
    if (b.isRejected) return (label: _english ? 'Rejected' : 'अस्वीकृत', color: Colors.red);
    if (b.isApproved) return (label: _english ? 'Approved' : 'स्वीकृत', color: Colors.green);
    return (label: _english ? 'Pending' : 'लंबित', color: Colors.orange);
  }

  @override
  Widget buildOwnerView(BuildContext context) {
    return Scaffold(
      backgroundColor: ThemeConfig.background,
      appBar: directoryAppBar(
        context,
        _english ? 'My businesses' : 'मेरे व्यवसाय',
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
    if (_items.isEmpty) {
      return RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            const SizedBox(height: 160),
            Center(
              child: Text(
                _english ? 'You haven’t added any businesses yet.' : 'आपने अभी कोई व्यवसाय नहीं जोड़ा है।',
                style: const TextStyle(color: ThemeConfig.textSecondary),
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
                      onPressed: _isLoading ? null : _loadMore,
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
    final status = _status(business);
    final isBusy = _isLoading || _busy.contains(business.id);
    final reason = business.rejectionReason;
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
            Wrap(
              spacing: 4,
              runSpacing: 4,
              children: [
                Chip(
                  label: Text(status.label),
                  labelStyle: TextStyle(color: status.color, fontWeight: FontWeight.w600),
                  side: BorderSide(color: status.color),
                  backgroundColor: Colors.white,
                  visualDensity: VisualDensity.compact,
                ),
                if (business.isHidden)
                  Chip(
                    avatar: const Icon(Icons.visibility_off, size: 16),
                    label: Text(_english ? 'Hidden' : 'छिपा'),
                    visualDensity: VisualDensity.compact,
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              '${business.ownerName} • ${business.category}',
              style: const TextStyle(color: ThemeConfig.textSecondary),
            ),
            if (business.isRejected) ...[
              const SizedBox(height: 8),
              Text(
                reason != null && reason.isNotEmpty ? (_english ? 'Reason: $reason' : 'कारण: $reason') : (_english ? 'No reason provided' : 'कोई कारण नहीं बताया गया'),
                style: const TextStyle(color: Colors.red),
              ),
            ],
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text(_english ? 'Hide from listings' : 'सूची में छिपाएं'),
              value: business.isHidden,
              onChanged: isBusy ? null : (v) => _setHidden(business, v),
            ),
            OutlinedButton.icon(
              onPressed: _canReload ? () => _edit(business) : null,
              icon: const Icon(Icons.edit),
              label: Text(_english ? 'Edit' : 'संपादित करें'),
            ),
          ],
        ),
      ),
    );
  }
}
