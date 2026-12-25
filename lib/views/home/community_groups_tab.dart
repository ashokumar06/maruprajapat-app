import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'community_category.dart';
import 'package:provider/provider.dart';
import '../../config/theme_config.dart';
import '../../providers/auth_provider.dart';
import '../../services/api_client.dart';
import '../../services/api_error.dart';
import 'create_community_screen.dart';
import 'community_details_screen.dart';

class CommunityGroupsTab extends StatelessWidget {
  /// Opens on the admin approval requests tab (ignored for non-admins).
  final bool openRequests;

  const CommunityGroupsTab({super.key, this.openRequests = false});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final uid = auth.firebaseUser?.uid;
    if (uid == null) return Scaffold(appBar: AppBar());
    final user = auth.currentUserModel;
    final role = user != null && user.uid == uid ? user.role.toLowerCase() : 'guest';
    return _GroupsView(
      key: ValueKey((uid, role)),
      uid: uid,
      role: role,
      openRequests: openRequests,
    );
  }
}

class _GroupsView extends StatefulWidget {
  final String uid;
  final String role;
  final bool openRequests;

  const _GroupsView({
    super.key,
    required this.uid,
    required this.role,
    required this.openRequests,
  });

  @override
  State<_GroupsView> createState() => _CommunityGroupsTabState();
}

class _CommunityGroupsTabState extends State<_GroupsView> with SingleTickerProviderStateMixin {
  bool get _isCurrent => mounted &&
      context.read<AuthProvider>().firebaseUser?.uid == widget.uid;

  late TabController _tabController;
  final TextEditingController _searchController = TextEditingController();
  
  final _myCommunities = _CommunityList();
  final _allCommunities = _CommunityList();
  final _pendingRequests = _CommunityList();
  final _joiningCommunityIds = <int>{};
  final _reviewingCommunityIds = <int>{};

  String _searchQuery = "";
  String? _selectedCategory;
  
  int _tabLength = 2;
  bool _isAdmin = false;
  bool _isMember = false;
  bool _isRegularUser = false;

  int get _initialTab => widget.openRequests && _isAdmin ? 2 : 0;

