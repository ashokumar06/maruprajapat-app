import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../config/theme_config.dart';
import '../../providers/explore_provider.dart';
import '../../models/business_model.dart';
import 'create_business_screen.dart';
import 'business_detail_screen.dart';
import '../home/members_list_screen.dart';
import '../home/events_screen.dart';
import '../home/schemes_screen.dart';
import '../home/temples_screen.dart';
import '../blood/blood_requests_screen.dart';

class ExploreScreen extends StatefulWidget {
  const ExploreScreen({super.key});

  @override
  State<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends State<ExploreScreen> {
  final _scrollController = ScrollController();
  final _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<ExploreProvider>().fetchBusinesses();
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    if (position.pixels >= position.maxScrollExtent - 300) {
      final provider = context.read<ExploreProvider>();
      if (!provider.hasLoadMoreError) provider.loadMore();
    }
  }

  void _push(Widget screen) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
  }

  void _showAllBusinesses() {
    _searchController.clear();
    context.read<ExploreProvider>().fetchBusinesses();
    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent.clamp(0, 360).toDouble(),
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ThemeConfig.background,
      appBar: AppBar(
        title: const Text(
          'अन्वेषण',
          style: TextStyle(
            color: ThemeConfig.textPrimary,
            fontWeight: FontWeight.bold,
          ),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const CreateBusinessScreen()),
        ),
        icon: const Icon(Icons.add_business),
        label: const Text('अपना व्यवसाय जोड़ें'),
      ),
      body: Consumer<ExploreProvider>(
        builder: (context, provider, child) {
          final error = provider.error;

          final directory = CustomScrollView(
            controller: _scrollController,
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              // 1. Search Bar
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                  child: TextField(
                    controller: _searchController,
                    textInputAction: TextInputAction.search,
                    onChanged: (value) {
                      if (value.trim().isEmpty && provider.search != null) {
                        provider.fetchBusinesses();
                      }
                    },
                    onSubmitted: (value) => provider.fetchBusinesses(search: value),
                    decoration: InputDecoration(
                      hintText: 'व्यवसाय के नाम से खोजें',
                      hintStyle: const TextStyle(color: ThemeConfig.textHint),
                      prefixIcon: const Icon(Icons.search, color: ThemeConfig.textHint),
                      filled: true,
                      fillColor: Colors.white,
                      contentPadding: const EdgeInsets.symmetric(vertical: 12),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(30),
                        borderSide: const BorderSide(color: ThemeConfig.border, width: 1),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(30),
                        borderSide: const BorderSide(color: ThemeConfig.border, width: 1),
                      ),
                    ),
                  ),
                ),
              ),

              // 2. Categories Grid
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 24.0),
                  child: GridView.count(
                    crossAxisCount: 4,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    childAspectRatio: 0.75,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                    children: [
                      _buildCategoryIcon(Icons.storefront, 'व्यवसाय', Colors.orange.shade800, _showAllBusinesses),
                      _buildCategoryIcon(Icons.people, 'सदस्य', Colors.orange.shade800, () => _push(const MembersListScreen())),
                      _buildCategoryIcon(Icons.diamond_outlined, 'विवाह', ThemeConfig.error, () { // Ring-like
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('वैवाहिक सेवा जल्द ही उपलब्ध होगी।')),
                        );
                      }),
                      _buildCategoryIcon(Icons.event_note, 'कार्यक्रम', Colors.orange.shade800, () => _push(const EventsScreen())),
                      _buildCategoryIcon(Icons.bloodtype, 'रक्तदाता', ThemeConfig.error, () => _push(const BloodRequestsScreen(showDonorsInitially: true))),
                      _buildCategoryIcon(Icons.school, 'शिक्षा', Colors.blue.shade700, () => _push(const SchemesScreen())),
                      _buildCategoryIcon(Icons.account_balance, 'मन्दिर/मठ', Colors.blue.shade700, () => _push(const TemplesScreen())),
                    ],
                  ),
                ),
              ),

              // 3. Popular Businesses Header
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        provider.search == null ? 'लोकप्रिय व्यवसाय' : 'खोज परिणाम',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                          fontSize: 18,
                        ),
                      ),
                      if (provider.search != null)
                        TextButton(
                          onPressed: _showAllBusinesses,
                          child: const Text('सभी देखें'),
                        ),
                    ],
                  ),
                ),
              ),

              // 4. Businesses List
              if (error != null)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        Text(error, textAlign: TextAlign.center),
                        TextButton(
                          onPressed: () => provider.fetchBusinesses(
                            category: provider.category,
                            search: provider.search,
                          ),
                          child: const Text('फिर से कोशिश करें'),
                        ),
                      ],
                    ),
                  ),
                ),
              if (provider.businesses.isEmpty && provider.isLoading)
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                )
              else if (provider.businesses.isEmpty && error == null)
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.all(32.0),
                    child: Center(child: Text('कोई व्यवसाय नहीं मिला।')),
                  ),
                )
              else if (provider.businesses.isNotEmpty)
                SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      return _buildBusinessCard(provider.businesses[index], index == provider.businesses.length - 1);
                    },
                    childCount: provider.businesses.length,
                  ),
                ),
              if (provider.isLoadingMore)
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.all(16.0),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                ),
              if (provider.hasLoadMoreError)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        const Text('और व्यवसाय लोड नहीं हो सके।'),
                        TextButton(
                          onPressed: provider.loadMore,
                          child: const Text('फिर से कोशिश करें'),
                        ),
                      ],
                    ),
                  ),
                ),
              const SliverToBoxAdapter(child: SizedBox(height: 80)),
            ],
          );
          return RefreshIndicator(
            onRefresh: () => provider.fetchBusinesses(
              category: provider.category,
              search: provider.search,
            ),
            child: directory,
          );
        },
      ),
    );
  }

  Widget _buildCategoryIcon(IconData icon, String label, Color iconColor, VoidCallback onTap) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Ink(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.withOpacity(0.15)),
        boxShadow: [
          BoxShadow(
            color: Colors.orange.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: iconColor, size: 28),
          const SizedBox(height: 12),
          Text(
            label,
            style: const TextStyle(fontSize: 12, color: Colors.black87, fontWeight: FontWeight.w600),
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
        ),
      ),
    );
  }

  Widget _buildBusinessCard(BusinessModel business, bool isLast) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _push(BusinessDetailScreen(business: business)),
      child: Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: isLast 
            ? const BorderRadius.vertical(bottom: Radius.circular(20))
            : (business == context.read<ExploreProvider>().businesses.first 
                ? const BorderRadius.vertical(top: Radius.circular(20)) 
                : BorderRadius.zero),
        border: Border(
          left: const BorderSide(color: ThemeConfig.border),
          right: const BorderSide(color: ThemeConfig.border),
          top: business == context.read<ExploreProvider>().businesses.first ? const BorderSide(color: ThemeConfig.border) : BorderSide.none,
          bottom: isLast ? const BorderSide(color: ThemeConfig.border) : BorderSide.none,
        ),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: ThemeConfig.border,
                    borderRadius: BorderRadius.circular(12),
                    image: (business.images != null && business.images!.isNotEmpty)
                        ? DecorationImage(
                            image: NetworkImage(business.images!.first),
                            fit: BoxFit.cover,
                          )
                        : null,
                  ),
                  child: (business.images == null || business.images!.isEmpty)
                      ? const Icon(Icons.person, color: Colors.white, size: 30) // Using person as fallback per mockup
                      : null,
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        business.businessName,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: ThemeConfig.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        business.address ?? "स्थान उपलब्ध नहीं",
                        style: const TextStyle(fontSize: 13, color: ThemeConfig.textSecondary),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      if (business.category.isNotEmpty)
                        Text(
                          business.category,
                          style: const TextStyle(fontSize: 13, color: Colors.deepOrange, fontWeight: FontWeight.w600),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right, color: ThemeConfig.textHint),
              ],
            ),
          ),
          if (!isLast)
            const Divider(height: 1, indent: 88, endIndent: 16, color: ThemeConfig.border),
        ],
      ),
      ),
    );
  }
}
