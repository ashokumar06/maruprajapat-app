import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'pratibha_category.dart';
import '../home/photo_url.dart';
import 'package:provider/provider.dart';
import '../../config/theme_config.dart';
import '../../providers/auth_provider.dart';
import '../../providers/honours_provider.dart';
import 'apply_honour_screen.dart';
import 'bhamashah_details_screen.dart';
import 'pratibha_details_screen.dart';
import 'admin_honours_screen.dart';

class HonoursScreen extends StatefulWidget {
  const HonoursScreen({super.key});

  @override
  State<HonoursScreen> createState() => _HonoursScreenState();
}

class _HonoursScreenState extends State<HonoursScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final TextEditingController _searchCtrl = TextEditingController();
  
  static const _filters = [
    null,
    'Shiksha',
    'Seva',
    'Sarkari Seva',
    'Pratiyogi Pariksha',
    'Khel',
    'Kala',
    'Vyavsay',
    'Anya',
  ];
  String? _selectedCategory;

  bool _isSearching = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(() {
      setState(() {});
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _fetchData();
    });
  }
  
  void _fetchData() {
    context.read<HonoursProvider>().fetchHonours(
      category: _selectedCategory,
    );
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _showInfoDialog(bool isEnglish) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Text(isEnglish ? 'About Honours' : 'सम्मान के बारे में'),
        content: Text(isEnglish
            ? 'Honours recognise community members for outstanding contribution: Bhamashah (donors), achievers, and other notable individuals.\n\nTo be listed, apply through the community admin or the application option in this section. Applications from verified members and entries added by the admin appear directly; other applications are shown after admin review.'
            : 'सम्मान अनुभाग समाज के उत्कृष्ट योगदान देने वाले सदस्यों को मान्यता देता है: भामाशाह (दानदाता), उपलब्धि प्राप्त व्यक्ति और अन्य विशिष्ट जन।\n\nसूची में शामिल होने के लिए समाज के एडमिन या इस अनुभाग के आवेदन विकल्प से आवेदन करें। सत्यापित सदस्यों के आवेदन और एडमिन द्वारा जोड़ी गई प्रविष्टियाँ सीधे दिखाई देती हैं; अन्य आवेदन एडमिन समीक्षा के बाद दिखाए जाते हैं।'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(isEnglish ? 'Close' : 'बंद करें'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = context.watch<AuthProvider>();
    final user = authProvider.currentUserModel;
    final isAdmin = user?.role == 'admin' || user?.role == 'superadmin';
    final isMember = user?.role == 'member';
    final isEnglish = Localizations.localeOf(context).languageCode == 'en';
    final title = isEnglish ? 'Honours (Gaurav)' : 'सम्मान रत्न (गौरव)';
    final subtitle = isEnglish
        ? 'Honoring outstanding individuals'
        : 'समाज के उत्कृष्ट व्यक्तियों का सम्मान';
    final scaler = MediaQuery.textScalerOf(context);
    const lineHeight = 1.5;
    final headerHeight = (scaler.scale(18) + scaler.scale(12)) * lineHeight + 10;
    final searchHeight = scaler.scale(16) * 3.2 + 32;
    final labelHeight = scaler.scale(16) * 1.6 + 16;
    final tabHeight = labelHeight < 48 ? 48.0 : labelHeight;

    return Scaffold(
      backgroundColor: ThemeConfig.background,
      appBar: AppBar(
        toolbarHeight: _isSearching
            ? (searchHeight < kToolbarHeight ? kToolbarHeight : searchHeight)
            : (headerHeight < kToolbarHeight ? kToolbarHeight : headerHeight),
        title: _isSearching
            ? TextField(
                controller: _searchCtrl,
                minLines: 1,
                maxLines: 2,
                keyboardType: TextInputType.text,
                textInputAction: TextInputAction.done,
                inputFormatters: [FilteringTextInputFormatter.singleLineFormatter],
                autofocus: true,
                decoration: InputDecoration(
                  hintText: isEnglish ? 'Search name...' : 'नाम से खोजें...',
                  border: InputBorder.none,
                ),
                onChanged: (v) => setState(() {}),
              )
            : Tooltip(
                message: '$title\n$subtitle',
                excludeFromSemantics: true,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: ThemeConfig.textPrimary,
                        fontWeight: FontWeight.bold,
                        fontSize: 18,
                        height: lineHeight,
                      ),
                    ),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: ThemeConfig.textSecondary,
                        fontSize: 12,
                        height: lineHeight,
                      ),
                    ),
                  ],
                ),
              ),
        backgroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            tooltip: _isSearching
                ? (isEnglish ? 'Close search' : 'खोज बंद करें')
                : (isEnglish ? 'Search by name' : 'नाम से खोजें'),
            icon: Icon(_isSearching ? Icons.close : Icons.search, color: ThemeConfig.primary),
            onPressed: () {
              setState(() {
                _isSearching = !_isSearching;
                if (!_isSearching) {
                  _searchCtrl.clear();
                }
              });
            },
          ),
          IconButton(
            tooltip: isEnglish ? 'About Honours' : 'सम्मान रत्न के बारे में',
            icon: const Icon(Icons.info_outline, color: ThemeConfig.primary),
            onPressed: () => _showInfoDialog(isEnglish),
          ),
          if (isAdmin)
            IconButton(
              tooltip: isEnglish ? 'Manage honours' : 'सम्मान रत्न प्रबंधित करें',
              icon: const Icon(Icons.admin_panel_settings, color: ThemeConfig.primary),
              onPressed: () {
                Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminHonoursScreen()));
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
            Tab(height: tabHeight, text: isEnglish ? 'Bhamashah' : 'भामाशाह'),
            Tab(height: tabHeight, text: isEnglish ? 'Pratibha' : 'प्रतिभा'),
          ],
        ),
      ),
      body: Column(
        children: [
          // Search and Filter Area - Only for Pratibha Tab
          if (_tabController.index == 1)
            Container(
              color: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Column(
                children: [
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: _filters.map((filter) {
                        final isSelected = _selectedCategory == filter;
                        return Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            selected: isSelected,
                            showCheckmark: false,
                            selectedColor: ThemeConfig.primary,
                            backgroundColor: ThemeConfig.background,
                            shape: const StadiumBorder(),
                            side: BorderSide(
                              color: isSelected ? ThemeConfig.primary : ThemeConfig.border,
                            ),
                            label: Text(pratibhaCategoryLabel(context, filter)),
                            labelStyle: TextStyle(
                              color: isSelected ? Colors.white : ThemeConfig.textPrimary,
                              fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                              fontSize: 13,
                            ),
                            onSelected: (selected) {
                              if (!selected) return;
                              setState(() => _selectedCategory = filter);
                              context.read<HonoursProvider>().fetchPratibhas(filter);
                            },
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 8),
          
          Expanded(
            child: Consumer<HonoursProvider>(
              builder: (context, provider, child) {
                return TabBarView(
                  controller: _tabController,
                  children: [
                    _buildBhamashahTab(provider, isAdmin, isEnglish),
                    _buildPratibhaTab(provider, isAdmin, isEnglish),
                  ],
                );
              },
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: null,
        onPressed: () {
          final isBhamashahTab = _tabController.index == 0;
          Navigator.push<bool>(
            context,
            MaterialPageRoute<bool>(builder: (_) => ApplyHonourScreen(isAdminOrMember: (isAdmin || isMember), isBhamashah: isBhamashahTab)),
          ).then((saved) {
            if (saved == true && mounted) _fetchData();
          });
        },
        backgroundColor: ThemeConfig.primary,
        icon: Icon((isAdmin || isMember) ? Icons.add : Icons.military_tech, color: Colors.white),
        label: Text(
          (isAdmin || isMember)
              ? (isEnglish ? 'Add new' : 'नया जोड़ें')
              : (isEnglish ? 'Apply' : 'आवेदन करें'),
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
      ),
    );
  }

  Widget _buildLoadMore<T>(
    HonourPages<T> pages,
    VoidCallback loadMore,
    bool isEnglish,
  ) {
    if (pages.loadingMore) {
      return const Center(child: CircularProgressIndicator());
    }

    return Center(
      child: Column(
        children: [
          if (_searchCtrl.text.trim().isNotEmpty)
            Text(
              isEnglish
                  ? 'Search covers loaded entries only. Load more to search further.'
                  : 'खोज केवल लोड हुई सूची में हुई है। आगे खोजने के लिए और देखें।',
              textAlign: TextAlign.center,
            ),
          if (pages.hasMoreError)
            Text(pages.moreFailureReason(isEnglish) ??
                (isEnglish
                    ? 'Could not load more honours.'
                    : 'अगले सम्मान लोड नहीं हो सके।')),
          TextButton(
            onPressed: loadMore,
            child: Text(pages.hasMoreError
                ? (isEnglish ? 'Retry' : 'फिर से कोशिश करें')
                : (isEnglish ? 'Load more' : 'और देखें')),
          ),
        ],
      ),
    );
  }

  static final _whitespace = RegExp(r'\s+');

  static String _normalizeName(String value) =>
      value.trim().replaceAll(_whitespace, ' ').toLowerCase();

  Widget? _loadStatus<T>(HonourPages<T> pages, VoidCallback retry, bool isEnglish) {
    if (pages.isLoading) {
      return const Center(child: CircularProgressIndicator(color: ThemeConfig.primary));
    }
    if (!pages.hasLoadError) return null;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 80),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(pages.loadFailureReason(isEnglish) ??
                (isEnglish ? 'Could not load honours.' : 'सम्मान सूची लोड नहीं हो सकी।')),
            TextButton(
              onPressed: retry,
              child: Text(isEnglish ? 'Retry' : 'फिर से कोशिश करें'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBhamashahTab(HonoursProvider provider, bool isAdmin, bool isEnglish) {
    final pages = provider.bhamashahPages;
    final status = _loadStatus(pages, provider.fetchBhamashahs, isEnglish);
    if (status != null) return status;
    final query = _normalizeName(_searchCtrl.text);
    final filtered = pages.items
        .where((item) => query.isEmpty || _normalizeName(item.name).contains(query))
        .toList();

    return ListView(
      padding: const EdgeInsets.only(bottom: 80),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
          child: Text(isEnglish ? 'Eminent Bhamashahs' : 'प्रतिष्ठित भामाशाह', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        ),
        if (filtered.isEmpty && !pages.hasMore)
          Center(child: Padding(padding: const EdgeInsets.all(32), child: Text(isEnglish ? 'No Bhamashah found.' : 'कोई भामाशाह नहीं मिला।', style: const TextStyle(color: ThemeConfig.textSecondary))))
        else
          ...filtered.map((item) => Card(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: const BorderSide(color: ThemeConfig.border),
            ),
            color: Colors.white,
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () {
                Navigator.push(context, MaterialPageRoute(
                  builder: (_) => BhamashahDetailsScreen(bhamashah: item, isAdmin: isAdmin, onRefresh: _fetchData),
                ));
              },
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    _thumbnail(item.photoUrl, const Icon(Icons.person, color: ThemeConfig.textSecondary, size: 30)),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(item.name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.black87)),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              const Icon(Icons.location_on_outlined, size: 14, color: ThemeConfig.textHint),
                              const SizedBox(width: 4),
                              Expanded(child: Text(item.district != null && item.district!.isNotEmpty ? item.district! : '-', style: const TextStyle(color: ThemeConfig.textHint, fontSize: 13), maxLines: 1, overflow: TextOverflow.ellipsis)),
                            ],
                          ),
                          if (item.donationAmount != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 8.0),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: Colors.green.shade50,
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: Colors.green.shade100),
                                ),
                                child: Text(
                                  isEnglish ? 'Donation: ₹${item.donationAmount}' : 'योगदान: ₹${item.donationAmount}',
                                  style: TextStyle(color: Colors.green.shade700, fontWeight: FontWeight.bold, fontSize: 12),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.only(left: 8.0),
                      child: Icon(Icons.chevron_right, color: ThemeConfig.textHint),
                    ),
                  ],
                ),
              ),
            ),
          )).toList(),
        if (pages.hasMore)
          _buildLoadMore(pages, provider.loadMoreBhamashahs, isEnglish),
      ],
    );
  }

  Widget _buildPratibhaTab(HonoursProvider provider, bool isAdmin, bool isEnglish) {
    final pages = provider.pratibhaPages;
    final status = _loadStatus(pages, () => provider.fetchPratibhas(_selectedCategory), isEnglish);
    if (status != null) return status;
    final query = _normalizeName(_searchCtrl.text);
    final filtered = pages.items
        .where((item) => query.isEmpty || _normalizeName(item.name).contains(query))
        .toList();

    return ListView(
      padding: const EdgeInsets.only(bottom: 80),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
          child: Text(isEnglish ? 'Eminent Talents' : 'प्रतिष्ठित प्रतिभाएं', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        ),
        if (filtered.isEmpty && !pages.hasMore)
          Center(child: Padding(padding: const EdgeInsets.all(32), child: Text(isEnglish ? 'No talent found.' : 'कोई प्रतिभा नहीं मिली।', style: const TextStyle(color: ThemeConfig.textSecondary))))
        else
          ...filtered.map((item) => Card(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: const BorderSide(color: ThemeConfig.border),
            ),
            color: Colors.white,
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () {
                Navigator.push(context, MaterialPageRoute(
                  builder: (_) => PratibhaDetailsScreen(pratibha: item, isAdmin: isAdmin, onRefresh: _fetchData),
                ));
              },
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    _thumbnail(item.photoUrl, const Icon(Icons.military_tech, color: ThemeConfig.primary, size: 30)),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(item.name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.black87)),
                              if (item.year != null && item.year!.isNotEmpty)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(color: Colors.orange.shade50, borderRadius: BorderRadius.circular(4), border: Border.all(color: Colors.orange.shade200)),
                                  child: Text(isEnglish ? 'Year: ${item.year}' : 'वर्ष: ${item.year}', style: TextStyle(color: Colors.orange.shade800, fontSize: 10, fontWeight: FontWeight.bold)),
                                ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(item.achievement, style: const TextStyle(color: ThemeConfig.textSecondary, fontSize: 13), maxLines: 2, overflow: TextOverflow.ellipsis),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              const Icon(Icons.location_on_outlined, size: 14, color: ThemeConfig.textHint),
                              const SizedBox(width: 4),
                              Expanded(child: Text(item.district != null && item.district!.isNotEmpty ? item.district! : '-', style: const TextStyle(color: ThemeConfig.textHint, fontSize: 12))),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.only(left: 8.0),
                      child: Icon(Icons.chevron_right, color: ThemeConfig.textHint),
                    ),
                  ],
                ),
              ),
            ),
          )).toList(),
        if (pages.hasMore)
          _buildLoadMore(pages, provider.loadMorePratibhas, isEnglish),
      ],
    );
  }
}

Widget _thumbnail(String? rawUrl, Icon fallback) {
  final url = validatedPhotoUrl(rawUrl);
  return Container(
    width: 60,
    height: 60,
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      color: ThemeConfig.background,
      borderRadius: BorderRadius.circular(12),
    ),
    child: url == null
        ? fallback
        : Image.network(
            url,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => fallback,
          ),
  );
}
