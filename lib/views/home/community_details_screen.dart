import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart' show FirebaseAuth;
import 'package:flutter/material.dart';
import 'community_category.dart';
import '../news/post_deletion.dart';
import '../news/post_pin.dart';
import '../news/poll_validation.dart';
import 'community_validation.dart';
import 'event_list_widget.dart';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/home_provider.dart';
import '../../providers/news_provider.dart';
import '../news/news_screen.dart';
import '../widgets/inline_youtube_player.dart';
import '../widgets/poll_view.dart';
import '../../config/theme_config.dart';
import '../../services/api_client.dart';
import '../../services/api_error.dart';
import '../../models/post_model.dart';
import '../news/create_post_screen.dart';
import '../widgets/post_author_avatar.dart';
import '../widgets/post_content_view.dart';
import '../widgets/post_location_link.dart';
import '../widgets/post_image_fallback.dart';
import 'photo_url.dart';
import 'community_members_screen.dart';
import 'create_event_screen.dart';

class CommunityDetailsScreen extends StatelessWidget {
  final int communityId;
  const CommunityDetailsScreen({super.key, required this.communityId});

  @override
  Widget build(BuildContext context) {
    final uid = context.select<AuthProvider, String?>((auth) => auth.firebaseUser?.uid);
    return _CommunityDetails(
      key: ValueKey((communityId, uid)),
      communityId: communityId,
      viewerUid: uid,
    );
  }
}

class _CommunityDetails extends StatefulWidget {
  final int communityId;
  final String? viewerUid;

  const _CommunityDetails({
    super.key,
    required this.communityId,
    required this.viewerUid,
  });

  @override
  State<_CommunityDetails> createState() => _CommunityDetailsScreenState();
}

