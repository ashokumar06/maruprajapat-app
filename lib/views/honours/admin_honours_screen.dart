import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../config/theme_config.dart';
import '../../providers/honours_provider.dart';
import 'apply_honour_screen.dart';

class AdminHonoursScreen extends StatefulWidget {
  const AdminHonoursScreen({super.key});

  @override
  State<AdminHonoursScreen> createState() => _AdminHonoursScreenState();
}

class _AdminHonoursScreenState extends State<AdminHonoursScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final provider = context.read<HonoursProvider>();
      provider.fetchAdminDashboard();
      provider.fetchPending();
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('सम्मान रत्न (गौरव) - Admin', style: TextStyle(color: ThemeConfig.textPrimary, fontWeight: FontWeight.bold)),
        backgroundColor: Colors.white,
        elevation: 0,
        iconTheme: const IconThemeData(color: ThemeConfig.textPrimary),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () {
              final provider = context.read<HonoursProvider>();
              provider.fetchAdminDashboard();
              provider.fetchPending();
            },
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          labelColor: ThemeConfig.primary,
          unselectedLabelColor: ThemeConfig.textSecondary,
          indicatorColor: ThemeConfig.primary,
          tabs: const [
            Tab(text: 'भामाशाह'),
            Tab(text: 'प्रतिभा'),
          ],
        ),
      ),
      backgroundColor: ThemeConfig.background,
      body: Consumer<HonoursProvider>(
        builder: (context, provider, child) {
          final dash = provider.adminDashboard;
          final retry = provider.hasAdminDashboardError
              ? Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('सम्मान के आँकड़े लोड नहीं हो सके।'),
                      TextButton(
                        onPressed: provider.fetchAdminDashboard,
                        child: const Text('फिर से कोशिश करें'),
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
          return Column(
            children: [
              ?retry,
              Expanded(
                child: TabBarView(
                  controller: _tabController,
                  children: [
                    _buildDashboard(dash['bhamashah'], provider, true),
                    _buildDashboard(dash['pratibha'], provider, false),
                  ],
                ),
              ),
            ],
          );
        },
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: ElevatedButton.icon(
            onPressed: () {
              final isBhamashahTab = _tabController.index == 0;
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => ApplyHonourScreen(isAdminOrMember: true, isBhamashah: isBhamashahTab)),
              ).then((_) {
                if (!context.mounted) return;
                final provider = context.read<HonoursProvider>();
                provider.fetchAdminDashboard();
                provider.fetchPending();
                provider.refreshHonours();
              });
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: ThemeConfig.primary,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            icon: const Icon(Icons.add, color: Colors.white),
            label: const Text('नया जोड़ें', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
          ),
        ),
      ),
    );
  }

  Widget _buildDashboard(
    Map<String, dynamic> data,
    HonoursProvider provider,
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
            Expanded(child: _buildStatCard('कुल सूचीबद्ध', data['total_listed'].toString(), Colors.blue)),
            const SizedBox(width: 12),
            Expanded(child: _buildStatCard('नए आवेदन', data['new_applications'].toString(), Colors.orange)),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(child: _buildStatCard('स्वीकृत', data['approved'].toString(), Colors.green)),
            const SizedBox(width: 12),
            Expanded(child: _buildStatCard('अस्वीकृत', data['rejected'].toString(), Colors.red)),
          ],
        ),
        const SizedBox(height: 24),
        const Text('लंबित आवेदन', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: ThemeConfig.textPrimary)),
        const SizedBox(height: 12),
        ..._buildPendingList(provider, pages, isBhamashah),
      ],
      ),
    );
  }

  List<Widget> _buildPendingList(
    HonoursProvider provider,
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
    if (provider.hasPendingError) {
      return [
        Center(
          child: Column(
            children: [
              const Text('आवेदन लोड नहीं हो सके।'),
              TextButton(
                onPressed: provider.fetchPending,
                child: const Text('फिर से कोशिश करें'),
              ),
            ],
          ),
        ),
      ];
    }
    if (pages.items.isEmpty) {
      return const [
        Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text('कोई लंबित आवेदन नहीं है।', style: TextStyle(color: ThemeConfig.textSecondary)),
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
      if (pages.hasMoreError)
        TextButton(
          onPressed: () => isBhamashah
              ? provider.loadMorePending(provider.pendingBhamashahPages)
              : provider.loadMorePending(provider.pendingPratibhaPages),
          child: const Text('और लोड करें'),
        ),
    ];
  }

  Widget _buildPendingTile(HonoursProvider provider, Object item, bool isBhamashah) {
    final (id, name, subtitle, details) = switch (item) {
      BhamashahModel b => (
          b.id,
          b.name,
          [b.district, if (b.donationAmount != null) '₹${b.donationAmount!.toStringAsFixed(2)}']
              .whereType<String>()
              .join(' • '),
          <String, String?>{
            'पिता/पति': b.fatherHusbandName,
            'जन्म तिथि': b.dob,
            'पता': b.address,
            'जिला': b.district,
            'मोबाइल': b.mobileNumber,
            'ईमेल': b.email,
            'दान राशि': b.donationAmount?.toStringAsFixed(2),
            'विवरण': b.details,
          },
        ),
      PratibhaModel p => (
          p.id,
          p.name,
          '${p.category} • ${p.achievement}',
          <String, String?>{
            'पिता/पति': p.fatherHusbandName,
            'जन्म तिथि': p.dob,
            'श्रेणी': p.category,
            'उपलब्धि': p.achievement,
            'वर्ष': p.year,
            'संस्थान/विभाग': p.instituteDept,
            'रैंक/स्थान': p.rankPlace,
            'स्थान': p.location,
            'जिला': p.district,
            'मोबाइल': p.mobileNumber,
            'विवरण': p.details,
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
    final status = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 12),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final e in details.entries)
                      if (e.value != null && e.value!.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Text('${e.key}: ${e.value}'),
                        ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(sheetContext, 'rejected'),
                      style: OutlinedButton.styleFrom(foregroundColor: Colors.red),
                      child: const Text('अस्वीकार करें'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () => Navigator.pop(sheetContext, 'approved'),
                      style: ElevatedButton.styleFrom(backgroundColor: Colors.green, foregroundColor: Colors.white),
                      child: const Text('स्वीकार करें'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (status == null || !mounted) return;
    final error = await context
        .read<HonoursProvider>()
        .setHonourStatus(isBhamashah, id, status);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(error ??
            (status == 'approved' ? 'आवेदन स्वीकृत किया गया' : 'आवेदन अस्वीकृत किया गया')),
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
}
