import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../../config/theme_config.dart';
import '../widgets/directory_app_bar.dart';
import '../../models/complaint_model.dart';
import '../../providers/complaint_provider.dart';
import '../../providers/auth_provider.dart';
import '../../services/api_error.dart';

import '../main/main_shell.dart';
import 'new_complaint_screen.dart';
import 'complaint_detail_screen.dart';

class ComplaintsScreen extends StatelessWidget {
  const ComplaintsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final uid = auth.firebaseUser?.uid;
    if (uid == null) return const SizedBox.shrink();
    final role = auth.currentUserModel?.role;
    final isAdmin = role == 'admin' || role == 'superadmin';
    return ChangeNotifierProvider(
      key: ValueKey((uid, isAdmin)),
      create: (_) => ComplaintProvider(),
      child: _ComplaintList(uid: uid, isAdmin: isAdmin),
    );
  }
}

class _ComplaintList extends StatefulWidget {
  const _ComplaintList({required this.uid, required this.isAdmin});

  final String uid;
  final bool isAdmin;

  @override
  State<_ComplaintList> createState() => _ComplaintsScreenState();
}

class _ComplaintsScreenState extends State<_ComplaintList> {
  static final _whitespace = RegExp(r'\s+');

  static String _normalizeSearch(String value) =>
      value.trim().replaceAll(_whitespace, ' ').toLowerCase();

  String? _statusFilter;
  final _searchCtrl = TextEditingController();

  String _t(String hi, String en) {
    return Localizations.localeOf(context).languageCode == 'en' ? en : hi;
  }

  bool get _isCurrent =>
      mounted && context.read<AuthProvider>().firebaseUser?.uid == widget.uid;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load({bool loadMore = false}) async {
    if (!_isCurrent) return;
    final provider = context.read<ComplaintProvider>();
    if (widget.isAdmin) {
      await provider.fetchAllComplaints(
        uid: widget.uid,
        status: _statusFilter,
        loadMore: loadMore,
      );
    } else {
      await provider.fetchMyComplaints(
        uid: widget.uid,
        status: _statusFilter,
        loadMore: loadMore,
      );
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'open': return Colors.blue;
      case 'assigned': return Colors.purple;
      case 'in_progress': return Colors.orange;
      case 'resolved': return ThemeConfig.success;
      case 'closed': return ThemeConfig.textSecondary;
      case 'cancelled': return ThemeConfig.error;
      default: return ThemeConfig.textHint;
    }
  }

  String _statusLabel(String status) {
    final isEn = Localizations.localeOf(context).languageCode == 'en';
    switch (status) {
      case 'open': return isEn ? 'Open' : 'नई';
      case 'assigned': return isEn ? 'Assigned' : 'सौंपी गई';
      case 'in_progress': return isEn ? 'In Progress' : 'प्रक्रिया में';
      case 'resolved': return isEn ? 'Resolved' : 'निस्तारित';
      case 'closed': return isEn ? 'Closed' : 'बंद';
      case 'cancelled': return isEn ? 'Cancelled' : 'रद्द';
      default: return status;
    }
  }