class _CommunityDetailsScreenState extends State<_CommunityDetails> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  dynamic _community;
  List<PostModel> _posts = [];
  int _postsVersion = 0;
  
  bool _isLoadingDetails = true;
  Object? _detailsError;
  int _detailsRequestId = 0;
  String? _detailsUid;

  bool _ownsDetails(String uid) =>
      mounted && uid == _detailsUid && uid == FirebaseAuth.instance.currentUser?.uid;
  bool _isLoadingPosts = true;
  int _eventsReloadKey = 0;
  bool _postsLoadFailed = false;
  String? _postsFailureReason;
  int _postsRequestId = 0;
  bool _isJoining = false;
  bool _isLeaving = false;
  final Set<int> _pendingPostMenuUpdates = {};

  bool get _currentViewer => widget.viewerUid == FirebaseAuth.instance.currentUser?.uid;
  String? get _cacheKey =>
      _currentViewer ? NewsProvider.communityPostsKey(widget.communityId) : null;
  String? _postsOwnerKey;

  Future<void> _loadCachedPosts() async {
    final key = _cacheKey;
    if (key == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonStr = prefs.getString(key);
      if (jsonStr != null && mounted && key == _cacheKey) {
        final List decoded = json.decode(jsonStr);
        final newsProvider = context.read<NewsProvider>();
        setState(() {
          _postsOwnerKey = key;
          _posts = decoded
              .map((e) => PostModel.fromJson(e))
              .where((p) => !newsProvider.isBlocked(p.authorId))
              .toList();
        });
      }
    } catch (e) {
      debugPrint('Error loading cached community posts: $e');
    }
  }

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this); // Posts, Events, Gallery
    _fetchDetails();
    _loadCachedPosts().then((_) => _fetchPosts());
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _fetchDetails() async {
    if (!mounted) return;
    final uid = widget.viewerUid;
    final requestId = ++_detailsRequestId;
    bool isCurrent() => mounted && requestId == _detailsRequestId &&
        uid == FirebaseAuth.instance.currentUser?.uid;
    setState(() {
      _isLoadingDetails = true;
      _detailsError = null;
    });
    try {
      final response = await ApiClient().dio.get(
        '/api/v1/communities/${widget.communityId}',
        options: ApiClient.forViewer(uid),
      );
      if (!isCurrent()) return;
      if (response.data == null) {
        throw StateError('Missing community details');
      }
      setState(() {
        _detailsUid = uid;
        _community = response.data;
      });
    } catch (error) {
      if (isCurrent()) {
        setState(() => _detailsError = error);
      }
    } finally {
      if (mounted && requestId == _detailsRequestId) {
        setState(() => _isLoadingDetails = false);
      }
    }
  }

  Future<void> _fetchPosts() async {
    if (!mounted || !_currentViewer) return;
    final key = _cacheKey;
    final requestId = ++_postsRequestId;
    setState(() {
      _isLoadingPosts = true;
      _postsLoadFailed = false;
      _postsFailureReason = null;
    });
    try {
      final version = context.read<NewsProvider>().publicationVersion;
      final response = await ApiClient().dio.get(
        '/api/v1/communities/${widget.communityId}/posts',
        options: ApiClient.forViewer(widget.viewerUid),
      );
      if (!mounted || !_currentViewer || requestId != _postsRequestId || key != _cacheKey) return;
      final newsProvider = context.read<NewsProvider>();
      final posts = (response.data['items'] as List)
          .map((item) => PostModel.fromJson(item))
          .where((p) => !newsProvider.isBlocked(p.authorId))
          .toList();
      setState(() {
        _postsOwnerKey = key;
        _posts = posts;
        _postsVersion = version;
      });

      if (key == null) return;
      try {
        final prefs = await SharedPreferences.getInstance();
        if (!mounted || requestId != _postsRequestId || key != _cacheKey) return;
        final jsonStr = json.encode(posts
            .where((post) => !newsProvider.isDeleted(post.id))
            .map((post) => post.toJson())
            .toList());
        await prefs.setString(key, jsonStr);
      } catch (e) {
        debugPrint('Error caching community posts: $e');
      }
    } catch (error) {
      if (mounted && _currentViewer && key == _cacheKey && requestId == _postsRequestId) {
        setState(() {
          _postsLoadFailed = true;
          _postsFailureReason = apiFailureText(context, error);
        });
      }
    } finally {
      if (mounted && requestId == _postsRequestId) {
        setState(() => _isLoadingPosts = false);
      }
    }
  }

  Future<void> _joinCommunity() async {
    final uid = _detailsUid;
    if (uid == null || !_ownsDetails(uid) || _isJoining) return;

    setState(() => _isJoining = true);
    try {
      final response = await ApiClient().dio.post(
        '/api/v1/communities/${widget.communityId}/join',
        options: ApiClient.forUser(uid),
      );
      if (!_ownsDetails(uid)) return;
      if (response.data?['success'] != true) {
        throw StateError('Community join request failed');
      }

      final isEnglish = Localizations.localeOf(context).languageCode == 'en';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(isEnglish
              ? 'Membership request processed.'
              : 'सदस्यता अनुरोध पर कार्रवाई हुई।'),
        ),
      );
      await _fetchDetails();
    } catch (error) {
      if (!_ownsDetails(uid)) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(apiErrorMessage(context, error))),
      );
    } finally {
      if (mounted) setState(() => _isJoining = false);
    }
  }

  Future<void> _leaveCommunity(bool isPending) async {
    final uid = _detailsUid;
    if (uid == null || !_ownsDetails(uid) || _isLeaving) return;
    final isEnglish = Localizations.localeOf(context).languageCode == 'en';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        title: Text(isPending
            ? (isEnglish ? 'Cancel request?' : 'अनुरोध रद्द करें?')
            : (isEnglish ? 'Leave community?' : 'समुदाय छोड़ें?')),
        content: Text(isPending
            ? (isEnglish
                ? 'Your membership request will be cancelled.'
                : 'आपका सदस्यता अनुरोध रद्द हो जाएगा।')
            : (isEnglish
                ? 'You will no longer be a member of this community.'
                : 'आप इस समुदाय के सदस्य नहीं रहेंगे।')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(isEnglish ? 'No' : 'नहीं'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(
              isEnglish ? 'Yes' : 'हाँ',
              style: const TextStyle(color: Colors.red),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !_ownsDetails(uid) || _isLeaving) return;

    setState(() => _isLeaving = true);
    try {
      final response = await ApiClient().dio.post(
        '/api/v1/communities/${widget.communityId}/leave',
        options: ApiClient.forUser(uid),
      );
      if (!_ownsDetails(uid)) return;
      if (response.data?['success'] != true) {
        throw StateError('Community leave request failed');
      }
      final message = response.data?['message'];
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message is String && message.isNotEmpty
              ? message
              : (isEnglish ? 'You left the community.' : 'आपने समुदाय छोड़ दिया है।')),
        ),
      );
      await _fetchDetails();
    } catch (error) {
      if (!_ownsDetails(uid)) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(apiErrorMessage(context, error))),
      );
    } finally {
      if (mounted) setState(() => _isLeaving = false);
    }
  }

  Future<void> _archiveCommunity() async {
    final uid = _detailsUid;
    if (_isLeaving || uid == null || !_ownsDetails(uid)) return;
    final isEnglish = Localizations.localeOf(context).languageCode == 'en';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        title: Text(isEnglish ? 'Archive community?' : 'समुदाय आर्काइव करें?'),
        content: Text(isEnglish
            ? 'This community will be hidden from all lists and members.'
            : 'यह समुदाय सभी सूचियों और सदस्यों से छिप जाएगा।'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(isEnglish ? 'No' : 'नहीं'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(
              isEnglish ? 'Archive' : 'आर्काइव करें',
              style: const TextStyle(color: Colors.red),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !_ownsDetails(uid) || _isLeaving) return;

    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    setState(() => _isLeaving = true);
    try {
      final response = await ApiClient().dio.patch(
        '/api/v1/communities/${widget.communityId}/archive',
        options: ApiClient.forUser(uid),
      );
      if (!_ownsDetails(uid)) return;
      if (response.data?['is_archived'] != true) {
        throw StateError('Community archive request failed');
      }
      messenger.showSnackBar(
        SnackBar(
          content: Text(isEnglish ? 'Community archived.' : 'समुदाय आर्काइव कर दिया गया।'),
        ),
      );
      navigator.pop(true);
    } catch (error) {
      if (!_ownsDetails(uid)) return;
      messenger.showSnackBar(
        SnackBar(content: Text(apiErrorMessage(context, error))),
      );
    } finally {
      if (mounted) setState(() => _isLeaving = false);
    }
  }

  Future<void> _unarchiveCommunity() async {
    final uid = _detailsUid;
    if (_isLeaving || uid == null || !_ownsDetails(uid)) return;
    final isEnglish = Localizations.localeOf(context).languageCode == 'en';
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _isLeaving = true);
    try {
      final response = await ApiClient().dio.patch(
        '/api/v1/communities/${widget.communityId}/unarchive',
        options: ApiClient.forUser(uid),
      );
      if (!_ownsDetails(uid)) return;
      if (response.data?['is_archived'] != false) {
        throw StateError('Community unarchive request failed');
      }
      messenger.showSnackBar(
        SnackBar(
          content: Text(isEnglish ? 'Community restored.' : 'समुदाय फिर से सक्रिय कर दिया गया।'),
        ),
      );
      await _fetchDetails();
    } catch (error) {
      if (!_ownsDetails(uid)) return;
      messenger.showSnackBar(
        SnackBar(content: Text(apiErrorMessage(context, error))),
      );
    } finally {
      if (mounted) setState(() => _isLeaving = false);
    }
  }

  String? _detailsErrorMessage(bool isEnglish) {
    final error = _detailsError;
    if (error == null) return null;
    if (error is DioException) {
      switch (error.type) {
        case DioExceptionType.connectionError:
        case DioExceptionType.connectionTimeout:
        case DioExceptionType.sendTimeout:
        case DioExceptionType.receiveTimeout:
          return isEnglish
              ? 'Check your internet connection and try again.'
              : 'अपना इंटरनेट कनेक्शन जांचें और फिर से कोशिश करें।';
        default:
          break;
      }
    }
    return apiServerErrorText(error) ??
        (isEnglish ? 'Failed to load details' : 'विवरण लोड करने में विफल');
  }

  @override
  Widget build(BuildContext context) {
    final isEnglish = Localizations.localeOf(context).languageCode == 'en';
    final detailsErrorMessage = _detailsErrorMessage(isEnglish);
    if (_isLoadingDetails && _community == null) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    final scaler = MediaQuery.textScalerOf(context);
    final labelHeight = scaler.scale(14) * 1.6 + 16;
    final tabHeight = labelHeight < 48 ? 48.0 : labelHeight;
    double toolbarHeight(double fontSize) {
      final height = scaler.scale(fontSize) * 1.5 + 24;
      return height < kToolbarHeight ? kToolbarHeight : height;
    }

    if (_community == null) {
      final title = isEnglish ? 'Community' : 'समुदाय';
      return Scaffold(
        appBar: AppBar(
          toolbarHeight: toolbarHeight(22),
          title: _headerLabel(title),
        ),
        body: Center(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(detailsErrorMessage ?? (isEnglish
                    ? 'Failed to load details'
                    : 'विवरण लोड करने में विफल')),
                TextButton(
                  onPressed: _fetchDetails,
                  child: Text(isEnglish ? 'Retry' : 'फिर से कोशिश करें'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final int membersCount = _community['members_count'] ?? 0;
    final int postsCount = _community['posts_count'] ?? 0;
    final String? roleInCommunity = _community['role_in_community'] as String?;
    final String roleStr = (roleInCommunity ?? '').toLowerCase();
    final isApproved = _community['is_approved'] as bool;
    final isMember = roleInCommunity != null && roleStr != 'pending';
    final isPending = roleStr == 'pending';
    final isCommunityAdmin = roleStr == 'admin' || roleStr == 'manager';
    final news = context.watch<NewsProvider>();
    final visiblePosts = _posts
        .where((post) => !post.isDraft ||
            !news.publishedSince(post.id, _postsVersion))
        .where((post) => !news.isDeleted(post.id) && !news.isBlocked(post.authorId))
        .toList(growable: false);
    final currentUser = context.read<AuthProvider>().currentUserModel;
    final isArchived = _community['is_archived'] == true;
    final isGlobalAdmin = currentUser != null &&
        (currentUser.role == 'admin' || currentUser.role == 'superadmin');
    final canArchive = !isArchived &&
        currentUser != null &&
        (currentUser.id == _community['creator_id'] || isGlobalAdmin);
    // Non-admin creators get 404 on archived communities, so only global admins reach this.
    final canUnarchive = isArchived && isGlobalAdmin;

    final createdAt = _community['created_at'];
    final created = createdAt is String
        ? DateTime.tryParse(createdAt)?.toLocal()
        : null;
    final now = DateTime.now();
    var age = '—';
    if (created != null && !created.isAfter(now)) {
      final anniversary = DateTime(now.year, created.month, created.day);
      final years = now.year - created.year - (now.isBefore(anniversary) ? 1 : 0);
      final count = years == 0 ? '<1' : '$years';
      final unit = isEnglish ? (years <= 1 ? 'Yr' : 'Yrs') : 'साल';
      age = '$count $unit';
    }

    final String name = _community['name'] ?? '';
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        toolbarHeight: toolbarHeight(16),
        title: LayoutBuilder(
          builder: (context, constraints) => Row(
            children: [
              Expanded(
                child: _headerLabel(
                  name,
                  style: const TextStyle(
                    color: ThemeConfig.textPrimary,
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
              ),
              if (roleInCommunity != null) ...[
                const SizedBox(width: 8),
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: constraints.maxWidth * 0.45),
                  child: _buildRoleBadge(roleInCommunity, isEnglish),
                ),
              ],
            ],
          ),
        ),
        backgroundColor: Colors.white,
        elevation: 0.5,
        leading: IconButton(
          tooltip: isEnglish ? 'Back' : 'वापस जाएँ',
          icon: const Icon(Icons.arrow_back, color: ThemeConfig.textPrimary),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          if (roleInCommunity != null || canArchive || canUnarchive)
            PopupMenuButton<String>(
              enabled: !_isLeaving,
              icon: _isLeaving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.more_vert, color: ThemeConfig.textPrimary),
              onSelected: (value) {
                if (value == 'leave') _leaveCommunity(isPending);
                if (value == 'archive') _archiveCommunity();
                if (value == 'unarchive') _unarchiveCommunity();
              },
              itemBuilder: (context) => [
                if (canUnarchive)
                  PopupMenuItem(
                    value: 'unarchive',
                    child: Text(
                      isEnglish ? 'Unarchive Community' : 'समुदाय पुनः सक्रिय करें',
                    ),
                  ),
                if (canArchive)
                  PopupMenuItem(
                    value: 'archive',
                    child: Text(
                      isEnglish ? 'Archive Community' : 'समुदाय आर्काइव करें',
                      style: const TextStyle(color: Colors.red),
                    ),
                  ),
                if (roleInCommunity != null)
                  PopupMenuItem(
                  value: 'leave',
                  child: Text(
                    isPending
                        ? (isEnglish ? 'Cancel Request' : 'अनुरोध रद्द करें')
                        : (isEnglish ? 'Leave Community' : 'समुदाय छोड़ें'),
                    style: const TextStyle(color: Colors.red),
                  ),
                ),
              ],
            ),
          const SizedBox(width: 12),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          await _fetchDetails();
          await _fetchPosts();
        },
        child: NestedScrollView(
          headerSliverBuilder: (context, innerBoxIsScrolled) {
            return [
              if (detailsErrorMessage != null)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(detailsErrorMessage),
                        TextButton(
                          onPressed: _fetchDetails,
                          child: Text(isEnglish ? 'Retry' : 'फिर से कोशिश करें'),
                        ),
                      ],
                    ),
                  ),
                ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildCommunityLogo(),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _community['name'] ?? '',
                                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: ThemeConfig.textPrimary),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  communityCategoryLabel(_community['category'] ?? '', isEnglish),
                                  style: const TextStyle(fontSize: 13, color: ThemeConfig.primary, fontWeight: FontWeight.bold),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  _community['description'] ?? '',
                                  style: const TextStyle(fontSize: 13, color: ThemeConfig.textSecondary, height: 1.45),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),

                      Container(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        decoration: BoxDecoration(
                          color: ThemeConfig.background,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: ThemeConfig.border),
                        ),
                        width: double.infinity,
                        child: Wrap(
                          alignment: WrapAlignment.spaceAround,
                          spacing: 8,
                          runSpacing: 12,
                          children: [
                            _buildStatItem('$membersCount', isEnglish ? 'Members' : 'सदस्य'),
                            _buildStatItem('$postsCount', isEnglish ? 'Posts' : 'पोस्ट'),
                            _buildStatItem(age, isEnglish ? 'Old' : 'पुराना'),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),

                      // Action Buttons Grid (Visible to members only, or Join button if guest)
                      if (!isMember)
                        ElevatedButton(
                          onPressed: _isJoining || !isApproved || isPending ? null : _joinCommunity,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: ThemeConfig.primary,
                            minimumSize: const Size.fromHeight(48),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          child: _isJoining
                              ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                              : Text(
                                  isPending
                                      ? (isEnglish ? 'Awaiting Member Approval' : 'सदस्यता स्वीकृति का इंतजार है')
                                      : (isApproved 
                                          ? (isEnglish ? 'Join Community' : 'समुदाय जॉइन करें')
                                          : (isEnglish ? 'Awaiting Approval' : 'स्वीकृति का इंतजार है')),
                                  style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white),
                                ),
                        )
                      else
                        _buildActionGrid([
                            _buildActionItem(
                              Icons.person_add_outlined,
                              isCommunityAdmin
                                  ? (isEnglish ? 'Members/Reqs' : 'सदस्य/अनुरोध')
                                  : (isEnglish ? 'Add Member' : 'सदस्य जोड़ें'),
                              () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (context) => CommunityMembersScreen(
                                      communityId: widget.communityId,
                                      isSelectionMode: true,
                                      isCommunityAdmin: isCommunityAdmin,
                                      myRole: roleStr,
                                      creatorId: _community['creator_id'] as int?,
                                    ),
                                  ),
                                ).then((_) => _fetchDetails());
                              },
                            ),
                            _buildActionItem(
                              Icons.edit_note_outlined,
                              isEnglish ? 'Post' : 'पोस्ट करें',
                              () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (context) => CreatePostScreen(
                                      communityId: widget.communityId,
                                    ),
                                  ),
                                ).then((_) {
                                  _fetchDetails();
                                  _fetchPosts();
                                });
                              },
                            ),
                            _buildActionItem(
                              Icons.calendar_today_outlined,
                              isEnglish ? 'Event' : 'कार्यक्रम बनाएं',
                              () {
                                if (!isCommunityAdmin) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        isEnglish
                                            ? 'Only admins can create events.'
                                            : 'केवल एडमिन कार्यक्रम बना सकते हैं।',
                                      ),
                                    ),
                                  );
                                  return;
                                }
                                Navigator.push<bool>(
                                  context,
                                  MaterialPageRoute(
                                    builder: (context) => CreateEventScreen(
                                      communityId: widget.communityId,
                                    ),
                                  ),
                                ).then((created) {
                                  if (!mounted || created != true) return;
                                  setState(() => _eventsReloadKey++);
                                  _fetchDetails();
                                  _fetchPosts();
                                });
                              },
                            ),
                            _buildActionItem(
                              Icons.settings_outlined,
                              isEnglish ? 'Settings' : 'सेटिंग्स',
                              () {
                                if (isCommunityAdmin) {
                                  _showCommunitySettingsBottomSheet(isEnglish);
                                } else {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        isEnglish
                                            ? 'Only admins can access settings.'
                                            : 'केवल एडमिन ही सेटिंग्स देख सकते हैं।',
                                      ),
                                    ),
                                  );
                                }
                              },
                            ),
                        ]),
                    ],
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: const Divider(height: 1, color: ThemeConfig.border),
              ),
              SliverPersistentHeader(
                pinned: true,
                delegate: _SliverAppBarDelegate(
                  TabBar(
                    isScrollable: true,
                    tabAlignment: TabAlignment.center,
                    controller: _tabController,
                    labelColor: ThemeConfig.primary,
                    unselectedLabelColor: ThemeConfig.textSecondary,
                    indicatorColor: ThemeConfig.primary,
                    indicatorWeight: 2.5,
                    tabs: [
                      Tab(height: tabHeight, text: isEnglish ? 'All Posts' : 'सभी पोस्ट'),
                      Tab(height: tabHeight, text: isEnglish ? 'Events' : 'कार्यक्रम'),
                      Tab(height: tabHeight, text: isEnglish ? 'Gallery' : 'गैलरी'),
                    ],
                  ),
                ),
              ),
            ];
          },
          body: TabBarView(
            controller: _tabController,
            children: [
              _buildPostsList(isEnglish, visiblePosts),
              EventListWidget(
                key: ValueKey(_eventsReloadKey),
                onEventCreated: _fetchPosts,
                communityId: widget.communityId,
                canCreate: roleStr == 'admin' || roleStr == 'manager' || roleStr == 'member',
              ),
              _buildGalleryTab(isEnglish, visiblePosts),
            ],
          ),
        ),
      ),
    );
  }


  Widget _buildStatItem(String val, String label) {
    return Column(
      children: [
        Text(
          val,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: ThemeConfig.textPrimary),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: const TextStyle(fontSize: 11, color: ThemeConfig.textSecondary),
        ),
      ],
    );
  }

  Widget _buildActionGrid(List<Widget> actions) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final minWidth = MediaQuery.textScalerOf(context).scale(10) * 8;
        final width = constraints.maxWidth;
        const gap = 10.0;
        final columns = width >= 4 * minWidth + 3 * gap
            ? 4
            : width >= 2 * minWidth + gap
                ? 2
                : 1;
        final tileWidth = (width - (columns - 1) * gap) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final action in actions)
              SizedBox(width: tileWidth, child: action),
          ],
        );
      },
    );
  }

  Widget _buildActionItem(IconData icon, String label, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: ThemeConfig.border),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: ThemeConfig.primary, size: 24),
            const SizedBox(height: 6),
            Text(
              label,
              style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: ThemeConfig.textPrimary),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPostsList(bool isEnglish, List<PostModel> posts) {
    if (_isLoadingPosts && posts.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (posts.isEmpty && _postsLoadFailed) {
      return Center(child: _buildPostsRetry(isEnglish));
    }
    if (posts.isEmpty) {
      return SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: Container(
          height: 300,
          alignment: Alignment.center,
          child: Padding(
            padding: const EdgeInsets.all(20.0),
            child: Text(
              isEnglish ? 'No posts inside this community yet.' : 'इस समुदाय में अभी कोई पोस्ट नहीं है।',
              style: const TextStyle(color: ThemeConfig.textSecondary, fontSize: 13),
            ),
          ),
        ),
      );
    }

    final retryOffset = _postsLoadFailed ? 1 : 0;
    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      itemCount: posts.length + retryOffset,
      itemBuilder: (context, index) {
        if (_postsLoadFailed && index == 0) {
          return _buildPostsRetry(isEnglish);
        }
        return _buildPostCard(posts[index - retryOffset], isEnglish);
      },
    );
  }

  Widget _buildPostsRetry(bool isEnglish) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(_postsFailureReason ?? (isEnglish
            ? 'Could not load community posts.'
            : 'समुदाय की पोस्ट लोड नहीं हो सकीं।')),
        TextButton(
          onPressed: _fetchPosts,
          child: Text(isEnglish ? 'Retry' : 'फिर कोशिश करें'),
        ),
      ],
    );
  }

  Widget _buildPostCard(PostModel post, bool isEnglish) {
    final currentUserId = context.read<AuthProvider>().currentUserModel?.id;
    final isAuthor = post.authorId == currentUserId;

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
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
            if (post.isPinned) ...[
              Row(
                children: [
                  const Icon(Icons.push_pin, color: Colors.orange, size: 14),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      isEnglish ? 'Pinned post' : 'पिन की गई पोस्ट',
                      style: TextStyle(
                        color: Colors.orange.shade800,
                        fontWeight: FontWeight.bold,
                        fontSize: 11,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
            ],

            // Author Info Header
            Row(
              children: [
                PostAuthorAvatar(post.authorPhoto),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            post.authorName ?? (isEnglish ? 'Unknown' : 'अज्ञात'),
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                            ),
                          ),
                          if (post.communityName != null && post.communityName!.isNotEmpty)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: ThemeConfig.primary.withOpacity(0.1),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                post.communityName!,
                                style: const TextStyle(
                                  color: ThemeConfig.primary,
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                        ],
                      ),
                      Text(
                        post.isDraft
                            ? (isEnglish ? 'Draft' : 'ड्राफ्ट मोड')
                            : (isEnglish ? 'Recently' : 'हाल ही में'),
                        style: const TextStyle(
                          color: ThemeConfig.textHint,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),

                // Author/Admin options popup menu
                Builder(
                  builder: (context) {
                    final isAdmin =
                        context.read<AuthProvider>().currentUserModel?.role ==
                        'admin';
                    if (isAuthor || isAdmin) {
                      final uid = FirebaseAuth.instance.currentUser?.uid;
                      return PopupMenuButton<String>(
                        enabled: !_pendingPostMenuUpdates.contains(post.id),
                        onSelected: (val) => _handlePostMenuOption(val, post, uid),
                        icon: const Icon(
                          Icons.more_vert,
                          color: ThemeConfig.textSecondary,
                        ),
                        itemBuilder: (context) => [
                          if (post.isDraft && isAuthor)
                            PopupMenuItem(
                              value: 'publish',
                              child: Text(isEnglish ? 'Publish' : 'प्रकाशित करें'),
                            ),
                          if (isAuthor)
                            PopupMenuItem(
                              value: 'edit',
                              child: Text(isEnglish ? 'Edit' : 'संपादित करें'),
                            ),
                          if (isAdmin)
                            PopupMenuItem(
                              value: 'pin',
                              child: Text(
                                post.isPinned
                                    ? (isEnglish ? 'Unpin' : 'अनपिन करें')
                                    : (isEnglish ? 'Pin' : 'पिन करें'),
                              ),
                            ),
                          PopupMenuItem(
                            value: 'delete',
                            child: Text(
                              isEnglish ? 'Delete' : 'हटाएं',
                              style: const TextStyle(color: ThemeConfig.error),
                            ),
                          ),
                        ],
                      );
                    }
                    return const SizedBox.shrink();
                  },
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Text Content (polls render their text inside PollView)
            if (post.textContent != null && post.textContent!.isNotEmpty) ...[
              Builder(
                builder: (context) {
                  final (:title, :body) = post.contentParts;
                  if (title != null) {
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
                      text: body,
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

            // Video Player
            if (post.youtubeUrl != null && post.youtubeUrl!.isNotEmpty) ...[
              InlineYoutubePlayer(videoUrl: post.youtubeUrl!),
              const SizedBox(height: 12),
            ]
            // Image Content
            else if (post.mediaUrl != null && post.mediaUrl!.trim().isNotEmpty) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: PostImage(post.mediaUrl),
              ),
              const SizedBox(height: 12),
            ],

            if (post.postType == 'poll') ...[
              PollView(
                key: ValueKey(post.id),
                post: post,
                onVoted: _applyPollVote,
              ),
              const SizedBox(height: 12),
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
                                Flexible(
                                  child: Text(
                                    post.locationName!,
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: Colors.brown.shade800,
                                      fontWeight: FontWeight.bold,
                                    ),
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

            const SizedBox(height: 12),

            // Likes/Comments indicators
            SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 4,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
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
                    isEnglish
                        ? '${post.commentsCount} comments'
                        : '${post.commentsCount} टिप्पणियाँ',
                    style: const TextStyle(
                      color: ThemeConfig.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            if (!post.isDraft) const Divider(height: 24, color: ThemeConfig.border),

            // Action Buttons
            if (!post.isDraft) SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.spaceEvenly,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  // Like Button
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
                      isEnglish ? 'Like' : 'लाइक',
                      style: TextStyle(
                        color: post.isLiked ? ThemeConfig.primary : ThemeConfig.textSecondary,
                        fontSize: 11,
                        fontWeight: post.isLiked ? FontWeight.bold : FontWeight.normal,
                      ),
                    ),
                  ),
                  // Comment Button
                  TextButton.icon(
                    onPressed: () => _showCommentsSheet(post),
                    icon: const Icon(
                      Icons.chat_bubble_outline,
                      color: ThemeConfig.textSecondary,
                      size: 18,
                    ),
                    label: Text(
                      isEnglish ? 'Comment' : 'टिप्पणी',
                      style: const TextStyle(
                        color: ThemeConfig.textSecondary,
                        fontSize: 11,
                      ),
                    ),
                  ),
                  // Share Button
                  TextButton.icon(
                    onPressed: () => _sharePost(post.id),
                    icon: const Icon(
                      Icons.share_outlined,
                      color: ThemeConfig.textSecondary,
                      size: 18,
                    ),
                    label: Text(
                      isEnglish ? 'Share' : 'शेयर',
                      style: const TextStyle(
                        color: ThemeConfig.textSecondary,
                        fontSize: 11,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
  }

  void _applyPollVote(PostModel updated) {
    if (!mounted) return;
    final index = _posts.indexWhere((post) => post.id == updated.id);
    if (index == -1) return;

    final data = _posts[index].toJson();
    data['poll_votes'] = updated.pollVotes;
    setState(() => _posts[index] = PostModel.fromJson(data));
  }

  final Set<int> _pendingLikes = {};

  void _toggleLike(int postId) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null || _pendingLikes.contains(postId)) return;
    final index = _posts.indexWhere((p) => p.id == postId);
    if (index == -1) return;

    final homeProvider = context.read<HomeProvider>();
    final newsProvider = context.read<NewsProvider>();
    final key = _cacheKey;
    final communityId = widget.communityId;
    if (key == null || key != _postsOwnerKey) return;
    final updateNewsLike = newsProvider.likeUpdater(_posts[index]);
    setState(() => _pendingLikes.add(postId));
    try {
      final response = await newsProvider.togglePostLike(uid, postId);
      if (response.statusCode != 200 || response.data == null) {
        throw const FormatException('Invalid like response');
      }
      final newLikesCount = int.tryParse(response.data['likes_count'].toString());
      final action = response.data['action'];
      if (newLikesCount == null || newLikesCount < 0 ||
          (action != 'liked' && action != 'unliked')) {
        throw const FormatException('Invalid like response');
      }
      if (key != NewsProvider.communityPostsKey(communityId)) return;
      final isLiked = action == 'liked';
      homeProvider.toggleLikeLocally(
        postId,
        isLiked: isLiked,
        likesCount: newLikesCount,
      );
      updateNewsLike(isLiked, newLikesCount);
      await newsProvider.cacheCommunityLike(
        key,
        postId,
        communityId,
        isLiked: isLiked,
        likesCount: newLikesCount,
      );

      if (!mounted || key != _cacheKey || key != _postsOwnerKey) return;
      final currentIndex = _posts.indexWhere((post) => post.id == postId);
      if (currentIndex == -1) return;

      final post = _posts[currentIndex];
      setState(() {
        post.likesCount = newLikesCount;
        post.isLiked = isLiked;
      });
    } catch (error) {
      if (!mounted || key != _cacheKey || key != _postsOwnerKey) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(apiFailureText(context, error) ??
              (Localizations.localeOf(context).languageCode == 'en'
                  ? 'Could not update like. Try again.'
                  : 'पोस्ट की पसंद बदलने में विफल। फिर से कोशिश करें।')),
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
        SnackBar(
          content: Text(
            Localizations.localeOf(context).languageCode == 'en'
                ? 'Could not copy the share link.'
                : 'शेयर लिंक कॉपी नहीं हो सका।',
          ),
          backgroundColor: ThemeConfig.error,
        ),
      );
      return;
    }

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(Localizations.localeOf(context).languageCode == 'en'
            ? 'Share link copied to clipboard!'
            : 'शेयर link कॉपी कर लिया गया है! इसे शेयर करें।'),
        backgroundColor: ThemeConfig.success,
      ),
    );
  }

  void _showCommentsSheet(PostModel post) {
    showModalBottomSheet(
      context: context,
      // Native drag dismisses directly, bypassing the comment draft guard.
      enableDrag: false,
      showDragHandle: false,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom,
          ),
          child: CommentsSheetContent(
            post: post,
            onCommentsChanged: () {
              if (mounted) _fetchPosts();
            },
          ),
        );
      },
    );
  }

  void _handlePostMenuOption(String option, PostModel post, String? uid) async {
    if (uid == null || uid != FirebaseAuth.instance.currentUser?.uid) return;
    final key = _cacheKey;
    final communityId = widget.communityId;
    if (key == null || key != _postsOwnerKey ||
        !_posts.any((item) => identical(item, post)) ||
        _pendingPostMenuUpdates.contains(post.id)) return;
    if (option == 'publish' || option == 'delete') {
      final newsProvider = context.read<NewsProvider>();
      setState(() => _pendingPostMenuUpdates.add(post.id));
      try {
        final isPublish = option == 'publish';
        if (isPublish) {
          if (post.postType == 'poll' &&
              hasInvalidPollOptions(context, post.pollOptions)) return;
          final confirmed = await confirmDraftPublication(context);
          if (!mounted || !confirmed) return;
        } else {
          final confirmed = await confirmPostDeletion(context, isDraft: post.isDraft);
          if (!mounted || !confirmed) return;
        }
        if (key != _cacheKey || key != _postsOwnerKey) return;
        final homeProvider = context.read<HomeProvider>();
        Object? failure;
        void captureError(Object error) => failure = error;
        final success = isPublish
            ? await newsProvider.publishDraft(post.id, onError: captureError)
            : await newsProvider.deletePost(
                post.id,
                communityId: widget.communityId,
                onError: captureError,
              );
        if (key != NewsProvider.communityPostsKey(communityId)) return;
        if (success && !isPublish) homeProvider.removePostLocally(post.id);
        if (!mounted || key != _cacheKey || key != _postsOwnerKey) return;

        final error = failure;
        final reason = error == null ? null : apiFailureText(context, error);
        final String message;
        if (!success && reason != null) {
          message = reason;
        } else if (isPublish) {
          message = draftPublicationMessage(context, success: success);
        } else {
          message = postDeletionMessage(
            context,
            isDraft: post.isDraft,
            success: success,
          );
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(message),
            backgroundColor: success ? ThemeConfig.success : ThemeConfig.error,
          ),
        );
        if (success) {
          await _fetchPosts();
        }
      } finally {
        if (mounted) setState(() => _pendingPostMenuUpdates.remove(post.id));
      }
    } else if (option == 'pin') {
      setState(() => _pendingPostMenuUpdates.add(post.id));
      try {
        final success = await togglePostPin(
          context,
          postId: post.id,
          wasPinned: post.isPinned,
          uid: uid,
          isCurrent: () => key == _cacheKey && key == _postsOwnerKey,
        );
        if (!mounted || !(key == _cacheKey && key == _postsOwnerKey)) return;
        if (success) _fetchPosts();
      } finally {
        if (mounted) setState(() => _pendingPostMenuUpdates.remove(post.id));
      }
    } else if (option == 'edit') {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => CreatePostScreen(postToEdit: post),
        ),
      ).then((_) {
        if (mounted && key == _cacheKey && key == _postsOwnerKey) _fetchPosts();
      });
    }
  }

  Widget _buildGalleryTab(bool isEnglish, List<PostModel> posts) {
    final images = posts
        .where((p) => p.postType != 'video')
        .map((p) => validatedPhotoUrl(p.mediaUrl))
        .whereType<String>()
        .toList();
    if (images.isEmpty) {
      if (_isLoadingPosts) {
        return const Center(child: CircularProgressIndicator());
      }
      if (_postsLoadFailed) {
        return Center(child: _buildGalleryRetry(isEnglish));
      }
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(20.0),
          child: Text(
            isEnglish
                ? 'No photos in this community yet.'
                : 'इस समुदाय में अभी कोई फ़ोटो नहीं है।',
            style: const TextStyle(color: ThemeConfig.textSecondary, fontSize: 13),
          ),
        ),
      );
    }
    final grid = GridView.builder(
      padding: const EdgeInsets.all(8),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 4,
        mainAxisSpacing: 4,
      ),
      itemCount: images.length,
      itemBuilder: (context, index) {
        final url = images[index];
        final label = isEnglish
            ? 'Open photo ${index + 1} of ${images.length}'
            : '${images.length} में से फ़ोटो ${index + 1} खोलें';
        return ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: Stack(
            fit: StackFit.expand,
            children: [
              Image.network(
                url,
                fit: BoxFit.cover,
                cacheWidth: 300,
                excludeFromSemantics: true,
                errorBuilder: (_, _, _) => Container(
                  color: Colors.grey.shade200,
                  child: const Icon(Icons.broken_image, color: ThemeConfig.textSecondary),
                ),
              ),
              Material(
                type: MaterialType.transparency,
                child: Semantics(
                  button: true,
                  label: label,
                  child: InkWell(onTap: () => _openGalleryImage(url)),
                ),
              ),
            ],
          ),
        );
      },
    );
    return Column(
      children: [
        if (_postsLoadFailed) _buildGalleryRetry(isEnglish),
        Expanded(child: grid),
      ],
    );
  }

  Widget _buildGalleryRetry(bool isEnglish) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(_postsFailureReason ?? (isEnglish
            ? 'Could not load community gallery.'
            : 'समुदाय गैलरी लोड नहीं हो सकी।')),
        TextButton(
          onPressed: _fetchPosts,
          child: Text(isEnglish ? 'Retry' : 'फिर कोशिश करें'),
        ),
      ],
    );
  }

  void _openGalleryImage(String url) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.black,
        insetPadding: const EdgeInsets.all(8),
        child: Stack(
          children: [
            InteractiveViewer(
              child: Center(
                child: Image.network(
                  url,
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) =>
                      const Icon(Icons.broken_image, color: Colors.white, size: 48),
                ),
              ),
            ),
            Positioned(
              top: 4,
              right: 4,
              child: IconButton(
                tooltip: Localizations.localeOf(ctx).languageCode == 'en'
                    ? 'Close image'
                    : 'तस्वीर बंद करें',
                icon: const Icon(Icons.close, color: Colors.white),
                onPressed: () => Navigator.of(ctx).pop(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCommunityLogo() {
    final url = _community['logo_url']?.toString().trim() ?? '';
    final fallback = _buildCategoryIcon(_community['category'] ?? '');
    if (url.isEmpty) return fallback;

    return ClipOval(
      child: Image.network(
        url,
        width: 72,
        height: 72,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => fallback,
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
      width: 72,
      height: 72,
      decoration: BoxDecoration(
        color: bgColor,
        shape: BoxShape.circle,
      ),
      child: Center(
        child: Icon(
          iconData,
          color: iconColor,
          size: 36,
        ),
      ),
    );
  }

  Widget _headerLabel(String label, {TextStyle? style}) {
    return Tooltip(
      message: label,
      excludeFromSemantics: true,
      child: Text(
        label,
        style: style,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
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
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: _headerLabel(
        label,
        style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.bold),
      ),
    );
  }

  void _showCommunitySettingsBottomSheet(bool isEnglish) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return SafeArea(
          child: ListView(
            shrinkWrap: true,
            padding: EdgeInsets.zero,
            children: [
              Padding(
                padding: const EdgeInsets.all(16.0),
                child: Text(
                  isEnglish ? 'Community Settings' : 'समुदाय सेटिंग्स',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.edit_outlined, color: ThemeConfig.primary),
                title: Text(isEnglish ? 'Edit Community Details' : 'समुदाय विवरण संपादित करें'),
                onTap: () {
                  Navigator.pop(context);
                  _showEditCommunityDialog(isEnglish);
                },
              ),
              ListTile(
                leading: const Icon(Icons.people_outline, color: ThemeConfig.primary),
                title: Text(isEnglish ? 'Manage Members' : 'सदस्य प्रबंधन'),
                onTap: () {
                  Navigator.pop(context);
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => CommunityMembersScreen(
                        communityId: widget.communityId,
                        isSelectionMode: true,
                        isCommunityAdmin: true,
                        myRole: (_community['role_in_community'] as String?)?.toLowerCase(),
                        creatorId: _community['creator_id'] as int?,
                      ),
                    ),
                  ).then((_) => _fetchDetails());
                },
              ),
              const SizedBox(height: 12),
            ],
          ),
        );
      },
    );
  }

  void _showEditCommunityDialog(bool isEnglish) {
    final uid = _detailsUid;
    if (uid == null || !_ownsDetails(uid)) return;
    final nameController = TextEditingController(text: _community['name']);
    final descController = TextEditingController(text: _community['description']);
    final locController = TextEditingController(text: _community['location']);
    String selectedCategory = _community['category'] ?? 'शिक्षा • सेवा';

    (String, String, String, String) draft() => (
      nameController.text.trim(),
      descController.text.trim(),
      locController.text.trim(),
      selectedCategory,
    );
    final initialDraft = draft();
    var isSaving = false;
    String? saveError;

    final categories = {...communityCategories.keys, selectedCategory};

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            bool accountChanged() {
              if (_ownsDetails(uid)) return false;
              setDialogState(() {
                isSaving = false;
                saveError = isEnglish
                    ? 'Account changed. Reopen the community.'
                    : 'खाता बदल गया है। समुदाय फिर से खोलें।';
              });
              return true;
            }

            Future<void> requestClose() async {
              if (isSaving || ModalRoute.of(context)?.isCurrent != true) return;
              if (draft() != initialDraft) {
                final discard = await showDialog<bool>(
                  context: context,
                  builder: (prompt) => AlertDialog(
                    scrollable: true,
                    title: Text(isEnglish ? 'Discard changes?' : 'बदलाव छोड़ें?'),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(prompt, false),
                        child: Text(isEnglish ? 'Keep editing' : 'संपादन जारी रखें'),
                      ),
                      TextButton(
                        onPressed: () => Navigator.pop(prompt, true),
                        child: Text(isEnglish ? 'Discard' : 'छोड़ें'),
                      ),
                    ],
                  ),
                );
                if (discard != true || !context.mounted || isSaving ||
                    ModalRoute.of(context)?.isCurrent != true) {
                  return;
                }
              }
              Navigator.pop(context);
            }

            final dialog = AlertDialog(
              scrollable: true,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              title: Text(
                isEnglish ? 'Edit Community' : 'समुदाय संपादित करें',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: nameController,
                    minLines: 1,
                    maxLines: 6,
                    keyboardType: TextInputType.text,
                    textInputAction: TextInputAction.done,
                    inputFormatters: [FilteringTextInputFormatter.singleLineFormatter],
                    readOnly: isSaving,
                    decoration: InputDecoration(
                      labelText: isEnglish ? 'Community Name' : 'समुदाय का नाम',
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    isDense: false,
                    itemHeight: null,
                    value: selectedCategory,
                    decoration: InputDecoration(
                      labelText: isEnglish ? 'Category' : 'श्रेणी',
                      border: const OutlineInputBorder(),
                    ),
                    items: categories.map((cat) {
                      return DropdownMenuItem(
                        value: cat,
                        child: Text(communityCategoryLabel(cat, isEnglish)),
                      );
                    }).toList(),
                    onChanged: isSaving ? null : (val) {
                      if (val != null) {
                        setDialogState(() {
                          selectedCategory = val;
                        });
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: descController,
                    readOnly: isSaving,
                    maxLines: 3,
                    decoration: InputDecoration(
                      labelText: isEnglish ? 'Description' : 'विवरण',
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: locController,
                    minLines: 1,
                    maxLines: 6,
                    keyboardType: TextInputType.text,
                    textInputAction: TextInputAction.done,
                    inputFormatters: [FilteringTextInputFormatter.singleLineFormatter],
                    readOnly: isSaving,
                    decoration: InputDecoration(
                      labelText: isEnglish ? 'Location' : 'स्थान (Location)',
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  if (saveError != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      saveError!,
                      style: const TextStyle(color: ThemeConfig.error),
                    ),
                  ],
                ],
              ),
              actions: [
                TextButton(
                  onPressed: isSaving ? null : requestClose,
                  child: Text(isEnglish ? 'Cancel' : 'रद्द करें'),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: ThemeConfig.primary,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  onPressed: isSaving ? null : () async {
                    if (isSaving || accountChanged()) return;
                    final name = nameController.text.trim();
                    final description = descController.text.trim();
                    final error = validateCommunityName(name, isEnglish) ??
                        validateCommunityDescription(description, isEnglish);
                    if (error != null) {
                      setDialogState(() => saveError = error);
                      return;
                    }

                    final messenger = ScaffoldMessenger.of(context);
                    setDialogState(() {
                      isSaving = true;
                      saveError = null;
                    });
                    try {
                      await ApiClient().dio.put(
                        '/api/v1/communities/${widget.communityId}',
                        options: ApiClient.forUser(uid),
                        data: {
                          'name': name,
                          'category': selectedCategory,
                          'description': description,
                          'location': locController.text.trim(),
                        },
                      );
                      if (!context.mounted || accountChanged() || !mounted) return;
                      _fetchDetails();
                      if (ModalRoute.of(context)?.isCurrent != true) {
                        return;
                      }
                      Navigator.pop(context);
                      messenger.showSnackBar(
                        SnackBar(
                          content: Text(isEnglish
                              ? 'Community updated successfully!'
                              : 'समुदाय विवरण सफलतापूर्वक अपडेट किया गया!'),
                          backgroundColor: ThemeConfig.success,
                        ),
                      );
                    } catch (error) {
                      if (!context.mounted || accountChanged()) return;
                      final response = error is DioException ? error.response : null;
                      final data = response?.data;
                      final duplicateName = response?.statusCode == 400 &&
                          data is Map<String, dynamic> &&
                          data['detail'] == 'इस नाम का समुदाय पहले से मौजूद है।';
                      setDialogState(() {
                        isSaving = false;
                        saveError = duplicateName
                            ? (isEnglish
                                ? 'A community with this name already exists. Choose a different name.'
                                : 'इस नाम का समुदाय पहले से मौजूद है। कोई दूसरा नाम चुनें।')
                            : (isEnglish
                                ? 'Could not save community changes. Please try again.'
                                : 'समुदाय में बदलाव सहेजे नहीं जा सके। फिर से कोशिश करें।');
                      });
                    }
                  },
                  child: Text(
                    isSaving
                        ? (isEnglish ? 'Saving…' : 'सहेज रहे हैं…')
                        : (isEnglish ? 'Save' : 'सहेजें'),
                    style: const TextStyle(color: Colors.white),
                  ),
                ),
              ],
            );
            return PopScope(
              canPop: false,
              onPopInvokedWithResult: (didPop, _) {
                if (!didPop) requestClose();
              },
              child: dialog,
            );
          },
        );
      },
    );
  }
}

class _SliverAppBarDelegate extends SliverPersistentHeaderDelegate {
  final TabBar tabBar;

  _SliverAppBarDelegate(this.tabBar);

  @override
  double get minExtent => tabBar.preferredSize.height;
  @override
  double get maxExtent => tabBar.preferredSize.height;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) {
    return Container(
      color: Colors.white,
      child: tabBar,
    );
  }

  @override
  bool shouldRebuild(_SliverAppBarDelegate oldDelegate) {
    return oldDelegate.tabBar != tabBar;
  }
}
