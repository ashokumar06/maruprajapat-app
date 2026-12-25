import 'dart:convert';
import 'package:firebase_auth/firebase_auth.dart' show FirebaseAuth, User;
import '../widgets/route_owner.dart';
import 'package:dio/dio.dart' show CancelToken;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../config/theme_config.dart';
import '../../providers/auth_provider.dart';
import '../../services/api_client.dart';
import '../../services/api_error.dart';

Widget _memberAvatar(Object? photo) {
  final url = photo is String ? photo.trim() : '';
  const fallback = Icon(Icons.person);
  return CircleAvatar(
    radius: 20,
    child: url.isEmpty
        ? fallback
        : ClipOval(
            child: Image.network(
              url,
              width: 40,
              height: 40,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => const Center(child: fallback),
            ),
          ),
  );
}

class CommunityMembersScreen extends StatefulWidget {
  final int communityId;
  final bool isSelectionMode;
  final bool isCommunityAdmin;
  final String? myRole;
  final int? creatorId;

  const CommunityMembersScreen({
    super.key,
    required this.communityId,
    this.isSelectionMode = false,
    this.isCommunityAdmin = false,
    this.myRole,
    this.creatorId,
  });

  @override
  State<CommunityMembersScreen> createState() => _CommunityMembersScreenState();
}