  String _categoryLabel(String cat) {
    final isEn = Localizations.localeOf(context).languageCode == 'en';
    switch (cat) {
      case 'road': return isEn ? 'Road' : 'सड़क';
      case 'water': return isEn ? 'Water' : 'पानी';
      case 'electricity': return isEn ? 'Electricity' : 'बिजली';
      case 'sanitation': return isEn ? 'Sanitation' : 'स्वच्छता';
      case 'community_hall': return isEn ? 'Community Hall' : 'सामुदायिक भवन';
      case 'hostel': return isEn ? 'Hostel' : 'छात्रावास';
      case 'other': return isEn ? 'Other' : 'अन्य';
      default: return cat;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<AuthProvider>(
      builder: (context, authProvider, _) {
        if (authProvider.firebaseUser?.uid != widget.uid) return const SizedBox.shrink();
        final isAdmin = widget.isAdmin;

        return Scaffold(
          backgroundColor: ThemeConfig.background,
          appBar: directoryAppBar(
            context,
            _t('मेरी शिकायतें', 'My Complaints'),
            backgroundColor: Colors.transparent,
          ),
          body: RefreshIndicator(
            color: ThemeConfig.primary,
            onRefresh: _load,
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              slivers: [
                SliverToBoxAdapter(
                  child: Column(
                    children: [
                      // Search Bar
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        child: TextField(
                          minLines: 1,
                          maxLines: 2,
                          keyboardType: TextInputType.text,
                          inputFormatters: [FilteringTextInputFormatter.singleLineFormatter],
                          textInputAction: TextInputAction.done,
                          controller: _searchCtrl,
                          onChanged: (_) => setState(() {}),
                          decoration: InputDecoration(
                            hintMaxLines: 2,
                            hintText: _t('शिकायत खोजें...', 'Search complaints...'),
                            prefixIcon: const Icon(Icons.search, color: ThemeConfig.textHint),
                            filled: true,
                            fillColor: Colors.white,
                            contentPadding: const EdgeInsets.symmetric(vertical: 0, horizontal: 16),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: ThemeConfig.border)),
                            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: ThemeConfig.border)),
                          ),
                        ),
                      ),
                      // Filter Chips
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Row(
                          children: [
                            _buildFilterChip(null, _t('सभी', 'All')),
                            for (final status in const [
                              'open',
                              'assigned',
                              'in_progress',
                              'resolved',
                              'closed',
                            ])
                              _buildFilterChip(status, _statusLabel(status)),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                  ),
                ),
                Consumer<ComplaintProvider>(
                  builder: (context, provider, _) {
                    if (provider.isLoading) {
                      return const SliverFillRemaining(
                        hasScrollBody: false,
                        child: Center(
                          child: CircularProgressIndicator(color: ThemeConfig.primary),
                        ),
                      );
                    }
                    if (provider.listLoadFailed) {
                      return SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 100),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 16),
                                child: Text(
                                  _loadError(
                                    provider.listError,
                                    _t('शिकायतें लोड नहीं हो सकीं।', 'Could not load complaints.'),
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                              ),
                              TextButton(
                                onPressed: _load,
                                child: Text(_t('फिर से कोशिश करें', 'Retry')),
                              ),
                            ],
                          ),
                        ),
                      );
                    }
                    final list = isAdmin ? provider.allComplaints : provider.myComplaints;
                    final query = _normalizeSearch(_searchCtrl.text);
                    final filtered = list.where((c) {
                      if (query.isNotEmpty) {
                        return _normalizeSearch(c.title).contains(query) ||
                            (c.complaintNumber ?? '').toLowerCase().contains(query);
                      }
                      return true;
                    }).toList();

                    return SliverMainAxisGroup(
                      slivers: [
                        if (query.isNotEmpty && provider.hasMore)
                          SliverToBoxAdapter(
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Text(
                                filtered.isEmpty
                                    ? _t(
                                        'लोड की गई शिकायतों में कोई मिलान नहीं मिला। और शिकायतें लोड करके खोज जारी रखें।',
                                        'No matches in loaded complaints. Load more to keep searching.',
                                      )
                                    : _t(
                                        'खोज में केवल लोड की गई शिकायतें शामिल हैं।',
                                        'Search covers only loaded complaints.',
                                      ),
                                textAlign: TextAlign.center,
                              ),
                            ),
                          ),
                        if (filtered.isEmpty && !provider.hasMore)
                          SliverToBoxAdapter(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 40),
                              child: Center(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.inbox_outlined,
                                      size: 64,
                                      color: ThemeConfig.textHint
                                          .withValues(alpha: 0.5),
                                    ),
                                    const SizedBox(height: 16),
                                    Text(
                                      _t('कोई शिकायत नहीं मिली',
                                          'No complaints found'),
                                      style: const TextStyle(
                                          color: ThemeConfig.textSecondary),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        if (filtered.isNotEmpty)
                          SliverPadding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            sliver: SliverList.builder(
                              itemCount: filtered.length,
                              itemBuilder: (context, index) =>
                                  _buildComplaintCard(filtered[index], isAdmin),
                            ),
                          ),
                        if (provider.hasMore)
                          SliverToBoxAdapter(
                            child: _buildPagination(provider),
                          ),
                        const SliverToBoxAdapter(child: SizedBox(height: 100)),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
          floatingActionButton: FloatingActionButton.extended(
            heroTag: null,
            onPressed: () async {
              final uid = context.read<AuthProvider>().firebaseUser?.uid;
              if (uid == null || uid != widget.uid) return;
              final destination = await Navigator.push<ComplaintDestination>(
                context,
                MaterialPageRoute(builder: (_) => NewComplaintScreen(uid: uid)),
              );
              if (!context.mounted || destination == null ||
                  context.read<AuthProvider>().firebaseUser?.uid != uid) {
                return;
              }
              if (destination == ComplaintDestination.home) {
                MainShell.goHome(context);
                return;
              }
              _searchCtrl.clear();
              setState(() => _statusFilter = null);
              await _load();
            },
            backgroundColor: ThemeConfig.primary,
            icon: const Icon(Icons.add, color: Colors.white),
            label: Text(_t('+ नई शिकायत दर्ज करें', '+ New Complaint'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        );
      },
    );
  }

  String _loadError(Object? error, String fallback) {
    if (error is DioException) {
      switch (error.type) {
        case DioExceptionType.connectionError:
        case DioExceptionType.connectionTimeout:
        case DioExceptionType.sendTimeout:
        case DioExceptionType.receiveTimeout:
          return _t(
            'इंटरनेट कनेक्शन जांचें और फिर कोशिश करें।',
            'Check your internet connection and try again.',
          );
        default:
          return apiServerErrorText(error) ?? fallback;
      }
    }
    return fallback;
  }

  Widget _buildPagination(ComplaintProvider provider) {
    if (provider.isLoadingMore) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(12),
          child: CircularProgressIndicator(),
        ),
      );
    }
    return Column(
      children: [
        if (provider.loadMoreFailed)
          Text(
            _loadError(
              provider.listError,
              _t('और शिकायतें लोड नहीं हो सकीं।', 'Could not load more complaints.'),
            ),
            textAlign: TextAlign.center,
          ),
        TextButton(
          onPressed: () => _load(loadMore: true),
          child: Text(
            provider.loadMoreFailed
                ? _t('फिर से कोशिश करें', 'Retry')
                : _t('और देखें', 'Load more'),
          ),
        ),
      ],
    );
  }

  Widget _buildFilterChip(String? value, String label) {
    final isSelected = _statusFilter == value;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label, style: TextStyle(color: isSelected ? Colors.white : ThemeConfig.textPrimary, fontSize: 13, fontWeight: FontWeight.w500)),
        selected: isSelected,
        onSelected: (_) {
          if (isSelected) return;
          setState(() => _statusFilter = value);
          _load();
        },
        selectedColor: ThemeConfig.primary,
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: BorderSide(color: isSelected ? ThemeConfig.primary : ThemeConfig.border)),
        showCheckmark: false,
      ),
    );
  }

  Widget _buildComplaintCard(ComplaintModel c, bool isAdmin) {
    final dateFormat = DateFormat('dd MMM yyyy - hh:mm a', _t('hi', 'en'));
    final dateStr = c.createdAt != null
        ? dateFormat.format(c.createdAt!.toLocal())
        : '';
    final sColor = _statusColor(c.status);

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: const BorderSide(color: ThemeConfig.border)),
      color: Colors.white,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () {
          if (!_isCurrent) return;
          Navigator.push(context, MaterialPageRoute(
            builder: (_) => ComplaintDetailScreen(complaintId: c.id, onRefresh: _load),
          ));
        },
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header: Number + Status
              OverflowBar(
                alignment: c.complaintNumber == null
                    ? MainAxisAlignment.end
                    : MainAxisAlignment.spaceBetween,
                spacing: 8,
                overflowSpacing: 4,
                children: [
                  if (c.complaintNumber != null)
                    Text('#${c.complaintNumber}', style: TextStyle(color: ThemeConfig.primary, fontWeight: FontWeight.bold, fontSize: 13)),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: sColor.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(_statusLabel(c.status), style: TextStyle(color: sColor, fontSize: 11, fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              // Title
              Text(c.title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: ThemeConfig.textPrimary), maxLines: 2, overflow: TextOverflow.ellipsis),
              const SizedBox(height: 6),
              // Date and category
              Wrap(
                spacing: 12,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.calendar_today_outlined, size: 13, color: ThemeConfig.textHint),
                      const SizedBox(width: 4),
                      Flexible(child: Text(dateStr, style: const TextStyle(color: ThemeConfig.textHint, fontSize: 12))),
                    ],
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(color: ThemeConfig.background, borderRadius: BorderRadius.circular(4)),
                    child: Text(_categoryLabel(c.category), style: const TextStyle(fontSize: 10, color: ThemeConfig.textSecondary, fontWeight: FontWeight.w500)),
                  ),
                ],
              ),
              // Admin: Show user name
              if (isAdmin && c.userName != null) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    const Icon(Icons.person_outline, size: 14, color: ThemeConfig.textHint),
                    const SizedBox(width: 4),
                    Expanded(child: Text(c.userName!, style: const TextStyle(fontSize: 12, color: ThemeConfig.textSecondary))),
                  ],
                ),
              ],
              // Location
              if (c.location != null && c.location!.isNotEmpty) ...[
                const SizedBox(height: 4),
                Row(
                  children: [
                    const Icon(Icons.location_on_outlined, size: 14, color: ThemeConfig.textHint),
                    const SizedBox(width: 4),
                    Expanded(child: Text(c.location!, style: const TextStyle(fontSize: 12, color: ThemeConfig.textHint), maxLines: 1, overflow: TextOverflow.ellipsis)),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
