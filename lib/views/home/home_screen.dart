import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/api_client.dart';
import '../news/news_screen.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../config/theme_config.dart';
import '../../providers/home_provider.dart';
import '../../providers/news_provider.dart';
import '../../providers/auth_provider.dart';
import '../../models/post_model.dart';
import '../widgets/inline_youtube_player.dart';
import '../widgets/post_content_view.dart';
import '../widgets/post_location_link.dart';
import '../widgets/post_image_fallback.dart';
import '../widgets/poll_view.dart';
import '../profile/profile_screen.dart';
import '../profile/apply_membership_screen.dart';
import '../explore/explore_screen.dart';
import 'members_list_screen.dart';
import 'community_screen.dart';
import 'events_screen.dart';
import 'complaints_screen.dart';
import 'notices_screen.dart';
import 'schemes_screen.dart';
import 'admin_approvals_screen.dart';
import 'all_people_screen.dart';
import '../main/notifications_tab.dart';
import '../blood/blood_requests_screen.dart';
import 'temples_screen.dart';
import 'add_temple_screen.dart';

class HomeScreen extends StatefulWidget {
  final VoidCallback? onNavigateToNews;
  const HomeScreen({super.key, this.onNavigateToNews});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  bool _isSearching = false;
  int _unreadCount = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<HomeProvider>().fetchHomeData();
    });
    _refreshUnread();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refreshUnread();
  }

  Future<void> _refreshUnread() async {
    try {
      final response = await ApiClient().dio.get(
        '/notifications/',
        queryParameters: {'skip': 0, 'limit': 20},
      );
      final data = response.data;
      if (data is! List) return;
      final prefs = await SharedPreferences.getInstance();
      final key = await lastSeenNotificationKey(prefs);
      // No signed-in uid: no badge (never reuse another user's marker).
      final count = key == null
          ? 0
          : data
              .whereType<Map>()
              .where((e) =>
                  ((e['id'] as num?)?.toInt() ?? 0) > (prefs.getInt(key) ?? 0))
              .length;
      if (!mounted) return;
      setState(() => _unreadCount = count);
    } catch (e) {
      debugPrint('Unread notifications error: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ThemeConfig.background,
      body: SafeArea(
        child: Consumer2<HomeProvider, AuthProvider>(
          builder: (context, homeProvider, authProvider, child) {
            final posts = context.select<NewsProvider, List<PostModel>>(
              (news) => homeProvider.posts
                  .where((post) => !news.isBlocked(post.authorId))
                  .toList(),
            );
            if (homeProvider.isLoading &&
                homeProvider.notices.isEmpty &&
                posts.isEmpty) {
              return const Center(child: CircularProgressIndicator());
            }

            final user = authProvider.currentUserModel;
            final isEnglish = Localizations.localeOf(context).languageCode == 'en';
            final displayText = (user != null && user.fullName.isNotEmpty)
                ? user.fullName
                : (isEnglish ? 'Shree Maru Prajapat Samaj' : 'श्री मारू प्रजापत समाज');

            return RefreshIndicator(
              onRefresh: () => context.read<HomeProvider>().fetchHomeData(),
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  // 1. Top Bar
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16.0,
                        vertical: 12.0,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Row(
                              children: [
                                const CircleAvatar(
                                  radius: 18,
                                  backgroundColor: Colors.white,
                                  backgroundImage: AssetImage(
                                    'assets/images/logo.png',
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    displayText,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: ThemeConfig.primary,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 16,
                                      letterSpacing: 0.2,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Row(
                            children: [
                              IconButton(
                                icon: Icon(
                                  _isSearching ? Icons.close : Icons.search,
                                  color: ThemeConfig.textPrimary,
                                ),
                                onPressed: () {
                                  setState(() {
                                    _isSearching = !_isSearching;
                                  });
                                },
                              ),
                              IconButton(
                                icon: Badge(
                                  isLabelVisible: _unreadCount > 0,
                                  backgroundColor: ThemeConfig.error,
                                  label: Text(
                                    _unreadCount > 9 ? '9+' : '$_unreadCount',
                                  ),
                                  child: const Icon(
                                    Icons.notifications_outlined,
                                    color: ThemeConfig.textPrimary,
                                  ),
                                ),
                                onPressed: () async {
                                  await Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (context) => const NotificationsTab(),
                                    ),
                                  );
                                  _refreshUnread();
                                },
                              ),
                              const SizedBox(width: 8),
                              InkWell(
                                onTap: () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (context) =>
                                          const ProfileScreen(),
                                    ),
                                  );
                                },
                                child: CircleAvatar(
                                  radius: 18,
                                  backgroundColor: ThemeConfig.primaryLight,
                                  backgroundImage:
                                      (user?.profilePhotoUrl != null &&
                                          user!.profilePhotoUrl.isNotEmpty)
                                      ? NetworkImage(user.profilePhotoUrl)
                                      : null,
                                  child:
                                      (user?.profilePhotoUrl == null ||
                                          user!.profilePhotoUrl.isEmpty)
                                      ? const Icon(
                                          Icons.person,
                                          color: ThemeConfig.primary,
                                        )
                                      : null,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),

                  // 2. Search Bar & Filter Row (Mockup Style)
                  if (_isSearching)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16.0,
                          vertical: 8.0,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Container(
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(30),
                                  border: Border.all(color: ThemeConfig.border),
                                ),
                                child: TextField(
                                  onSubmitted: (val) {
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => MembersListScreen(
                                          initialQuery: val.trim(),
                                        ),
                                      ),
                                    );
                                  },
                                  autofocus: true,
                                  decoration: const InputDecoration(
                                    hintText: 'खोजें...',
                                    hintStyle: TextStyle(
                                      color: ThemeConfig.textHint,
                                    ),
                                    prefixIcon: Icon(
                                      Icons.search,
                                      color: ThemeConfig.textHint,
                                    ),
                                    border: InputBorder.none,
                                    contentPadding: EdgeInsets.symmetric(
                                      vertical: 12,
                                      horizontal: 16,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                shape: BoxShape.circle,
                                border: Border.all(color: ThemeConfig.border),
                              ),
                              child: const Icon(
                                Icons.tune,
                                color: ThemeConfig.primary,
                                size: 20,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                  // 3. Important Notices (महत्वपूर्ण सूचना)
                  if (homeProvider.notices.isNotEmpty) ...[
                    SliverToBoxAdapter(
                      child: _buildSectionHeader(
                        isEnglish ? 'Important Notices' : 'महत्वपूर्ण सूचना',
                        isEnglish ? 'View All >' : 'सभी देखें >',
                      ),
                    ),
                    SliverToBoxAdapter(
                      child: SizedBox(
                        height: 140,
                        child: ListView.builder(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          itemCount: homeProvider.notices.length,
                          itemBuilder: (context, index) {
                            final notice = homeProvider.notices[index];
                            // Map category to icon and color
                            IconData icon = Icons.description;
                            Color color = Colors.blue;
                            if (notice.category == 'scholarship') {
                              icon = Icons.school;
                              color = ThemeConfig.primary;
                            } else if (notice.category == 'blood_request') {
                              icon = Icons.bloodtype;
                              color = ThemeConfig.error;
                            } else if (notice.category == 'meeting') {
                              icon = Icons.groups;
                              color = ThemeConfig.success;
                            }
                            return _buildNoticeCard(
                              notice.title,
                              notice.content,
                              icon,
                              color,
                            );
                          },
                        ),
                      ),
                    ),
                  ],

                  // 4. Banner Carousel
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Container(
                        height: 140,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(16),
                          image: const DecorationImage(
                            image: AssetImage('assets/images/banner.png'),
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                    ),
                  ),

                  // 5. Quick Actions (त्वरित कार्य)
                  SliverToBoxAdapter(
                    child: _buildSectionHeader(
                      isEnglish ? 'Quick Actions' : 'त्वरित कार्य', 
                      isEnglish ? 'View All >' : 'सभी देखें >',
                      onTapAction: () => _showMoreServicesSheet(context, user, isEnglish),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16.0),
                      child: Builder(
                        builder: (context) {
                          final role = user?.role;
                          final List<Widget> actionIcons = [];

                          if (role == null || role == 'guest') {
                            // Guest actions (Public only)
                            actionIcons.addAll([
                              _buildActionIcon(Icons.event, isEnglish ? 'Events' : 'कार्यक्रम', () {
                                Navigator.push(context, MaterialPageRoute(builder: (_) => const EventsScreen()));
                              }),
                              _buildActionIcon(Icons.campaign, isEnglish ? 'Notices' : 'नोटिस', () {
                                Navigator.push(context, MaterialPageRoute(builder: (_) => const NoticesScreen()));
                              }),
                            ]);
                          } else if (role == 'member') {
                            // Member actions - Limited to max 9 items + More Services (total 10 items = exactly 2 rows)
                            actionIcons.addAll([
                              _buildActionIcon(Icons.people, isEnglish ? 'Members' : 'सदस्य सूची', () {
                                Navigator.push(context, MaterialPageRoute(builder: (_) => const MembersListScreen()));
                              }),
                              _buildActionIcon(Icons.account_balance, isEnglish ? 'Community' : 'समाज', () {
                                Navigator.push(context, MaterialPageRoute(builder: (_) => const CommunityScreen()));
                              }),
                              _buildActionIcon(Icons.event, isEnglish ? 'Events' : 'कार्यक्रम', () {
                                Navigator.push(context, MaterialPageRoute(builder: (_) => const EventsScreen()));
                              }),
                              _buildActionIcon(Icons.storefront, isEnglish ? 'Business' : 'व्यवसाय', () {
                                Navigator.push(context, MaterialPageRoute(builder: (_) => const ExploreScreen()));
                              }),
                              _buildActionIcon(Icons.report_problem, isEnglish ? 'Complaint' : 'शिकायत', () {
                                Navigator.push(context, MaterialPageRoute(builder: (_) => const ComplaintsScreen()));
                              }),
                              _buildActionIcon(Icons.campaign, isEnglish ? 'Notices' : 'नोटिस', () {
                                Navigator.push(context, MaterialPageRoute(builder: (_) => const NoticesScreen()));
                              }),
                              _buildActionIcon(Icons.shopping_bag, isEnglish ? 'Market' : 'बाजार', () {
                                Navigator.push(context, MaterialPageRoute(builder: (_) => const ExploreScreen()));
                              }),
                              _buildActionIcon(Icons.school, isEnglish ? 'Schemes' : 'योजनाएं', () {
                                Navigator.push(context, MaterialPageRoute(builder: (_) => const SchemesScreen()));
                              }),
                              _buildActionIcon(Icons.people_outline, isEnglish ? 'Profiles' : 'सभी प्रोफाइल', () {
                                Navigator.push(context, MaterialPageRoute(builder: (_) => const AllPeopleScreen()));
                              }),
                              _buildActionIcon(Icons.more_horiz, isEnglish ? 'More' : 'और सेवाएं', () {
                                _showMoreServicesSheet(context, user, isEnglish);
                              }),
                            ]);
                          } else if (role == 'admin' || role == 'superadmin') {
                            // Admin actions - Limited to max 9 items + More Services (total 10 items = exactly 2 rows)
                            actionIcons.addAll([
                              _buildActionIcon(Icons.people, isEnglish ? 'Members' : 'सदस्य सूची', () {
                                Navigator.push(context, MaterialPageRoute(builder: (_) => const MembersListScreen()));
                              }),
                              _buildActionIcon(Icons.how_to_reg, isEnglish ? 'Approvals' : 'सदस्यता अनुमोदन', () {
                                Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminApprovalsScreen()));
                              }),
                              _buildActionIcon(Icons.account_balance, isEnglish ? 'Community' : 'समाज', () {
                                Navigator.push(context, MaterialPageRoute(builder: (_) => const CommunityScreen()));
                              }),
                              _buildActionIcon(Icons.event, isEnglish ? 'Events' : 'कार्यक्रम', () {
                                Navigator.push(context, MaterialPageRoute(builder: (_) => const EventsScreen()));
                              }),
                              _buildActionIcon(Icons.storefront, isEnglish ? 'Business' : 'व्यवसाय', () {
                                Navigator.push(context, MaterialPageRoute(builder: (_) => const ExploreScreen()));
                              }),
                              _buildActionIcon(Icons.report_problem, isEnglish ? 'Complaint' : 'शिकायत', () {
                                Navigator.push(context, MaterialPageRoute(builder: (_) => const ComplaintsScreen()));
                              }),
                              _buildActionIcon(Icons.campaign, isEnglish ? 'Notices' : 'नोटिस', () {
                                Navigator.push(context, MaterialPageRoute(builder: (_) => const NoticesScreen()));
                              }),
                              _buildActionIcon(Icons.shopping_bag, isEnglish ? 'Market' : 'बाजार', () {
                                Navigator.push(context, MaterialPageRoute(builder: (_) => const ExploreScreen()));
                              }),
                              _buildActionIcon(Icons.school, isEnglish ? 'Schemes' : 'योजनाएं', () {
                                Navigator.push(context, MaterialPageRoute(builder: (_) => const SchemesScreen()));
                              }),
                              _buildActionIcon(Icons.more_horiz, isEnglish ? 'More' : 'और सेवाएं', () {
                                _showMoreServicesSheet(context, user, isEnglish);
                              }),
                            ]);
                          } else {
                            // Default registered but unverified user
                            actionIcons.addAll([
                              _buildActionIcon(Icons.event, isEnglish ? 'Events' : 'कार्यक्रम', () {
                                Navigator.push(context, MaterialPageRoute(builder: (_) => const EventsScreen()));
                              }),
                              _buildActionIcon(Icons.campaign, isEnglish ? 'Notices' : 'नोटिस', () {
                                Navigator.push(context, MaterialPageRoute(builder: (_) => const NoticesScreen()));
                              }),
                              _buildActionIcon(Icons.report_problem, isEnglish ? 'Complaint' : 'शिकायत', () {
                                Navigator.push(context, MaterialPageRoute(builder: (_) => const ComplaintsScreen()));
                              }),
                              _buildActionIcon(Icons.card_membership, isEnglish ? 'Apply Member' : 'सदस्यता आवेदन', () {
                                Navigator.push(context, MaterialPageRoute(builder: (_) => const ApplyMembershipScreen()));
                              }),
                              _buildActionIcon(Icons.more_horiz, isEnglish ? 'More' : 'और सेवाएं', () {
                                _showMoreServicesSheet(context, user, isEnglish);
                              }),
                            ]);
                          }

                          return GridView.count(
                            crossAxisCount: 5,
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            children: actionIcons,
                          );
                        }
                      ),
                    ),
                  ),

                  // 6. Community Updates (समाज अपडेट)
                  SliverToBoxAdapter(
                    child: _buildSectionHeader(
                      isEnglish ? 'Community Updates' : 'समाज अपडेट',
                      isEnglish ? 'View All Posts >' : 'सभी पोस्ट देखें >',
                      onTapAction: widget.onNavigateToNews,
                    ),
                  ),
                  SliverList(
                    delegate: SliverChildBuilderDelegate((context, index) {
                      final post = posts[index];
                      return _buildPostCard(post);
                    }, childCount: posts.length),
                  ),
                  const SliverToBoxAdapter(
                    child: SizedBox(height: 80),
                  ), // Bottom padding
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title, String actionLabel, {VoidCallback? onTapAction}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: ThemeConfig.textPrimary,
            ),
          ),
          InkWell(
            onTap: onTapAction,
            child: Text(
              actionLabel,
              style: const TextStyle(
                fontSize: 14,
                color: ThemeConfig.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNoticeCard(
    String title,
    String desc,
    IconData icon,
    Color color,
  ) {
    return Container(
      width: 240,
      margin: const EdgeInsets.only(right: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withOpacity(0.15)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                child: Icon(icon, color: Colors.white, size: 16),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                    color: ThemeConfig.textPrimary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Expanded(
            child: Text(
              desc,
              style: const TextStyle(
                fontSize: 12,
                color: ThemeConfig.textSecondary,
                height: 1.3,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                '15 जून 2026 | 11:00 AM',
                style: TextStyle(fontSize: 10, color: ThemeConfig.textHint),
              ),
              Icon(Icons.chevron_right, color: color, size: 18),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildActionIcon(IconData icon, String label, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: ThemeConfig.primaryLight.withOpacity(0.2),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: ThemeConfig.primary, size: 24),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              color: ThemeConfig.textPrimary,
            ),
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  void _showMoreServicesSheet(BuildContext context, dynamic user, bool isEnglish) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        final role = user?.role;
        final isAdmin = role == 'admin' || role == 'superadmin';
        final isMemberOrAdmin = role == 'member' || isAdmin;
        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.paddingOf(context).bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    isEnglish ? 'More Services' : 'और सेवाएं',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: ThemeConfig.textPrimary,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const Divider(color: ThemeConfig.divider),
              const SizedBox(height: 8),

              // Standard Services
              GridView.count(
                shrinkWrap: true,
                crossAxisCount: 4,
                mainAxisSpacing: 16,
                crossAxisSpacing: 16,
                physics: const NeverScrollableScrollPhysics(),
                children: [
                  _buildMoreServiceItem(context, Icons.favorite, isEnglish ? 'Marriage' : 'विवाह', () {
                    Navigator.pop(context);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(isEnglish ? 'Matrimony service will be available soon.' : 'वैवाहिक सेवा जल्द ही उपलब्ध होगी।'),
                      ),
                    );
                  }),
                  _buildMoreServiceItem(
                    context,
                    Icons.bloodtype,
                    isEnglish ? 'Blood' : 'रक्त दान',
                    () {
                      Navigator.pop(context);
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const BloodRequestsScreen()),
                      );
                    },
                  ),
                  _buildMoreServiceItem(
                    context,
                    Icons.account_balance_outlined,
                    isEnglish ? 'Temple' : 'मन्दिर/मठ',
                    () {
                      Navigator.pop(context);
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const TemplesScreen()),
                      );
                    },
                  ),
                  if (isAdmin)
                    _buildMoreServiceItem(
                      context,
                      Icons.add_business_outlined,
                      isEnglish ? 'Add Temple' : 'मन्दिर जोड़ें',
                      () async {
                        final navigator = Navigator.of(context);
                        navigator.pop();
                        final added = await navigator.push<bool>(
                          MaterialPageRoute(builder: (_) => const AddTempleScreen()),
                        );
                        if (added == true) {
                          navigator.push(
                            MaterialPageRoute(builder: (_) => const TemplesScreen()),
                          );
                        }
                      },
                    ),
                  _buildMoreServiceItem(context, Icons.work, isEnglish ? 'Jobs' : 'नौकरियाँ', () {
                    Navigator.pop(context);
                    Navigator.push(context, MaterialPageRoute(builder: (_) => const NoticesScreen(category: 'job', titleEn: 'Jobs', titleHi: 'नौकरियाँ')));
                  }),
                  
                  // Overflowed items moved here
                  if (isMemberOrAdmin) ...[
                    _buildMoreServiceItem(context, Icons.people_outline, isEnglish ? 'Profiles' : 'सभी प्रोफाइल', () {
                      Navigator.pop(context);
                      Navigator.push(context, MaterialPageRoute(builder: (_) => const AllPeopleScreen()));
                    }),
                    _buildMoreServiceItem(context, Icons.assignment_outlined, isEnglish ? 'Exam' : 'परीक्षा', () {
                      Navigator.pop(context);
                      Navigator.push(context, MaterialPageRoute(builder: (_) => const NoticesScreen(category: 'exam', titleEn: 'Exam', titleHi: 'परीक्षा')));
                    }),
                    _buildMoreServiceItem(context, Icons.emoji_events_outlined, isEnglish ? 'Result' : 'परिणाम', () {
                      Navigator.pop(context);
                      Navigator.push(context, MaterialPageRoute(builder: (_) => const NoticesScreen(category: 'exam', titleEn: 'Exam results', titleHi: 'परीक्षा परिणाम')));
                    }),
                  ],
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildMoreServiceItem(
    BuildContext context,
    IconData icon,
    String label,
    VoidCallback onTap,
  ) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: ThemeConfig.primary, size: 28),
          const SizedBox(height: 8),
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              color: ThemeConfig.textPrimary,
              fontWeight: FontWeight.w500,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildPostCard(PostModel post) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.transparent,
        border: Border(
          bottom: BorderSide(
            color: ThemeConfig.divider,
            width: 0.8,
          ),
        ),
      ),
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (post.isPinned) ...[
              Row(
                children: [
                  const Icon(Icons.push_pin, color: Colors.orange, size: 14),
                  const SizedBox(width: 4),
                  Text(
                    'पिन की गई पोस्ट',
                    style: TextStyle(
                      color: Colors.orange.shade800,
                      fontWeight: FontWeight.bold,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
            ],
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: ThemeConfig.border,
                  backgroundImage: post.authorPhoto != null
                      ? NetworkImage(post.authorPhoto!)
                      : null,
                  child: post.authorPhoto == null
                      ? const Icon(Icons.person, color: Colors.white)
                      : null,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            post.authorName ?? 'अज्ञात',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: ThemeConfig.success.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: const Text(
                              'सदस्य',
                              style: TextStyle(
                                color: ThemeConfig.success,
                                fontSize: 10,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const Text(
                        '2 घंटे पहले',
                        style: TextStyle(
                          color: ThemeConfig.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.more_vert, color: ThemeConfig.textSecondary),
              ],
            ),
            const SizedBox(height: 12),
            if (post.textContent != null && post.textContent!.isNotEmpty) ...[
              Builder(
                builder: (context) {
                  final text = post.textContent!;
                  final parts = text.split('\n\n').where((p) => p.trim().isNotEmpty).toList();
                  if (parts.length > 1 && post.textContent!.contains('\n\n')) {
                    final title = parts[0];
                    final body = parts.sublist(1).join('\n\n');
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: ThemeConfig.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 8),
                        PostContentView(
                          text: body,
                          style: const TextStyle(
                            fontSize: 14,
                            color: ThemeConfig.textSecondary,
                            height: 1.45,
                          ),
                        ),
                      ],
                    );
                  } else {
                    return PostContentView(
                      text: text,
                      style: const TextStyle(
                        fontSize: 14,
                        color: ThemeConfig.textPrimary,
                        height: 1.45,
                      ),
                    );
                  }
                },
              ),
              const SizedBox(height: 12),
            ],
            if (post.youtubeUrl != null && post.youtubeUrl!.isNotEmpty) ...[
              const SizedBox(height: 12),
              InlineYoutubePlayer(videoUrl: post.youtubeUrl!),
            ],
            if (post.mediaUrl != null && post.mediaUrl!.isNotEmpty) ...[
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.network(
                  post.mediaUrl!,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => const PostImageFallback(),
                ),
              ),
            ],
            if (post.postType == 'poll') ...[
              const SizedBox(height: 12),
              PollView(post: post),
            ],
            Builder(
              builder: (context) {
                final hasLocation = post.locationName != null && post.locationName!.isNotEmpty;
                final text = post.textContent ?? '';
                final hashtagRegex = RegExp(r'#\w+');
                final hashtags = hashtagRegex.allMatches(text).map((m) => m.group(0)!).toList();
                
                if (!hasLocation && hashtags.isEmpty) return const SizedBox.shrink();
                
                return Padding(
                  padding: const EdgeInsets.only(top: 12.0),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (hasLocation)
                        InkWell(
                          onTap: () => openPostLocation(context, post),
                          borderRadius: BorderRadius.circular(16),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            decoration: BoxDecoration(
                              color: Colors.orange.shade50.withOpacity(0.4),
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.location_on_outlined, color: Colors.brown, size: 14),
                                const SizedBox(width: 4),
                                Text(
                                  post.locationName!,
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: Colors.brown.shade800,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ...hashtags.map((tag) {
                        return Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color: Colors.orange.shade50.withOpacity(0.4),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Text(
                            tag,
                            style: TextStyle(
                              fontSize: 11,
                              color: Colors.brown.shade800,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        );
                      }),
                    ],
                  ),
                );
              }
            ),
            const SizedBox(height: 16),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    SizedBox(
                      width: 28,
                      height: 18,
                      child: Stack(
                        children: [
                          Positioned(
                            left: 0,
                            child: Container(
                              padding: const EdgeInsets.all(1),
                              decoration: const BoxDecoration(
                                color: Colors.white,
                                shape: BoxShape.circle,
                              ),
                              child: const CircleAvatar(
                                radius: 7,
                                backgroundColor: Colors.blue,
                                child: Icon(
                                  Icons.thumb_up,
                                  size: 7,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                          Positioned(
                            left: 9,
                            child: Container(
                              padding: const EdgeInsets.all(1),
                              decoration: const BoxDecoration(
                                color: Colors.white,
                                shape: BoxShape.circle,
                              ),
                              child: const CircleAvatar(
                                radius: 7,
                                backgroundColor: Colors.red,
                                child: Icon(
                                  Icons.favorite,
                                  size: 7,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '${post.likesCount}',
                      style: const TextStyle(
                        color: ThemeConfig.textSecondary,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                Text(
                  '${post.commentsCount} टिप्पणियाँ',
                  style: const TextStyle(
                    color: ThemeConfig.textSecondary,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                TextButton.icon(
                  onPressed: _pendingLikes.contains(post.id)
                      ? null
                      : () => _toggleLike(post.id),
                  icon: Icon(
                    post.isLiked ? Icons.thumb_up : Icons.thumb_up_outlined,
                    color: post.isLiked ? ThemeConfig.primary : ThemeConfig.textSecondary,
                    size: 18,
                  ),
                  label: Text(
                    'लाइक',
                    style: TextStyle(
                      color: post.isLiked ? ThemeConfig.primary : ThemeConfig.textSecondary,
                      fontSize: 11,
                      fontWeight: post.isLiked ? FontWeight.bold : FontWeight.normal,
                    ),
                  ),
                ),
                TextButton.icon(
                  onPressed: () => _showCommentsSheet(post),
                  icon: const Icon(
                    Icons.chat_bubble_outline,
                    color: ThemeConfig.textSecondary,
                    size: 18,
                  ),
                  label: const Text(
                    'टिप्पणी',
                    style: TextStyle(
                      color: ThemeConfig.textSecondary,
                      fontSize: 11,
                    ),
                  ),
                ),
                TextButton.icon(
                  onPressed: () => _sharePost(post.id),
                  icon: const Icon(
                    Icons.share_outlined,
                    color: ThemeConfig.textSecondary,
                    size: 18,
                  ),
                  label: const Text(
                    'शेयर',
                    style: TextStyle(
                      color: ThemeConfig.textSecondary,
                      fontSize: 11,
                    ),
                  ),
                ),
                TextButton.icon(
                  onPressed: () {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('पोस्ट सेव की गई।'),
                        duration: Duration(seconds: 1),
                      ),
                    );
                  },
                  icon: const Icon(
                    Icons.bookmark_border,
                    color: ThemeConfig.textSecondary,
                    size: 18,
                  ),
                  label: const Text(
                    'सेव करें',
                    style: TextStyle(
                      color: ThemeConfig.textSecondary,
                      fontSize: 11,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
  }

  final Set<int> _pendingLikes = {};

  void _toggleLike(int postId) async {
    if (_pendingLikes.contains(postId)) return;
    final homeProvider = context.read<HomeProvider>();
    final newsProvider = context.read<NewsProvider>();
    final index = homeProvider.posts.indexWhere((p) => p.id == postId);
    if (index == -1) return;

    final post = homeProvider.posts[index];
    final originalIsLiked = post.isLiked;
    final originalLikesCount = post.likesCount;

    final communityKey = NewsProvider.communityPostsKey(post.communityId);
    setState(() => _pendingLikes.add(postId));

    // Optimistically update locally
    final updatedIsLiked = !post.isLiked;
    final updatedLikesCount = post.likesCount + (updatedIsLiked ? 1 : -1);
    homeProvider.toggleLikeLocally(postId, isLiked: updatedIsLiked, likesCount: updatedLikesCount);

    try {
      final dio = ApiClient().dio;
      final response = await dio.post('/api/v1/posts/$postId/like');
      if (response.statusCode != 200 || response.data == null) {
        throw const FormatException('Invalid like response');
      }
      final newLikesCount = int.tryParse(response.data['likes_count'].toString());
      final action = response.data['action'];
      if (newLikesCount == null || newLikesCount < 0 ||
          (action != 'liked' && action != 'unliked')) {
        throw const FormatException('Invalid like response');
      }
      homeProvider.toggleLikeLocally(
        postId,
        isLiked: action == 'liked',
        likesCount: newLikesCount,
      );
      newsProvider.cacheCommunityLike(
        communityKey,
        post.id,
        post.communityId,
        isLiked: action == 'liked',
        likesCount: newLikesCount,
      );
      newsProvider.toggleLikeLocally(
        postId,
        isLiked: action == 'liked',
        likesCount: newLikesCount,
      );
    } catch (_) {
      homeProvider.toggleLikeLocally(
        postId,
        isLiked: originalIsLiked,
        likesCount: originalLikesCount,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('पोस्ट की पसंद बदलने में विफल। फिर से कोशिश करें।'),
          backgroundColor: ThemeConfig.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _pendingLikes.remove(postId));
    }
  }

  Future<void> _sharePost(int postId) async {
    final link = 'maruprajapat://posts/$postId';
    try {
      await Clipboard.setData(ClipboardData(text: link));
    } on PlatformException {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('शेयर लिंक कॉपी नहीं हो सका।'),
          backgroundColor: ThemeConfig.error,
        ),
      );
      return;
    }

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('शेयर लिंक कॉपी कर लिया गया है! इसे शेयर करें।'),
        backgroundColor: ThemeConfig.success,
      ),
    );
  }

  void _showCommentsSheet(PostModel post) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom,
          ),
          child: CommentsSheetContent(post: post),
        );
      },
    );
  }
}
