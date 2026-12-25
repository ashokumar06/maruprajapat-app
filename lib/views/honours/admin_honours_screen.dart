import 'package:firebase_auth/firebase_auth.dart';
import '../widgets/route_owner.dart';
import 'package:flutter/material.dart';
import 'pratibha_category.dart';
import 'package:provider/provider.dart';
import '../../config/theme_config.dart';
import '../../providers/honours_provider.dart';
import '../../services/api_error.dart';
import 'apply_honour_screen.dart';

class AdminHonoursScreen extends StatefulWidget {
  const AdminHonoursScreen({super.key});

  @override
  State<AdminHonoursScreen> createState() => _AdminHonoursScreenState();
}

class _AdminHonoursScreenState extends State<AdminHonoursScreen> with SingleTickerProviderStateMixin, RouteOwner<AdminHonoursScreen> {
  late final AdminHonoursProvider _queue;
  String _text(String en, String hi) =>
      Localizations.localeOf(context).languageCode == 'en' ? en : hi;

  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    if (ownerUid == null) return;
    _queue = AdminHonoursProvider(ownerUid!, context.read<HonoursProvider>());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!isOwner) return;
      final provider = _queue;
      provider.fetchAdminDashboard();
      provider.fetchPending();
    });
  }

  @override
  void dispose() {
    if (ownerUid != null) _queue.dispose();
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget buildOwnerView(BuildContext context) {
    final title = _text('Honours - Admin', 'सम्मान रत्न (गौरव) - Admin');
    final scaler = MediaQuery.textScalerOf(context);
    final headerHeight = scaler.scale(22) * 1.5 + 24;
    final labelHeight = scaler.scale(16) * 1.6 + 16;
    final tabHeight = labelHeight < 48 ? 48.0 : labelHeight;
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: headerHeight < kToolbarHeight ? kToolbarHeight : headerHeight,
        title: Tooltip(
          message: title,
          excludeFromSemantics: true,
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: ThemeConfig.textPrimary,
              fontWeight: FontWeight.bold,
              fontSize: 22,
            ),
          ),
        ),
        backgroundColor: Colors.white,
        elevation: 0,
        iconTheme: const IconThemeData(color: ThemeConfig.textPrimary),
        actions: [
          IconButton(
            tooltip: _text('Refresh', 'रीफ़्रेश करें'),
            icon: const Icon(Icons.refresh),
            onPressed: () {
              final provider = _queue;
              provider.fetchAdminDashboard();
              provider.fetchPending();
            },
          ),
        ],
        bottom: TabBar(
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          controller: _tabController,
          labelColor: ThemeConfig.primary,
          unselectedLabelColor: ThemeConfig.textSecondary,
          indicatorColor: ThemeConfig.primary,
          tabs: [
            Tab(height: tabHeight, text: _text('Bhamashah', 'भामाशाह')),
            Tab(height: tabHeight, text: _text('Pratibha', 'प्रतिभा')),
          ],
        ),
      ),
      backgroundColor: ThemeConfig.background,
      body: ListenableBuilder(
        listenable: _queue,
        builder: (context, child) {
          final provider = _queue;
          final dash = provider.adminDashboard;
          final error = provider.adminDashboardError;
          final retry = error != null
              ? SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(apiFailureText(context, error) ??
                          _text('Could not load honour statistics.', 'सम्मान के आँकड़े लोड नहीं हो सके।')),
                      TextButton(
                        onPressed: provider.fetchAdminDashboard,
                        child: Text(_text('Retry', 'फिर से कोशिश करें')),
                      ),
                    ],
                  ),
                )
              : null;
          if (dash == null) {
            return Center(
              child: retry ??
                  const CircularProgressIndicator(color: ThemeConfig.primary),
            );
          }
          final tabs = TabBarView(
            controller: _tabController,
            children: [
              _buildDashboard(dash['bhamashah'], provider, true),
              _buildDashboard(dash['pratibha'], provider, false),
            ],
          );
          return LayoutBuilder(
            builder: (context, constraints) => Column(
              children: [
                if (retry != null)
                  ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: constraints.maxHeight / 2),
                    child: retry,
                  ),
                Expanded(child: tabs),
              ],
            ),
          );
        },
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: ElevatedButton.icon(
            onPressed: () {
              if (!isOwner) return;
              final isBhamashahTab = _tabController.index == 0;
              Navigator.push<bool>(
                context,
                MaterialPageRoute<bool>(builder: (_) => ApplyHonourScreen(isAdminOrMember: true, isBhamashah: isBhamashahTab)),
              ).then((saved) {
                if (saved != true || !context.mounted || !isOwner) return;
                final provider = _queue;
                provider.fetchAdminDashboard();
                provider.fetchPending();
                provider.honours.refreshHonours();
              });
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: ThemeConfig.primary,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            icon: const Icon(Icons.add, color: Colors.white),
            label: Text(_text('Add new', 'नया जोड़ें'), style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
          ),
        ),
      ),
    );
  }

  Widget _buildDashboard(
    Map<String, dynamic> data,
    AdminHonoursProvider provider,
    bool isBhamashah,
  ) {
    final HonourPages<Object> pages = isBhamashah
        ? provider.pendingBhamashahPages
        : provider.pendingPratibhaPages;
    return NotificationListener<ScrollNotification>(
      onNotification: (n) {
        if (n.metrics.extentAfter < 300) {
          isBhamashah
              ? provider.loadMorePending(provider.pendingBhamashahPages)
              : provider.loadMorePending(provider.pendingPratibhaPages);
        }
        return false;
      },
      child: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            Expanded(child: _buildStatCard(_text('Total listed', 'कुल सूचीबद्ध'), data['total_listed'].toString(), Colors.blue)),
            const SizedBox(width: 12),
            Expanded(child: _buildStatCard(_text('New applications', 'नए आवेदन'), data['new_applications'].toString(), Colors.orange)),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(child: _buildStatCard(_text('Approved', 'स्वीकृत'), data['approved'].toString(), Colors.green)),
            const SizedBox(width: 12),
            Expanded(child: _buildStatCard(_text('Rejected', 'अस्वीकृत'), data['rejected'].toString(), Colors.red)),
          ],
        ),
        const SizedBox(height: 24),
        Text(_text('Pending applications', 'लंबित आवेदन'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: ThemeConfig.textPrimary)),
        const SizedBox(height: 12),
        ..._buildPendingList(provider, pages, isBhamashah),
      ],
      ),
    );
  }

  List<Widget> _buildPendingList(
    AdminHonoursProvider provider,
    HonourPages<Object> pages,
    bool isBhamashah,
  ) {
    if (provider.pendingLoading && pages.items.isEmpty) {
      return const [
        Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: CircularProgressIndicator(color: ThemeConfig.primary),
          ),
        ),
      ];
    }
    final error = provider.pendingError;
    if (error != null) {
      return [
        Center(
          child: Column(
            children: [
              Text(apiFailureText(context, error) ??
                  _text('Could not load applications.', 'आवेदन लोड नहीं हो सके।')),
              TextButton(
                onPressed: provider.fetchPending,
                child: Text(_text('Retry', 'फिर से कोशिश करें')),
              ),
            ],
          ),
        ),
      ];
    }
    if (pages.items.isEmpty) {
      return [
        Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(_text('No pending applications.', 'कोई लंबित आवेदन नहीं है।'), style: const TextStyle(color: ThemeConfig.textSecondary)),
          ),
        ),
      ];
    }
    return [
      for (final item in pages.items) _buildPendingTile(provider, item, isBhamashah),
      if (pages.loadingMore)
        const Padding(
          padding: EdgeInsets.all(16),
          child: Center(child: CircularProgressIndicator(color: ThemeConfig.primary)),
        ),
      if (pages.hasMoreError) ...[
        Text(pages.moreFailureReason(Localizations.localeOf(context).languageCode == 'en') ??
            _text('Could not load more applications.', 'और आवेदन लोड नहीं हो सके।')),
        TextButton(
          onPressed: () => isBhamashah
              ? provider.loadMorePending(provider.pendingBhamashahPages)
              : provider.loadMorePending(provider.pendingPratibhaPages),
          child: Text(_text('Retry', 'फिर से कोशिश करें')),
        ),
      ],
    ];
  }

  Widget _buildPendingTile(AdminHonoursProvider provider, Object item, bool isBhamashah) {
    final (id, name, subtitle, details) = switch (item) {
      BhamashahModel b => (
          b.id,
          b.name,
          [b.district, if (b.donationAmount != null) '₹${b.donationAmount!.toStringAsFixed(2)}']
              .whereType<String>()
              .join(' • '),
          <String, String?>{
            _text('Father/Husband', 'पिता/पति'): b.fatherHusbandName,
            _text('Date of birth', 'जन्म तिथि'): b.dob,
            _text('Address', 'पता'): b.address,
            _text('District', 'जिला'): b.district,
            _text('Mobile', 'मोबाइल'): b.mobileNumber,
            _text('Email', 'ईमेल'): b.email,
            _text('Donation amount', 'दान राशि'): b.donationAmount?.toStringAsFixed(2),
            _text('Details', 'विवरण'): b.details,
          },
        ),
      PratibhaModel p => (
          p.id,
          p.name,
          '${pratibhaCategoryLabel(context, p.category)} • ${p.achievement}',
          <String, String?>{
            _text('Father/Husband', 'पिता/पति'): p.fatherHusbandName,
            _text('Date of birth', 'जन्म तिथि'): p.dob,
            _text('Category', 'श्रेणी'): pratibhaCategoryLabel(context, p.category),
            _text('Achievement', 'उपलब्धि'): p.achievement,
            _text('Year', 'वर्ष'): p.year,
            _text('Institute/Department', 'संस्थान/विभाग'): p.instituteDept,
            _text('Rank/Place', 'रैंक/स्थान'): p.rankPlace,
            _text('Location', 'स्थान'): p.location,
            _text('District', 'जिला'): p.district,
            _text('Mobile', 'मोबाइल'): p.mobileNumber,
            _text('Details', 'विवरण'): p.details,
          },
        ),
      _ => (0, '', '', <String, String?>{}),
    };
    final deciding = provider.isDeciding(isBhamashah, id);
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        title: Text(name, style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: subtitle.isEmpty ? null : Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis),
        trailing: deciding
            ? const SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.chevron_right),
        onTap: deciding || provider.pendingLoading
            ? null
            : () => _showReviewSheet(id, name, details, isBhamashah),
      ),
    );
  }

  Future<void> _showReviewSheet(
    int id,
    String name,
    Map<String, String?> details,
    bool isBhamashah,
  ) async {
    if (!isOwner) return;
    final status = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) => StreamBuilder<User?>(
        stream: FirebaseAuth.instance.authStateChanges(),
        initialData: FirebaseAuth.instance.currentUser,
        builder: (_, snapshot) {
          if (!isOwner || snapshot.data?.uid != ownerUid) {
            return const SafeArea(child: CloseButton());
          }
          return _reviewContent(sheetContext, name, details);
        },
      ),
    );
    if (status == null || !mounted || !isOwner) return;
    final error = await _queue.setHonourStatus(
      isBhamashah,
      id,
      status,
      isEnglish: Localizations.localeOf(context).languageCode == 'en',
    );
    if (!mounted || !isOwner) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(error ??
            (status == 'approved' ? _text('Application approved', 'आवेदन स्वीकृत किया गया') : _text('Application rejected', 'आवेदन अस्वीकृत किया गया'))),
      ),
    );
  }

  Widget _buildStatCard(String title, String count, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: ThemeConfig.border),
      ),
      child: Column(
        children: [
          Text(title, style: const TextStyle(color: ThemeConfig.textSecondary, fontSize: 13, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Text(count, style: TextStyle(color: color, fontSize: 24, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  Widget _reviewContent(BuildContext sheetContext, String name, Map<String, String?> details) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 12),
              for (final e in details.entries)
                if (e.value != null && e.value!.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text('${e.key}: ${e.value}'),
                  ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(sheetContext, 'rejected'),
                      style: OutlinedButton.styleFrom(foregroundColor: Colors.red),
                      child: Text(_text('Reject', 'अस्वीकार करें')),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () => Navigator.pop(sheetContext, 'approved'),
                      style: ElevatedButton.styleFrom(backgroundColor: Colors.green, foregroundColor: Colors.white),
                      child: Text(_text('Approve', 'स्वीकार करें')),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
}