  @override
  void initState() {
    super.initState();
    final role = widget.role;
    _isAdmin = role == 'admin' || role == 'superadmin';
    _isMember = role == 'member';
    _isRegularUser = !_isAdmin && !_isMember;

    if (_isAdmin) {
      _tabLength = 3;
    } else if (_isMember) {
      _tabLength = 2;
    } else {
      _tabLength = 1;
    }

    _tabController = TabController(length: _tabLength, vsync: this, initialIndex: _initialTab);

    _searchController.addListener(() {
      if (_searchController.text == _searchQuery) return;
      setState(() {
        _searchQuery = _searchController.text;
      });
      _fetchAllCommunities(clearItems: true);
    });

    if (!_isRegularUser) {
      _fetchMyCommunities();
    }
    _fetchAllCommunities();
    if (_isAdmin) {
      _fetchPendingRequests();
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _fetchMyCommunities({int page = 1}) =>
      _fetchCommunities(_myCommunities, '/api/v1/communities/my', page: page);

  Future<void> _fetchAllCommunities({bool clearItems = false, int page = 1}) =>
      _fetchCommunities(
        _allCommunities,
        '/api/v1/communities/',
        clearItems: clearItems,
        page: page,
        queryParameters: {
          if (_searchQuery.isNotEmpty) 'query': _searchQuery,
          if (_selectedCategory != null && _selectedCategory != 'सभी')
            'category': _selectedCategory,
        },
      );

  Future<void> _fetchPendingRequests({int page = 1}) => _fetchCommunities(
        _pendingRequests,
        '/api/v1/communities/requests',
        page: page,
      );

  Future<void> _fetchCommunities(
    _CommunityList list,
    String path, {
    required int page,
    bool clearItems = false,
    Map<String, dynamic>? queryParameters,
  }) async {
    if (!_isCurrent || (page > 1 && list.isLoading)) return;
    final request = ++list.request;
    setState(() {
      list.isLoading = true;
      list.failedPage = null;
      list.loadError = null;
      if (clearItems) {
        list.items = [];
        list.nextPage = null;
        list.total = 0;
      }
    });

    try {
      final response = await ApiClient().dio.get(
        path,
        options: ApiClient.forUser(widget.uid),
        queryParameters: {...?queryParameters, 'page': page},
      );
      final items = response.data['items'] as List<dynamic>;
      if (!_isCurrent || request != list.request) return;
      final total = response.data['total'] as int;
      final totalPages = response.data['total_pages'] as int;
      setState(() {
        list.items = page == 1 ? items : [...list.items, ...items];
        list.total = total;
        list.nextPage = page < totalPages ? page + 1 : null;
        list.isLoading = false;
      });
    } catch (e) {
      if (!_isCurrent || request != list.request) return;
      setState(() {
        list.failedPage = page;
        list.loadError = e;
        list.isLoading = false;
      });
    }
  }

  Widget _buildNextPage(
    _CommunityList list,
    bool isEnglish,
    Future<void> Function({int page}) fetch,
  ) {
    final page = list.nextPage;
    if (page == null || list.failedPage == page) return const SizedBox.shrink();
    return Center(
      child: TextButton(
        onPressed: list.isLoading ? null : () => fetch(page: page),
        child: Text(list.isLoading
            ? (isEnglish ? 'Loading…' : 'लोड हो रहा है…')
            : (isEnglish ? 'Load more' : 'और देखें')),
      ),
    );
  }

  Widget _buildLoadError(_CommunityList list, bool isEnglish, VoidCallback retry) {
    final error = list.loadError;
    final reason = error == null ? null : apiFailureReason(error, isEnglish);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(
        children: [
          Text(reason ?? (isEnglish
              ? 'Could not load this list.'
              : 'यह सूची लोड नहीं हो सकी।')),
          TextButton(
            onPressed: retry,
            child: Text(isEnglish ? 'Retry' : 'फिर से कोशिश करें'),
          ),
        ],
      ),
    );
  }

  Future<void> _joinCommunity(int id) async {
    if (!_isCurrent || _joiningCommunityIds.contains(id)) return;
    setState(() => _joiningCommunityIds.add(id));
    try {
      final response = await ApiClient().dio.post(
        '/api/v1/communities/$id/join',
        options: ApiClient.forUser(widget.uid),
      );
      if (!mounted || !_isCurrent) return;
      if (response.data != null && response.data['success'] == true) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(Localizations.localeOf(context).languageCode == 'en' 
              ? 'Successfully joined community!' 
              : 'समुदाय सफलतापूर्वक जॉइन किया गया!')),
        );
        await Future.wait([_fetchMyCommunities(), _fetchAllCommunities()]);
      }
    } catch (e) {
      if (!mounted || !_isCurrent) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(apiErrorMessage(context, e))),
      );
    } finally {
      if (_isCurrent) setState(() => _joiningCommunityIds.remove(id));
    }
  }

  Future<void> _reviewRequest(int id, bool approve) async {
    if (!_isCurrent || _reviewingCommunityIds.contains(id)) return;
    setState(() => _reviewingCommunityIds.add(id));
    try {
      final response = await ApiClient().dio.post(
        '/api/v1/communities/$id/review',
        options: ApiClient.forUser(widget.uid),
        data: {'approve': approve},
      );
      if (!mounted || !_isCurrent) return;
      if (response.data != null && response.data['success'] == true) {
        final isEnglish = Localizations.localeOf(context).languageCode == 'en';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(isEnglish
              ? (approve ? 'Community approved.' : 'Community rejected.')
              : (approve ? 'समुदाय स्वीकृत किया गया!' : 'समुदाय अस्वीकृत किया गया।'))),
        );
        setState(() {
          _pendingRequests.items = _pendingRequests.items
              .where((request) => request['id'] != id)
              .toList();
        });
        await Future.wait([_fetchPendingRequests(), _fetchAllCommunities()]);
      }
    } catch (e) {
      if (!mounted || !_isCurrent) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(apiErrorMessage(context, e))),
      );
    } finally {
      if (_isCurrent) setState(() => _reviewingCommunityIds.remove(id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEnglish = Localizations.localeOf(context).languageCode == 'en';

    final screenTitle = isEnglish ? 'Samaj Communities' : 'समाज समुदाय';
    final scaler = MediaQuery.textScalerOf(context);
    final toolbarHeight = scaler.scale(22) * 1.5 + 24;
    final labelHeight = scaler.scale(14) * 1.6 + 16;
    final tabHeight = labelHeight < 48 ? 48.0 : labelHeight;

    return Scaffold(
      backgroundColor: ThemeConfig.background,
      appBar: AppBar(
        toolbarHeight: toolbarHeight < kToolbarHeight ? kToolbarHeight : toolbarHeight,
        title: Tooltip(
          message: screenTitle,
          excludeFromSemantics: true,
          child: Text(
            screenTitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: ThemeConfig.textPrimary,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        backgroundColor: Colors.white,
        elevation: 0.5,
        bottom: _tabLength > 1
            ? TabBar(
                isScrollable: true,
                tabAlignment: TabAlignment.center,
                controller: _tabController,
                labelColor: ThemeConfig.primary,
                unselectedLabelColor: ThemeConfig.textSecondary,
                indicatorColor: ThemeConfig.primary,
                indicatorWeight: 3,
                tabs: [
                  Tab(height: tabHeight, text: isEnglish ? 'My Communities' : 'मेरे समुदाय'),
                  Tab(height: tabHeight, text: isEnglish ? 'All Communities' : 'सभी समुदाय'),
                  if (_isAdmin) Tab(height: tabHeight, text: isEnglish ? 'Requests' : 'अनुरोध'),
                ],
              )
            : null,
      ),
      body: _tabLength > 1
          ? TabBarView(
              controller: _tabController,
              children: [
                _buildMyCommunitiesTab(isEnglish),
                _buildAllCommunitiesTab(isEnglish),
                if (_isAdmin) _buildRequestsTab(isEnglish),
              ],
            )
          : _buildAllCommunitiesTab(isEnglish),
    );
  }

  Widget _buildMyCommunitiesTab(bool isEnglish) {
    return RefreshIndicator(
      onRefresh: _fetchMyCommunities,
      child: ListView(
        key: const PageStorageKey('communities-my'),
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.zero,
        children: [
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildBannerCard(isEnglish),
                const SizedBox(height: 20),
                Text(
                  isEnglish ? 'My Communities (${_myCommunities.total})' : 'मेरे समुदाय (${_myCommunities.total})',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: ThemeConfig.textPrimary),
                ),
              ],
            ),
          ),
          if (_myCommunities.hasError)
            _buildLoadError(
              _myCommunities,
              isEnglish,
              () => _fetchMyCommunities(page: _myCommunities.failedPage ?? 1),
            ),
          if (_myCommunities.isLoading && _myCommunities.items.isEmpty)
            const Center(child: Padding(padding: EdgeInsets.all(20), child: CircularProgressIndicator()))
          else if (_myCommunities.items.isEmpty && !_myCommunities.hasError)
            Padding(
              padding: const EdgeInsets.all(16.0),
              child: _buildEmptyState(isEnglish ? 'You are not in any communities yet.' : 'आप अभी तक किसी समुदाय में शामिल नहीं हैं।'),
            )
          else
            ..._myCommunities.items.map((c) => _buildCommunityCard(c, isEnglish, isMy: true)),
          _buildNextPage(_myCommunities, isEnglish, _fetchMyCommunities),
        ],
      ),
    );
  }

  Widget _buildAllCommunitiesTab(bool isEnglish) {
    return RefreshIndicator(
      onRefresh: _fetchAllCommunities,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    minLines: 1,
                    maxLines: 2,
                    keyboardType: TextInputType.text,
                    inputFormatters: [FilteringTextInputFormatter.singleLineFormatter],
                    textInputAction: TextInputAction.done,
                    controller: _searchController,
                    decoration: InputDecoration(
                      hintMaxLines: 2,
                      hintText: isEnglish ? 'Search community...' : 'समुदाय खोजें...',
                      prefixIcon: const Icon(Icons.search, color: ThemeConfig.textHint),
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: ThemeConfig.border),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: ThemeConfig.border),
                      ),
                      contentPadding: const EdgeInsets.symmetric(vertical: 0),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                PopupMenuButton<String>(
                  icon: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: ThemeConfig.border),
                    ),
                    child: const Icon(Icons.filter_list, color: ThemeConfig.primary),
                  ),
                  onSelected: (cat) {
                    if (cat == (_selectedCategory ?? 'सभी')) {
                      final failedPage = _allCommunities.failedPage;
                      if (failedPage != null) {
                        _fetchAllCommunities(page: failedPage);
                      }
                      return;
                    }
                    _selectedCategory = cat;
                    _fetchAllCommunities(clearItems: true);
                  },
                  itemBuilder: (context) {
                    return ['सभी', ...communityCategories.keys].map((cat) {
                      return PopupMenuItem<String>(
                        value: cat,
                        child: Text(isEnglish && cat == 'सभी'
                            ? 'All'
                            : communityCategoryLabel(cat, isEnglish)),
                      );
                    }).toList();
                  },
                ),
              ],
            ),
          ),
          if (_allCommunities.hasError)
            _buildLoadError(
              _allCommunities,
              isEnglish,
              () => _fetchAllCommunities(page: _allCommunities.failedPage ?? 1),
            ),
          Expanded(
            child: _allCommunities.items.isEmpty
                ? _buildEmptyList(
                    _allCommunities,
                    isEnglish ? 'No communities found.' : 'कोई समुदाय नहीं मिला।',
                  )
                : ListView.builder(
                    key: const PageStorageKey('communities-all'),
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: EdgeInsets.zero,
                    itemCount: _allCommunities.items.length + 1,
                    itemBuilder: (context, index) {
                      if (index == _allCommunities.items.length) {
                        return _buildNextPage(_allCommunities, isEnglish, _fetchAllCommunities);
                      }
                      final c = _allCommunities.items[index];
                      return _buildCommunityCard(c, isEnglish, isMy: false);
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyList(_CommunityList list, String message) {
    return CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        SliverFillRemaining(
          hasScrollBody: false,
          child: list.isLoading
              ? const Center(child: CircularProgressIndicator())
              : list.hasError
                  ? const SizedBox.shrink()
                  : _buildEmptyState(message),
        ),
      ],
    );
  }

  Widget _buildRequestsTab(bool isEnglish) {
    return RefreshIndicator(
      onRefresh: _fetchPendingRequests,
      child: Column(
        children: [
          if (_pendingRequests.hasError)
            _buildLoadError(
              _pendingRequests,
              isEnglish,
              () => _fetchPendingRequests(page: _pendingRequests.failedPage ?? 1),
            ),
          Expanded(child: _buildRequestList(isEnglish)),
        ],
      ),
    );
  }

  Widget _buildRequestList(bool isEnglish) {
    return _pendingRequests.items.isEmpty
              ? _buildEmptyList(
                  _pendingRequests,
                  isEnglish ? 'No pending approval requests.' : 'कोई लंबित स्वीकृति अनुरोध नहीं है।',
                )
              : ListView.builder(
                  key: const PageStorageKey('communities-pending'),
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(16.0),
                  itemCount: _pendingRequests.items.length + 1,
                  itemBuilder: (context, index) {
                    if (index == _pendingRequests.items.length) {
                      return _buildNextPage(_pendingRequests, isEnglish, _fetchPendingRequests);
                    }
                    final c = _pendingRequests.items[index];
                    final id = c['id'] as int;
                    final isReviewing = _reviewingCommunityIds.contains(id);
                    return Card(
                      color: Colors.white,
                      margin: const EdgeInsets.only(bottom: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                        side: const BorderSide(color: ThemeConfig.border),
                      ),
                      elevation: 0,
                      child: Padding(
                        padding: const EdgeInsets.all(16.0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                CircleAvatar(
                                  radius: 24,
                                  backgroundColor: ThemeConfig.primaryLight,
                                  child: const Icon(Icons.group_work, color: ThemeConfig.primary, size: 28),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        c['name'] ?? '',
                                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: ThemeConfig.textPrimary),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        communityCategoryLabel(c['category'] ?? '', isEnglish),
                                        style: const TextStyle(fontSize: 12, color: ThemeConfig.primary, fontWeight: FontWeight.w500),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Text(
                              c['description'] ?? '',
                              style: const TextStyle(fontSize: 13, color: ThemeConfig.textSecondary, height: 1.4),
                            ),
                            const SizedBox(height: 16),
                            Align(
                              alignment: AlignmentDirectional.centerEnd,
                              child: Wrap(
                                alignment: WrapAlignment.end,
                                spacing: 12,
                                runSpacing: 8,
                                children: [
                                  OutlinedButton(
                                    onPressed: isReviewing ? null : () => _reviewRequest(id, false),
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: ThemeConfig.error,
                                      side: const BorderSide(color: ThemeConfig.error),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                    ),
                                    child: Text(isEnglish ? 'Reject' : 'अस्वीकार करें'),
                                  ),
                                  ElevatedButton(
                                    onPressed: isReviewing ? null : () => _reviewRequest(id, true),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: Colors.green,
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                    ),
                                    child: Text(isEnglish ? 'Approve' : 'स्वीकार करें'),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
  }

  Widget _buildBannerCard(bool isEnglish) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: ThemeConfig.border),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: ThemeConfig.primaryLight,
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.groups, color: ThemeConfig.primary, size: 36),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isEnglish ? 'Connect with Communities' : 'समुदाय से जुड़ें, समाज को मजबूत बनाएं',
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: ThemeConfig.textPrimary),
                ),
                const SizedBox(height: 4),
                Text(
                  isEnglish 
                      ? 'Create groups, add members, post updates, and lead your community.' 
                      : 'समुदाय बनाएं, सदस्य जोड़ें, गतिविधियां चलाएं और समाज को एक नई दिशा दें।',
                  style: const TextStyle(fontSize: 12, color: ThemeConfig.textSecondary, height: 1.4),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ElevatedButton(
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(builder: (context) => const CreateCommunityScreen()),
                        ).then((_) {
                          _fetchMyCommunities();
                          _fetchAllCommunities();
                        });
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: ThemeConfig.primary,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      ),
                      child: Text(isEnglish ? 'Create' : 'समुदाय बनाएं', style: const TextStyle(fontSize: 12, color: Colors.white)),
                    ),
                    OutlinedButton(
                      onPressed: () {
                        _tabController.animateTo(1);
                      },
                      style: OutlinedButton.styleFrom(
                        foregroundColor: ThemeConfig.primary,
                        side: const BorderSide(color: ThemeConfig.primary),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      ),
                      child: Text(isEnglish ? 'Join' : 'समुदाय जॉइन करें', style: const TextStyle(fontSize: 12)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryIcon(String category) {
    Color bgColor = Colors.grey[200]!;
    IconData iconData = Icons.groups;
    Color iconColor = Colors.grey[700]!;

    final cat = category.trim();
    if (cat.contains('शिक्षा • सेवा')) {
      bgColor = const Color(0xFFE3ECEF);
      iconData = Icons.apartment;
      iconColor = const Color(0xFF5A7B8C);
    } else if (cat.contains('सेवा • सहयोग')) {
      bgColor = const Color(0xFFFFF2E6);
      iconData = Icons.handshake_outlined;
      iconColor = const Color(0xFFE28B43);
    } else if (cat.contains('शिक्षा • मार्गदर्शन')) {
      bgColor = const Color(0xFFECEFF1);
      iconData = Icons.school_outlined;
      iconColor = const Color(0xFF37474F);
    } else if (cat.contains('सेवा • स्वास्थ्य')) {
      bgColor = const Color(0xFFFFEBEE);
      iconData = Icons.local_hospital_outlined;
      iconColor = const Color(0xFFD32F2F);
    } else if (cat.contains('युवा • विकास')) {
      bgColor = const Color(0xFFE8F5E9);
      iconData = Icons.trending_up;
      iconColor = const Color(0xFF2E7D32);
    } else if (cat.contains('महिला • उत्थान')) {
      bgColor = const Color(0xFFF3E5F5);
      iconData = Icons.face_3_outlined;
      iconColor = const Color(0xFF7B1FA2);
    }

    return Container(
      width: 56,
      height: 56,
      decoration: BoxDecoration(
        color: bgColor,
        shape: BoxShape.circle,
      ),
      child: Center(
        child: Icon(
          iconData,
          color: iconColor,
          size: 28,
        ),
      ),
    );
  }

  Widget _buildCommunityCard(dynamic c, bool isEnglish, {required bool isMy}) {
    final role = c['role_in_community'] as String?;
    final isJoining = _joiningCommunityIds.contains(c['id']);
    final isApproved = c['is_approved'] as bool;
    final int membersCount = c['members_count'] ?? 0;
    final int postsCount = c['posts_count'] ?? 0;

    final stack = !(isMy || role != null) &&
        (MediaQuery.sizeOf(context).width < 360 ||
            MediaQuery.textScalerOf(context).scale(11) > 14);
    final action = isMy || role != null
        ? const Icon(Icons.chevron_right, color: ThemeConfig.textHint)
        : ElevatedButton(
            onPressed: isJoining ? null : () => _joinCommunity(c['id']),
            style: ElevatedButton.styleFrom(
              backgroundColor: ThemeConfig.primary,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              minimumSize: Size.zero,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
            ),
            child: Text(
              isJoining
                  ? (isEnglish ? 'Joining…' : 'जुड़ रहे हैं…')
                  : (isEnglish ? 'Join' : 'जॉइन'),
              style: TextStyle(fontSize: 11, color: isJoining ? ThemeConfig.textSecondary : Colors.white),
            ),
          );

    return Container(
      color: Colors.white,
      child: Column(
        children: [
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            leading: _buildCategoryIcon(c['category'] ?? ''),
            title: Wrap(
              spacing: 6,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  c['name'] ?? '',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: ThemeConfig.textPrimary),
                ),
                if (role != null) ...[
                  _buildRoleBadge(role, isEnglish),
                ],
                if (!isApproved) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.amber.shade100,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      isEnglish ? 'Pending' : 'लंबित',
                      style: TextStyle(color: Colors.amber.shade900, fontSize: 10, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ],
            ),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 4),
                Text(
                  communityCategoryLabel(c['category'] ?? '', isEnglish),
                  style: const TextStyle(fontSize: 12, color: ThemeConfig.primary, fontWeight: FontWeight.w500),
                ),
                const SizedBox(height: 6),
                Text.rich(
                  TextSpan(
                    style: const TextStyle(fontSize: 11, color: ThemeConfig.textSecondary),
                    children: [
                      TextSpan(
                        text: isEnglish
                            ? 'Members: $membersCount   Posts: $postsCount   Activity: '
                            : 'सदस्य: $membersCount   पोस्ट: $postsCount   गतिविधि: ',
                      ),
                      TextSpan(
                        text: isEnglish ? 'Active' : 'सक्रिय',
                        style: const TextStyle(color: Colors.green, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                ),
                if (stack) action,
              ],
            ),
            trailing: stack ? null : action,
            onTap: isMy || role != null
                ? () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (context) => CommunityDetailsScreen(communityId: c['id'])),
                    ).then((_) {
                      _fetchMyCommunities();
                      _fetchAllCommunities();
                    });
                  }
                : null,
          ),
          const Divider(height: 1, color: ThemeConfig.border, indent: 16, endIndent: 16),
        ],
      ),
    );
  }

  Widget _buildRoleBadge(String role, bool isEnglish) {
    String label = isEnglish ? 'Member' : 'सदस्य';
    Color color = Colors.grey;
    if (role == 'admin') {
      label = isEnglish ? 'Admin' : 'एडमिन';
      color = Colors.orange;
    } else if (role == 'manager') {
      label = isEnglish ? 'Manager' : 'मैनेजर';
      color = Colors.blue;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Text(
        label,
        style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.bold),
      ),
    );
  }

  Widget _buildEmptyState(String text) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(40.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.group_work_outlined, size: 64, color: ThemeConfig.textHint.withOpacity(0.4)),
            const SizedBox(height: 16),
            Text(
              text,
              style: const TextStyle(color: ThemeConfig.textSecondary, fontSize: 14),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class _CommunityList {
  List<dynamic> items = [];
  bool isLoading = false;
  int? failedPage;
  Object? loadError;
  bool get hasError => failedPage != null;
  int request = 0;
  int total = 0;
  int? nextPage;
}
