import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../config/theme_config.dart';
import '../../services/api_client.dart';
import '../../models/user_model.dart';
import '../../providers/auth_provider.dart';

class MembersListScreen extends StatelessWidget {
  const MembersListScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final isAnonymous = context.select(
      (AuthProvider auth) => auth.firebaseUser?.isAnonymous ?? false,
    );
    if (!isAnonymous) return const _MembersList();

    final isEnglish = Localizations.localeOf(context).languageCode == 'en';
    return Scaffold(
      backgroundColor: ThemeConfig.background,
      appBar: AppBar(title: Text(isEnglish ? 'Members' : 'सदस्य सूची')),
      body: Center(
        child: Text(
          isEnglish
              ? 'Sign in to view the member directory.'
              : 'सदस्य सूची देखने के लिए साइन इन करें।',
          textAlign: TextAlign.center,
        ),
      ),
    );
  }
}

class _MembersList extends StatefulWidget {
  const _MembersList();

  @override
  State<_MembersList> createState() => _MembersListScreenState();
}

class _MembersListScreenState extends State<_MembersList> {
  final List<UserModel> _members = [];
  bool _isLoading = false;
  bool _loadFailed = false;
  int _page = 1;
  int _requestId = 0;
  bool _hasMore = true;
  String _searchQuery = "";
  final ScrollController _scrollController = ScrollController();
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _fetchMembers();
    _scrollController.addListener(() {
      if (_scrollController.position.pixels >= _scrollController.position.maxScrollExtent - 200) {
        if (!_isLoading && !_loadFailed && _hasMore) {
          _fetchMembers();
        }
      }
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _fetchMembers({bool refresh = false}) async {
    final requestId = ++_requestId;
    setState(() {
      if (refresh) {
        _page = 1;
        _members.clear();
        _hasMore = true;
      }
      _isLoading = true;
      _loadFailed = false;
    });

    try {
      final client = ApiClient().dio;
      final response = await client.get(
        '/api/v1/users/public',
        queryParameters: {
          'page': _page,
          'per_page': 20,
          if (_searchQuery.isNotEmpty) 'search': _searchQuery,
        },
      );

      if (!mounted || requestId != _requestId) return;

      final data = response.data;
      if (response.statusCode != 200 || data == null || data['success'] != true) {
        setState(() => _loadFailed = true);
        return;
      }

      final List items = data['items'] ?? [];
      final int totalPages = data['total_pages'] ?? 1;
      final members = items.map((item) {
        final uid = item['firebase_uid'] ?? item['id']?.toString() ?? '';
        return UserModel.fromJson(item, uid);
      }).toList();

      setState(() {
        _members.addAll(members);
        _page++;
        _hasMore = _page <= totalPages;
      });
    } catch (_) {
      if (mounted && requestId == _requestId) {
        setState(() => _loadFailed = true);
      }
    } finally {
      if (mounted && requestId == _requestId) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _onSearch(String val) {
    setState(() {
      _searchQuery = val;
    });
    _fetchMembers(refresh: true);
  }

  Widget _buildRetry(BuildContext context) {
    final isEnglish = Localizations.localeOf(context).languageCode == 'en';
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          isEnglish
              ? 'Could not load members.'
              : 'सदस्य सूची लोड करने में विफल।',
          textAlign: TextAlign.center,
        ),
        TextButton(
          onPressed: () => _fetchMembers(),
          child: Text(isEnglish ? 'Retry' : 'फिर कोशिश करें'),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final currentUser = context.read<AuthProvider>().currentUserModel;
    final isVerifiedMember = currentUser != null &&
        (currentUser.role == 'member' ||
            currentUser.role == 'admin' ||
            currentUser.role == 'superadmin');

    return Scaffold(
      backgroundColor: ThemeConfig.background,
      appBar: AppBar(
        title: const Text('सदस्य सूची', style: TextStyle(color: ThemeConfig.textPrimary, fontWeight: FontWeight.bold)),
        backgroundColor: Colors.transparent,
        elevation: 0,
        iconTheme: const IconThemeData(color: ThemeConfig.textPrimary),
      ),
      body: Column(
        children: [
          // Search Field
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: TextField(
              controller: _searchController,
              onChanged: _onSearch,
              decoration: InputDecoration(
                hintText: 'सदस्य का नाम या गोत्र खोजें...',
                hintStyle: const TextStyle(color: ThemeConfig.textHint),
                prefixIcon: const Icon(Icons.search, color: ThemeConfig.textHint),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear, color: ThemeConfig.textHint),
                        onPressed: () {
                          _searchController.clear();
                          _onSearch("");
                        },
                      )
                    : null,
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

          // Member List
          Expanded(
            child: _members.isEmpty && !_isLoading
                ? Center(
                    child: _loadFailed
                        ? _buildRetry(context)
                        : const Text('कोई सदस्य नहीं मिला।', style: TextStyle(color: ThemeConfig.textSecondary)),
                  )
                : ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    itemCount: _members.length + (_hasMore ? 1 : 0),
                    itemBuilder: (context, index) {
                      if (index == _members.length) {
                        if (_loadFailed) return _buildRetry(context);
                        return const Padding(
                          padding: EdgeInsets.all(16.0),
                          child: Center(child: CircularProgressIndicator(color: ThemeConfig.primary)),
                        );
                      }

                      final member = _members[index];
                      return Container(
                        decoration: const BoxDecoration(
                          border: Border(bottom: BorderSide(color: ThemeConfig.divider, width: 1.0)),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 16.0),
                          child: Row(
                            children: [
                              // Avatar
                              CircleAvatar(
                                radius: 30,
                                backgroundColor: ThemeConfig.border,
                                backgroundImage: member.profilePhotoUrl.isNotEmpty
                                    ? NetworkImage(member.profilePhotoUrl)
                                    : null,
                                child: member.profilePhotoUrl.isEmpty
                                    ? const Icon(Icons.person, size: 30, color: Colors.white)
                                    : null,
                              ),
                              const SizedBox(width: 12),

                              // Details
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      member.fullName.isNotEmpty ? member.fullName : 'अनाम',
                                      style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold,
                                        color: ThemeConfig.textPrimary,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'गोत्र: ${member.gotra.isNotEmpty ? member.gotra : 'अप्राप्य'}',
                                      style: const TextStyle(fontSize: 13, color: ThemeConfig.textSecondary),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'स्थान: ${member.village.isNotEmpty ? member.village : 'अप्राप्य'}, ${member.district.isNotEmpty ? member.district : 'अप्राप्य'}',
                                      style: const TextStyle(fontSize: 12, color: ThemeConfig.textHint),
                                    ),
                                  ],
                                ),
                              ),

                              // Action Call / Info (Only show if current user is a verified member)
                              if (isVerifiedMember && member.contactNumber.isNotEmpty)
                                IconButton(
                                  icon: const Icon(Icons.phone, color: ThemeConfig.success),
                                  onPressed: () {
                                    final messenger = ScaffoldMessenger.of(context);
                                    messenger.showSnackBar(
                                      SnackBar(
                                        content: Text('संपर्क नंबर: ${member.contactNumber}'),
                                        action: SnackBarAction(
                                          label: 'कॉपी करें',
                                          textColor: Colors.white,
                                          onPressed: () async {
                                            var message = 'नंबर कॉपी किया गया।';
                                            try {
                                              await Clipboard.setData(
                                                ClipboardData(text: member.contactNumber),
                                              );
                                            } on PlatformException {
                                              message = 'नंबर कॉपी नहीं हो सका।';
                                            }
                                            if (messenger.mounted) {
                                              messenger.showSnackBar(
                                                SnackBar(content: Text(message)),
                                              );
                                            }
                                          },
                                        ),
                                      ),
                                    );
                                  },
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
