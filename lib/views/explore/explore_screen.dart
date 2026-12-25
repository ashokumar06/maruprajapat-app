import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../widgets/directory_app_bar.dart';
import '../../config/theme_config.dart';
import '../../providers/explore_provider.dart';
import '../../models/business_model.dart';
import '../home/photo_url.dart';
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
  bool get _english => Localizations.localeOf(context).languageCode == 'en';
  String _label(String hindi, String english) => _english ? english : hindi;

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

  void _applySearch(String value) {
    final provider = context.read<ExploreProvider>();
    final term = value.trim();
    if (provider.category == null &&
        (provider.search ?? '') == term &&
        !provider.hasError &&
        (provider.isLoading || provider.businesses.isNotEmpty)) {
      return;
    }
    provider.fetchBusinesses(search: term);
  }

  void _showAllBusinesses({String? appliedSearch}) {
    if (appliedSearch == null || _searchController.text.trim() == appliedSearch) {
      _searchController.clear();
    }
    _applySearch('');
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
      appBar: directoryAppBar(
        context,
        _label('अन्वेषण', 'Explore'),
        backgroundColor: Colors.transparent,
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const CreateBusinessScreen()),
        ),
        icon: const Icon(Icons.add_business),
        label: Text(_label('अपना व्यवसाय जोड़ें', 'Add your business')),
      ),
      body: Consumer<ExploreProvider>(
        builder: (context, provider, child) {
          final error = provider.errorFor(_english);
          final loadMoreError = provider.loadMoreErrorFor(_english);
          final search = provider.search;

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
                    minLines: 1,
                    maxLines: 6,
                    keyboardType: TextInputType.text,
                    inputFormatters: [FilteringTextInputFormatter.singleLineFormatter],
                    textInputAction: TextInputAction.search,
                    onChanged: (value) {
                      if (value.trim().isEmpty && provider.search != null) {
                        provider.fetchBusinesses();
                      }
                    },
                    onSubmitted: _applySearch,
                    decoration: InputDecoration(
                      hintMaxLines: 6,
                      hintText: _label('व्यवसाय के नाम से खोजें', 'Search by business name'),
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
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      const gap = 12.0;
                      final minWidth = MediaQuery.textScalerOf(context).scale(12) * 6;
                      final columns = ((constraints.maxWidth + gap) / (minWidth + gap))
                          .floor().clamp(1, 4);
                      final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
                      final categories = [
                        _buildCategoryIcon(Icons.storefront, _label('व्यवसाय', 'Business'), Colors.orange.shade800, _showAllBusinesses),
                        _buildCategoryIcon(Icons.people, _label('सदस्य', 'Members'), Colors.orange.shade800, () => _push(const MembersListScreen())),
                        _buildCategoryIcon(Icons.diamond_outlined, _label('विवाह', 'Marriage'), ThemeConfig.error, () { // Ring-like
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(_label('वैवाहिक सेवा जल्द ही उपलब्ध होगी।', 'Matrimonial service coming soon.'))),
                          );
                        }),
                        _buildCategoryIcon(Icons.event_note, _label('कार्यक्रम', 'Events'), Colors.orange.shade800, () => _push(const EventsScreen())),
                        _buildCategoryIcon(Icons.bloodtype, _label('रक्तदाता', 'Blood donors'), ThemeConfig.error, () => _push(const BloodRequestsScreen(showDonorsInitially: true))),
                        _buildCategoryIcon(Icons.school, _label('शिक्षा', 'Education'), Colors.blue.shade700, () => _push(const SchemesScreen())),
                        _buildCategoryIcon(Icons.account_balance, _label('मन्दिर/मठ', 'Temples'), Colors.blue.shade700, () => _push(const TemplesScreen())),
                      ];
                      return Wrap(
                        spacing: gap,
                        runSpacing: gap,
                        children: [
                          for (final category in categories)
                            SizedBox(width: width, child: category),
                        ],
                      );
                    },
                  ),
                ),
              ),

              // 3. Popular Businesses Header
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    children: [
                      Text(
                        search == null
                            ? _label('लोकप्रिय व्यवसाय', 'Popular businesses')
                            : _label('“$search” के परिणाम', 'Results for “$search”'),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                          fontSize: 18,
                        ),
                      ),
                      if (search != null)
                        TextButton(
                          onPressed: () => _showAllBusinesses(appliedSearch: search),
                          child: Text(_label('सभी देखें', 'View all')),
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
                          child: Text(_label('फिर से कोशिश करें', 'Try again')),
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
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.all(32.0),
                    child: Center(child: Text(_label('कोई व्यवसाय नहीं मिला।', 'No businesses found.'))),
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
              if (loadMoreError != null)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        Text(loadMoreError, textAlign: TextAlign.center),
                        TextButton(
                          onPressed: provider.loadMore,
                          child: Text(_label('फिर से कोशिश करें', 'Try again')),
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
          padding: const EdgeInsets.symmetric(vertical: 12),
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
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBusinessCard(BusinessModel business, bool isLast) {
    final photo = business.images?.map(validatedPhotoUrl).whereType<String>().firstOrNull;
    const fallback = Icon(Icons.person, color: Colors.white, size: 30);
    return Container(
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
      child: Semantics(
        button: true,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: () => _push(BusinessDetailScreen(business: business)),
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
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: photo == null
                            ? fallback
                            : Image.network(
                                photo,
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) => fallback,
                              ),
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
                              business.address ?? _label('स्थान उपलब्ध नहीं', 'Location not available'),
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
        ),
      ),
    );
  }
}