class _CommunityMembersScreenState extends State<CommunityMembersScreen>
    with RouteOwner<CommunityMembersScreen> {
  final TextEditingController _searchController = TextEditingController();
  List<dynamic> _members = [];
  bool _isLoadingMembers = true;
  String? _membersLoadError;
  bool _hasMoreMembers = true;
  int _membersPage = 0;
  int _membersFetchId = 0;
  late final int? _rosterOwnerId;

  String? get _membersCacheKey {
    final owner = _rosterOwnerId;
    if (!mounted || !isOwner || owner == null ||
        context.read<AuthProvider>().currentUserModel?.id != owner) {
      return null;
    }
    return 'community_members_${owner}_${widget.communityId}';
  }

  // Pending requests states
  List<dynamic> _requests = [];
  bool _isLoadingRequests = false;
  String? _requestsLoadError;
  bool _isLoadingMoreRequests = false;
  String? _requestsLoadMoreError;
  int _requestsFetchId = 0;
  int _requestsPage = 0;
  int _requestsTotalPages = 0;
  final Set<int> _reviewingUserIds = {};
  final Set<int> _removingUserIds = {};

  @override
  void initState() {
    super.initState();
    final user = context.read<AuthProvider>().currentUserModel;
    _rosterOwnerId = user?.uid == ownerUid ? user?.id : null;
    _loadCachedMembers().then((_) {
      _fetchMembers();
    });
    if (widget.isCommunityAdmin) {
      _fetchRequests();
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadCachedMembers() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = _membersCacheKey;
      if (key == null) return;
      final cachedString = prefs.getString(key);
      if (cachedString != null) {
        final decoded = jsonDecode(cachedString);
        if (isOwner && decoded is List) {
          setState(() {
            _members = decoded;
            _isLoadingMembers = false;
          });
        }
      }
    } catch (e) {
      debugPrint("Error loading cached members: $e");
    }
  }

  Future<void> _cacheMembers(List<dynamic> members) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = _membersCacheKey;
      if (key == null) return;
      await prefs.setString(key, jsonEncode(members));
    } catch (e) {
      debugPrint("Error caching members: $e");
    }
  }

  Future<void> _pruneCachedMember(String key, int userId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final cached = prefs.getString(key);
      if (cached == null) return;
      final members = jsonDecode(cached) as List;
      final count = members.length;
      members.removeWhere((member) => member['user_id'] == userId);
      if (members.length != count) {
        await prefs.setString(key, jsonEncode(members));
      }
    } catch (_) {
      debugPrint('Could not update cached roster after member removal');
    }
  }

  Future<void> _fetchMembers() => _loadMembers(1);

  Future<void> _loadMembers(int page) async {
    if (!mounted || !isOwner) return;
    final fetchId = ++_membersFetchId;
    setState(() {
      _isLoadingMembers = true;
      _membersLoadError = null;
      if (page == 1) {
        _membersPage = 0;
        _hasMoreMembers = true;
      }
    });
    try {
      final response = await ApiClient().dio.get(
        '/api/v1/communities/${widget.communityId}/members',
        options: ApiClient.forUser(ownerUid!),
        queryParameters: {'page': page},
      );
      final items = response.data['items'] as List<dynamic>;
      final totalPages = response.data['total_pages'] as int;
      if (!mounted || !isOwner || fetchId != _membersFetchId) return;
      // New approvals can shift members across offset-based pages.
      final roster = {
        if (page > 1)
          for (final member in _members) member['user_id']: member,
        for (final member in items) member['user_id']: member,
      }.values.toList();
      setState(() {
        _members = roster;
        _membersPage = page;
        _hasMoreMembers = page < totalPages;
        _isLoadingMembers = false;
      });
      if (page == 1) await _cacheMembers(roster);
    } catch (error) {
      if (!mounted || !isOwner || fetchId != _membersFetchId) return;
      setState(() {
        _membersLoadError = apiErrorMessage(context, error);
        _isLoadingMembers = false;
      });
    }
  }

  Future<void> _fetchRequests([int page = 1]) async {
    if (!mounted || !isOwner) return;
    final isFirstPage = page == 1;
    if (!isFirstPage &&
        (_isLoadingRequests ||
            _isLoadingMoreRequests ||
            _reviewingUserIds.isNotEmpty)) {
      return;
    }
    final fetchId = ++_requestsFetchId;
    setState(() {
      _isLoadingRequests = isFirstPage;
      _isLoadingMoreRequests = !isFirstPage;
      _requestsLoadError = null;
      _requestsLoadMoreError = null;
    });
    try {
      final response = await ApiClient().dio.get(
        '/api/v1/communities/${widget.communityId}/members/requests',
        options: ApiClient.forUser(ownerUid!),
        queryParameters: {'page': page},
      );
      final items = response.data['items'] as List<dynamic>;
      final totalPages = response.data['total_pages'] as int;
      if (!mounted || !isOwner || fetchId != _requestsFetchId) return;
      final knownUserIds = {
        if (!isFirstPage)
          for (final request in _requests) request['user_id'],
      };
      setState(() {
        _requests = [
          if (!isFirstPage) ..._requests,
          ...items.where((request) => knownUserIds.add(request['user_id'])),
        ];
        _requestsPage = page;
        _requestsTotalPages = totalPages;
        _isLoadingRequests = false;
        _isLoadingMoreRequests = false;
      });
    } catch (error) {
      if (!mounted || !isOwner || fetchId != _requestsFetchId) return;
      final message = apiErrorMessage(context, error);
      setState(() {
        _requestsLoadError = isFirstPage ? message : null;
        _requestsLoadMoreError = isFirstPage ? null : message;
        _isLoadingRequests = false;
        _isLoadingMoreRequests = false;
      });
    }
  }

  Future<void> _reviewMemberRequest(int userId, bool approve) async {
    if (!isOwner || _reviewingUserIds.contains(userId)) return;
    setState(() => _reviewingUserIds.add(userId));
    try {
      final response = await ApiClient().dio.post(
        '/api/v1/communities/${widget.communityId}/members/$userId/review',
        options: ApiClient.forUser(ownerUid!),
        data: {'approve': approve},
      );
      if (!mounted || !isOwner) return;
      if (response.data != null && response.data['success'] == true) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: Colors.green,
            content: Text(approve 
                ? (Localizations.localeOf(context).languageCode == 'en' ? 'Request approved!' : 'अनुरोध स्वीकृत!')
                : (Localizations.localeOf(context).languageCode == 'en' ? 'Request rejected!' : 'अनुरोध अस्वीकृत!')),
          ),
        );
        setState(() => _requests.removeWhere((request) => request['user_id'] == userId));
        await Future.wait([_fetchRequests(), _fetchMembers()]);
      }
    } catch (e) {
      if (!mounted || !isOwner) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(apiErrorMessage(context, e))),
      );
    } finally {
      if (mounted) setState(() => _reviewingUserIds.remove(userId));
    }
  }

  bool _canRemoveMember(int userId, String role) {
    final user = context.read<AuthProvider>().currentUserModel;
    if (user == null || userId == user.id || userId == widget.creatorId) {
      return false;
    }
    final isGlobalAdmin = user.role == 'admin' || user.role == 'superadmin';
    if (isGlobalAdmin || widget.myRole == 'admin') return true;
    return widget.myRole == 'manager' && role == 'member';
  }

  Future<void> _confirmRemoveMember(int userId, String name, bool isEnglish) async {
    if (!isOwner) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => _ownerDialog(AlertDialog(
        scrollable: true,
        title: Text(isEnglish ? 'Remove member?' : 'सदस्य हटाएं?'),
        content: Text(isEnglish
            ? 'Remove $name from this community?'
            : '$name को इस समुदाय से हटाएं?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(isEnglish ? 'Cancel' : 'रद्द करें'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(
              isEnglish ? 'Remove' : 'हटाएं',
              style: const TextStyle(color: Colors.red),
            ),
          ),
        ],
      )),
    );
    if (confirmed != true || !mounted || !isOwner) return;
    await _removeMember(userId, isEnglish);
  }

  Future<void> _removeMember(int userId, bool isEnglish) async {
    if (!isOwner || _removingUserIds.contains(userId)) return;
    final cacheKey = _membersCacheKey;
    setState(() => _removingUserIds.add(userId));
    try {
      final response = await ApiClient().dio.delete(
        '/api/v1/communities/${widget.communityId}/members/$userId',
        options: ApiClient.forUser(ownerUid!),
      );
      if (response.data != null && response.data['success'] == true) {
        final prune = cacheKey == null
            ? Future<void>.value()
            : _pruneCachedMember(cacheKey, userId);
        if (!mounted || !isOwner) return await prune;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: Colors.green,
            content: Text(isEnglish ? 'Member removed' : 'सदस्य हटा दिया गया'),
          ),
        );
        setState(() => _members.removeWhere((m) => m['user_id'] == userId));
        await Future.wait([prune, _fetchMembers()]);
      }
    } catch (e) {
      if (!mounted || !isOwner) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(apiErrorMessage(context, e))),
      );
    } finally {
      if (mounted) setState(() => _removingUserIds.remove(userId));
    }
  }

  Widget _ownerDialog(Widget child) => StreamBuilder<User?>(
    stream: FirebaseAuth.instance.authStateChanges(),
    initialData: FirebaseAuth.instance.currentUser,
    builder: (context, snapshot) {
      if (isOwner && snapshot.data?.uid == ownerUid) return child;
      return AlertDialog(
        scrollable: true,
        content: Text(Localizations.localeOf(context).languageCode == "en"
            ? "Account changed. Reopen this screen."
            : "खाता बदल गया है। यह स्क्रीन फिर से खोलें।"),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(MaterialLocalizations.of(context).closeButtonLabel),
          ),
        ],
      );
    },
  );

  void _showAddMemberDialog(bool isEnglish) {
    if (!isOwner) return;
    showDialog(
      context: context,
      builder: (context) {
        return _ownerDialog(AddMemberDialog(
          ownerUid: ownerUid!,
          communityId: widget.communityId,
          isEnglish: isEnglish,
          existingMembers: _members,
          onMemberAdded: _fetchMembers,
        ));
      },
    );
  }

  @override
  Widget buildOwnerView(BuildContext context) {
    final isEnglish = Localizations.localeOf(context).languageCode == 'en';

    final title = widget.isCommunityAdmin
        ? (isEnglish ? 'Members & Requests' : 'सदस्य और अनुरोध')
        : (isEnglish ? 'Members' : 'सदस्य सूची');
    final headerHeight = MediaQuery.textScalerOf(context).scale(22) * 1.5 + 24;
    final toolbarHeight = headerHeight < kToolbarHeight ? kToolbarHeight : headerHeight;
    final labelHeight = MediaQuery.textScalerOf(context).scale(16) * 1.6 + 16;
    final tabHeight = labelHeight < 48 ? 48.0 : labelHeight;
    final header = Tooltip(
      message: title,
      excludeFromSemantics: true,
      child: Text(
        title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(color: ThemeConfig.textPrimary, fontWeight: FontWeight.bold),
      ),
    );

    if (widget.isCommunityAdmin) {
      return DefaultTabController(
        length: 2,
        child: Scaffold(
          backgroundColor: Colors.white,
          appBar: AppBar(
            toolbarHeight: toolbarHeight,
            title: header,
            backgroundColor: Colors.white,
            elevation: 0.5,
            leading: IconButton(
              tooltip: isEnglish ? 'Back' : 'वापस जाएँ',
              icon: const Icon(Icons.arrow_back, color: ThemeConfig.textPrimary),
              onPressed: () => Navigator.pop(context),
            ),
            bottom: TabBar(
              isScrollable: true,
              tabAlignment: TabAlignment.center,
              labelColor: ThemeConfig.primary,
              unselectedLabelColor: ThemeConfig.textSecondary,
              indicatorColor: ThemeConfig.primary,
              indicatorWeight: 3,
              tabs: [
                Tab(height: tabHeight, text: isEnglish ? 'Approved' : 'स्वीकृत सदस्य'),
                Tab(height: tabHeight, text: isEnglish ? 'Requests' : 'अनुरोध'),
              ],
            ),
          ),
          body: TabBarView(
            children: [
              _buildApprovedMembersTab(isEnglish),
              _buildRequestsTab(isEnglish),
            ],
          ),
        ),
      );
    } else {
      return Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(
          toolbarHeight: toolbarHeight,
          title: header,
          backgroundColor: Colors.white,
          elevation: 0.5,
          leading: IconButton(
            tooltip: isEnglish ? 'Back' : 'वापस जाएँ',
            icon: const Icon(Icons.arrow_back, color: ThemeConfig.textPrimary),
            onPressed: () => Navigator.pop(context),
          ),
        ),
        body: _buildApprovedMembersTab(isEnglish),
      );
    }
  }

  Widget _buildEmptyMembers(bool isEnglish) {
    if (!_hasMoreMembers) {
      return Center(
        child: Text(isEnglish ? 'No members found' : 'कोई सदस्य नहीं है।'),
      );
    }
    return _buildMembersPageStatus(isEnglish);
  }

  Widget _buildMembersPageStatus(bool isEnglish) {
    if (_isLoadingMembers) {
      return const Center(child: CircularProgressIndicator());
    }
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_membersLoadError case final message?)
            Text(message, textAlign: TextAlign.center),
          TextButton(
            onPressed: () => _loadMembers(_membersPage + 1),
            child: Text(_membersLoadError != null
                ? (isEnglish ? 'Retry' : 'फिर कोशिश करें')
                : (isEnglish ? 'Load more' : 'और लोड करें')),
          ),
        ],
      ),
    );
  }

  static final _nameWhitespace = RegExp(r'\s+');

  static String _normalizeName(String value) =>
      value.trim().replaceAll(_nameWhitespace, ' ').toLowerCase();

  Widget _buildApprovedMembersTab(bool isEnglish) {
    final query = _normalizeName(_searchController.text);
    final visibleMembers = query.isEmpty
        ? _members
        : _members.where((member) {
            final name = member['user_name'] as String? ?? '';
            return _normalizeName(name).contains(query);
          }).toList();
    final hasMorePages = _hasMoreMembers && _membersPage > 0;
    final showRefreshError = _membersPage == 0 && _membersLoadError != null;
    return _isLoadingMembers && _members.isEmpty
        ? const Center(child: CircularProgressIndicator())
        : Column(
            children: [
              // Top Search & [+] button row matching Screen 5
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
                          hintText: isEnglish ? 'Search member...' : 'सदस्य खोजें...',
                          prefixIcon: const Icon(Icons.search, color: ThemeConfig.textHint),
                          filled: true,
                          fillColor: ThemeConfig.background,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: BorderSide.none,
                          ),
                          contentPadding: const EdgeInsets.symmetric(vertical: 0),
                        ),
                        onChanged: (val) {
                          setState(() {});
                        },
                      ),
                    ),
                    if (widget.isSelectionMode) ...[
                      const SizedBox(width: 12),
                      InkWell(
                        onTap: () => _showAddMemberDialog(isEnglish),
                        child: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: ThemeConfig.primary,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(Icons.add, color: Colors.white, size: 24),
                        ),
                      ),
                    ],
                  ],
                ),
              ),

              Expanded(
                child: RefreshIndicator(
                  onRefresh: _fetchMembers,
                  child: _members.isEmpty
                      ? CustomScrollView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          slivers: [
                            SliverFillRemaining(
                              hasScrollBody: false,
                              child: Center(child: _buildEmptyMembers(isEnglish)),
                            ),
                          ],
                        )
                      : ListView.builder(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          itemCount: visibleMembers.length +
                              (showRefreshError ? 1 : 0) +
                              (visibleMembers.isEmpty || hasMorePages ? 1 : 0),
                          itemBuilder: (context, row) {
                            if (showRefreshError && row == 0) {
                              return _buildMembersPageStatus(isEnglish);
                            }
                            final index = showRefreshError ? row - 1 : row;
                            if (visibleMembers.isEmpty) {
                              return Column(
                                children: [
                                  Text(
                                    _hasMoreMembers
                                        ? (isEnglish
                                            ? 'No matches among loaded members.'
                                            : 'लोड किए गए सदस्यों में कोई मिलान नहीं मिला।')
                                        : (isEnglish
                                            ? 'No matching members.'
                                            : 'कोई मेल खाता सदस्य नहीं मिला।'),
                                    textAlign: TextAlign.center,
                                  ),
                                  if (hasMorePages)
                                    _buildMembersPageStatus(isEnglish),
                                ],
                              );
                            }
                            if (index == visibleMembers.length) {
                              return _buildMembersPageStatus(isEnglish);
                            }
                            final m = visibleMembers[index];
                            final name = m['user_name'] ?? '';
                            final district = m['user_district']?.toString().trim() ?? '';

                            final role = m['role'] as String;

                            return Card(
                              color: Colors.white,
                              margin: const EdgeInsets.only(bottom: 12),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                                side: const BorderSide(color: ThemeConfig.border),
                              ),
                              elevation: 0,
                              child: ListTile(
                                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                                leading: _memberAvatar(m['user_photo']),
                                title: Wrap(
                                  spacing: 8,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      name,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 14,
                                      ),
                                    ),
                                    _buildRoleBadge(role, isEnglish),
                                  ],
                                ),
                                subtitle: district.isEmpty
                                    ? null
                                    : Text(
                                        district,
                                        style: const TextStyle(
                                          color: ThemeConfig.textSecondary,
                                          fontSize: 11,
                                        ),
                                      ),
                                trailing: _canRemoveMember(m['user_id'] as int, role)
                                    ? IconButton(
                                        tooltip: name.trim().isEmpty
                                            ? (isEnglish ? 'Remove member' : 'सदस्य हटाएं')
                                            : (isEnglish ? 'Remove $name' : '$name को हटाएं'),
                                        icon: const Icon(Icons.person_remove_outlined, color: Colors.red),
                                        onPressed: _removingUserIds.contains(m['user_id'])
                                            ? null
                                            : () => _confirmRemoveMember(m['user_id'] as int, name.toString(), isEnglish),
                                      )
                                    : null,
                              ),
                            );
                          },
                        ),
                ),
              ),
            ],
          );
  }

  Widget _buildRequestsTab(bool isEnglish) {
    final hasMore = _requestsPage < _requestsTotalPages;
    if (_requestsLoadError case final message?) {
      return Center(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(message, textAlign: TextAlign.center),
              TextButton(
                onPressed: _fetchRequests,
                child: Text(isEnglish ? 'Retry' : 'फिर से कोशिश करें'),
              ),
            ],
          ),
        ),
      );
    }
    return _isLoadingRequests
        ? const Center(child: CircularProgressIndicator())
        : _requests.isEmpty && !hasMore
            ? RefreshIndicator(
                onRefresh: _fetchRequests,
                child: CustomScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  slivers: [
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: Center(
                        child: Text(
                          isEnglish ? 'No pending member requests.' : 'कोई लंबित सदस्यता अनुरोध नहीं है।',
                          style: const TextStyle(color: ThemeConfig.textSecondary),
                        ),
                      ),
                    ),
                  ],
                ),
              )
            : RefreshIndicator(
                onRefresh: _fetchRequests,
                child: ListView.builder(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(16),
                  itemCount: _requests.length + (hasMore ? 1 : 0),
                  itemBuilder: (context, index) {
                    if (index == _requests.length) {
                      if (_isLoadingMoreRequests) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      final error = _requestsLoadMoreError;
                      return Column(
                        children: [
                          if (error != null)
                            Text(error, textAlign: TextAlign.center),
                          TextButton(
                            onPressed: _reviewingUserIds.isEmpty
                                ? () => _fetchRequests(_requestsPage + 1)
                                : null,
                            child: Text(
                              error != null
                                  ? (isEnglish
                                      ? 'Retry loading more'
                                      : 'और अनुरोध लोड करने की फिर कोशिश करें')
                                  : (isEnglish ? 'Load more' : 'और देखें'),
                            ),
                          ),
                        ],
                      );
                    }
                    final req = _requests[index];
                    final userId = req['user_id'] as int;
                    final reviewDisabled =
                        _isLoadingMoreRequests || _reviewingUserIds.contains(userId);
                    final name = req['user_name'] ?? '';
                    final photo = req['user_photo'];

                    return Card(
                      color: Colors.white,
                      margin: const EdgeInsets.only(bottom: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: const BorderSide(color: ThemeConfig.border),
                      ),
                      elevation: 0,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        child: Row(
                          children: [
                            _memberAvatar(photo),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    name,
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    isEnglish ? 'Requested to join' : 'सदस्यता का अनुरोध किया',
                                    style: const TextStyle(color: ThemeConfig.textSecondary, fontSize: 11),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.check_circle, color: Colors.green),
                              onPressed: reviewDisabled ? null : () => _reviewMemberRequest(userId, true),
                              tooltip: name.trim().isEmpty
                                  ? (isEnglish ? 'Approve' : 'स्वीकार करें')
                                  : (isEnglish ? 'Approve request from $name' : '$name का अनुरोध स्वीकार करें'),
                            ),
                            IconButton(
                              icon: const Icon(Icons.cancel, color: ThemeConfig.error),
                              onPressed: reviewDisabled ? null : () => _reviewMemberRequest(userId, false),
                              tooltip: name.trim().isEmpty
                                  ? (isEnglish ? 'Reject' : 'अस्वीकार करें')
                                  : (isEnglish ? 'Reject request from $name' : '$name का अनुरोध अस्वीकार करें'),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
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
        style: TextStyle(color: color, fontSize: 9, fontWeight: FontWeight.bold),
      ),
    );
  }
}

class AddMemberDialog extends StatefulWidget {
  final String ownerUid;
  final int communityId;
  final bool isEnglish;
  final List<dynamic> existingMembers;
  final VoidCallback onMemberAdded;

  const AddMemberDialog({
    super.key,
    required this.ownerUid,
    required this.communityId,
    required this.isEnglish,
    required this.existingMembers,
    required this.onMemberAdded,
  });

  @override
  State<AddMemberDialog> createState() => _AddMemberDialogState();
}

class _AddMemberDialogState extends State<AddMemberDialog> {
  bool get isOwner => FirebaseAuth.instance.currentUser?.uid == widget.ownerUid;

  List<dynamic> _users = [];
  bool _isLoading = false;
  bool _isAdding = false;

  int _page = 0;
  bool _hasMore = false;
  String? _searchError;
  String _query = '';
  CancelToken? _activeSearch;

  @override
  void dispose() {
    _activeSearch?.cancel();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _search("");
  }

  Future<void> _search(
    String input, {
    int page = 1,
    bool debounce = false,
  }) async {
    if (!isOwner) return;
    if (page > 1 && (_isLoading || !_hasMore || page != _page + 1)) return;
    final query = input.trim();
    if (debounce && query == _query) return;
    _activeSearch?.cancel();
    final token = CancelToken();
    _activeSearch = token;
    setState(() {
      if (page == 1) {
        _users = [];
        _page = 0;
        _hasMore = false;
      }
      _query = query;
      _isLoading = true;
      _searchError = null;
    });
    if (debounce && query.isNotEmpty) {
      await Future<void>.delayed(const Duration(milliseconds: 300));
      if (!mounted || !isOwner || token.isCancelled) return;
    }
    try {
      final response = await ApiClient().dio.get(
        '/api/v1/users/',
        options: ApiClient.forUser(widget.ownerUid),
        cancelToken: token,
        queryParameters: {
          'page': page,
          if (query.isNotEmpty) 'search': query,
        },
      );
      if (!mounted || !isOwner || token.isCancelled) return;
      final users = response.data['items'] as List<dynamic>;
      final totalPages = response.data['total_pages'] as int;
      setState(() {
        final seen = _users.map((user) => user['id'] as int).toSet();
        _users.addAll(users.where((user) => seen.add(user['id'] as int)));
        _page = page;
        _hasMore = page < totalPages;
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted || !isOwner || token.isCancelled) return;
      setState(() {
        _searchError = apiFailureReason(error, widget.isEnglish) ??
            (widget.isEnglish
                ? 'Could not load users.'
                : 'उपयोगकर्ताओं को लोड नहीं किया जा सका।');
        _isLoading = false;
      });
    }
  }

  Widget _buildSearchError() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(_searchError!),
        TextButton(
          onPressed: () => _search(_query, page: _page + 1),
          child: Text(widget.isEnglish ? 'Retry' : 'फिर कोशिश करें'),
        ),
      ],
    );
  }

  Future<void> _addMember(int userId) async {
    if (!isOwner || _isAdding) return;
    setState(() => _isAdding = true);
    try {
      final response = await ApiClient().dio.post(
        '/api/v1/communities/${widget.communityId}/members',
        options: ApiClient.forUser(widget.ownerUid),
        data: {'user_id': userId, 'role': 'member'},
      );
      if (!mounted || !isOwner) return;
      if (response.data?['success'] != true) {
        throw StateError('Add member did not succeed');
      }
      // All four outcomes return success. The API exposes only a message.
      final feedback = switch (response.data['message']) {
        'इस उपयोगकर्ता के लिए आमंत्रण अनुरोध पहले से ही लंबित है।' => widget.isEnglish
            ? 'An invitation is already pending for this user.'
            : 'इस उपयोगकर्ता के लिए आमंत्रण अनुरोध पहले से ही लंबित है।',
        'उपयोगकर्ता पहले से ही इस समुदाय का सदस्य है।' => widget.isEnglish
            ? 'This user is already a member of this community.'
            : 'उपयोगकर्ता पहले से ही इस समुदाय का सदस्य है।',
        'सदस्यता आमंत्रण अनुरोध एडमिन की स्वीकृति के लिए भेजा गया है।' =>
          widget.isEnglish
              ? 'Invitation sent for admin approval.'
              : 'आमंत्रण एडमिन की स्वीकृति के लिए भेजा गया है।',
        'सदस्य को सफलतापूर्वक जोड़ दिया गया है।' => widget.isEnglish
            ? 'Member added successfully!'
            : 'सदस्य को सफलतापूर्वक जोड़ा गया!',
        _ => widget.isEnglish ? 'Request submitted.' : 'अनुरोध भेज दिया गया है।',
      };
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(backgroundColor: Colors.green, content: Text(feedback)),
      );
      Navigator.pop(context);
      widget.onMemberAdded();
    } catch (e) {
      if (!mounted || !isOwner) return;
      setState(() => _isAdding = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(apiErrorMessage(context, e))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final dialog = AlertDialog(
      scrollable: true,
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Text(widget.isEnglish ? 'Add Community Member' : 'सदस्य जोड़ें'),
      content: SizedBox(
        width: double.maxFinite,
        height: 400,
        child: Column(
          children: [
            TextField(
              minLines: 1,
              maxLines: 2,
              keyboardType: TextInputType.text,
              inputFormatters: [FilteringTextInputFormatter.singleLineFormatter],
              textInputAction: TextInputAction.done,
              decoration: InputDecoration(
                hintMaxLines: 2,
                hintText: widget.isEnglish ? 'Search user...' : 'उपयोगकर्ता खोजें...',
                prefixIcon: const Icon(Icons.search),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                contentPadding: const EdgeInsets.symmetric(vertical: 0),
              ),
              enabled: !_isAdding,
              onChanged: (input) => _search(input, debounce: true),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: _isLoading && _users.isEmpty
                  ? const Center(child: CircularProgressIndicator())
                  : _users.isEmpty
                      ? Center(
                          child: SingleChildScrollView(
                            child: _searchError != null
                                ? _buildSearchError()
                                : Text(widget.isEnglish
                                    ? 'No users found.'
                                    : 'कोई उपयोगकर्ता नहीं मिला।'),
                          ),
                        )
                      : ListView.builder(
                          itemCount: _users.length + (_hasMore ? 1 : 0),
                          itemBuilder: (context, index) {
                            if (index == _users.length) {
                              if (_searchError != null) return _buildSearchError();
                              if (_isLoading) return const LinearProgressIndicator();
                              return TextButton(
                                onPressed: () => _search(_query, page: _page + 1),
                                child: Text(widget.isEnglish ? 'Load more' : 'और दिखाएँ'),
                              );
                            }
                            final u = _users[index];
                            final isAlreadyMember = widget.existingMembers.any((m) => m['user_id'] == u['id']);

                            final stack = MediaQuery.sizeOf(context).width < 360 ||
                                MediaQuery.textScalerOf(context).scale(11) > 14;
                            final action = isAlreadyMember
                                ? Text(
                                    widget.isEnglish ? 'Joined' : 'शामिल है',
                                    style: const TextStyle(color: ThemeConfig.textHint, fontSize: 12),
                                  )
                                : ElevatedButton(
                                    onPressed: _isAdding ? null : () => _addMember(u['id']),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: ThemeConfig.primary,
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                                      minimumSize: Size.zero,
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                                    ),
                                    child: Text(
                                      widget.isEnglish ? 'Add' : 'जोड़ें',
                                      style: const TextStyle(fontSize: 11, color: Colors.white),
                                    ),
                                  );

                            return ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: _memberAvatar(u['profile_photo_url']),
                              title: Text(u['full_name'] ?? ''),
                              subtitle: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(u['district'] ?? ''),
                                  if (stack) action,
                                ],
                              ),
                              trailing: stack ? null : action,
                            );
                          },
                        ),
            ),
          ],
        ),
      ),
      actions: [
        if (_isAdding)
          SizedBox.square(
            dimension: 18,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              semanticsLabel: widget.isEnglish
                  ? 'Adding member'
                  : 'सदस्य जोड़ा जा रहा है',
            ),
          ),
        TextButton(
          onPressed: _isAdding ? null : () => Navigator.pop(context),
          child: Text(widget.isEnglish ? 'Cancel' : 'रद्द करें'),
        ),
      ],
    );
    return PopScope(canPop: !_isAdding, child: dialog);
  }
}
