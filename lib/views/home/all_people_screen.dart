import 'package:flutter/material.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../config/theme_config.dart';
import '../../services/api_client.dart';
import '../../services/api_error.dart';
import '../../models/user_model.dart';
import '../../providers/auth_provider.dart';

class AllPeopleScreen extends StatefulWidget {
  const AllPeopleScreen({super.key});

  @override
  State<AllPeopleScreen> createState() => _AllPeopleScreenState();
}

class _AllPeopleScreenState extends State<AllPeopleScreen> {
  final List<UserModel> _people = [];
  bool _isLoading = false;
  String? _loadError;
  bool _retryRefresh = false;
  int _page = 1;
  int _requestId = 0;
  bool _hasMore = true;
  String _searchQuery = "";
  final ScrollController _scrollController = ScrollController();
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _fetchPeople();
    _scrollController.addListener(() {
      if (_scrollController.position.pixels >= _scrollController.position.maxScrollExtent - 200) {
        if (!_isLoading && _loadError == null && _hasMore) {
          _fetchPeople();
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

  // Preserve PATCH responses that arrive after the active directory read starts.
  final Map<int, UserModel> _editsDuringFetch = {};

  Future<void> _fetchPeople({bool refresh = false}) async {
    if (_isLoading && !refresh) return;
    final requestId = ++_requestId;
    _editsDuringFetch.clear();
    final page = refresh ? 1 : _page;
    final search = _searchQuery.trim();
    setState(() {
      _isLoading = true;
      _loadError = null;
    });

    try {
      final client = ApiClient().dio;
      final response = await client.get(
        '/api/v1/users/',
        queryParameters: {
          'page': page,
          'per_page': 20,
          if (search.isNotEmpty) 'search': search,
        },
      );

      if (!mounted || requestId != _requestId) return;

      final data = response.data;
      if (response.statusCode != 200 || data == null || data['success'] != true) {
        throw StateError('Directory request failed');
      }

      final List items = data['items'] ?? [];
      final int totalPages = data['total_pages'] ?? 1;
      final people = items.map((item) => UserModel.fromJson(
        item,
        item['firebase_uid'] ?? item['id']?.toString() ?? '',
      )).toList();
      setState(() {
        if (refresh) _people.clear();
        final seen = _people.map((user) => user.id).toSet();
        for (final user in people) {
          if (seen.add(user.id)) {
            _people.add(_editsDuringFetch[user.id] ?? user);
          }
        }
        _page = page + 1;
        _hasMore = _page <= totalPages;
      });
    } catch (error) {
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _loadError = apiErrorText(error);
        _retryRefresh = refresh;
      });
    } finally {
      if (mounted && requestId == _requestId) {
        _editsDuringFetch.clear();
        setState(() => _isLoading = false);
      }
    }
  }

  void _onSearch(String val) {
    setState(() {
      _searchQuery = val;
      _people.clear();
      _page = 1;
      _hasMore = true;
    });
    _fetchPeople(refresh: true);
  }

  String _getRoleLabel(String role) {
    switch (role) {
      case 'admin':
      case 'superadmin':
        return 'व्यवस्थापक';
      case 'member':
        return 'सदस्य';
      case 'guest':
      default:
        return 'अतिथि (Guest)';
    }
  }

  Color _getRoleColor(String role) {
    switch (role) {
      case 'admin':
      case 'superadmin':
        return ThemeConfig.primary;
      case 'member':
        return ThemeConfig.success;
      case 'guest':
      default:
        return ThemeConfig.textSecondary;
    }
  }

  static const _roles = ['guest', 'member', 'admin', 'superadmin'];
  final Set<int> _busyIds = {};

  void _replacePerson(UserModel old, dynamic json) {
    if (json is! Map) throw StateError('Bad response');
    final updated = UserModel.fromJson(Map<String, dynamic>.from(json), old.uid);
    if (_isLoading) _editsDuringFetch[old.id] = updated;
    final i = _people.indexWhere((p) => p.id == old.id);
    if (i >= 0) setState(() => _people[i] = updated);
  }

  String _errorDetail(Object e, String fallback) {
    if (e is DioException) {
      final data = e.response?.data;
      if (data is Map && data['detail'] is String) return data['detail'] as String;
    }
    return fallback;
  }

  Future<void> _changeRole(UserModel person, String role) async {
    if (role == person.role || _busyIds.contains(person.id)) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busyIds.add(person.id));
    try {
      final res = await ApiClient().dio.patch(
        '/api/v1/users/${person.id}/role',
        data: {'role': role},
      );
      if (!mounted) return;
      _replacePerson(person, res.data);
      messenger.showSnackBar(
        SnackBar(content: Text('भूमिका बदली गई: ${_getRoleLabel(role)}')),
      );
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text(_errorDetail(e, 'भूमिका बदलने में विफल'))),
      );
    } finally {
      if (mounted) setState(() => _busyIds.remove(person.id));
    }
  }

  Future<void> _toggleBan(UserModel person) async {
    if (_busyIds.contains(person.id)) return;
    final ban = !person.isBanned;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ban ? 'उपयोगकर्ता को प्रतिबंधित करें?' : 'प्रतिबंध हटाएं?'),
        content: Text(person.fullName.isNotEmpty ? person.fullName : 'अनाम'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('रद्द करें'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(ban ? 'प्रतिबंधित करें' : 'प्रतिबंध हटाएं'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busyIds.add(person.id));
    try {
      final res = await ApiClient().dio.patch(
        '/api/v1/users/${person.id}/ban',
        data: {'is_banned': ban},
      );
      if (!mounted) return;
      _replacePerson(person, res.data);
      messenger.showSnackBar(
        SnackBar(content: Text(ban ? 'उपयोगकर्ता प्रतिबंधित किया गया' : 'प्रतिबंध हटाया गया')),
      );
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text(_errorDetail(e, 'प्रतिबंध बदलने में विफल'))),
      );
    } finally {
      if (mounted) setState(() => _busyIds.remove(person.id));
    }
  }

  Widget _adminMenu(UserModel person) {
    if (_busyIds.contains(person.id)) {
      return const Padding(
        padding: EdgeInsets.all(12),
        child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
      );
    }
    return PopupMenuButton<String>(
      tooltip: 'प्रबंधन',
      onSelected: (value) {
        if (value == 'ban') {
          _toggleBan(person);
        } else {
          _changeRole(person, value);
        }
      },
      itemBuilder: (_) => [
        for (final r in _roles)
          CheckedPopupMenuItem<String>(
            value: r,
            checked: person.role == r,
            child: Text(r == 'superadmin' ? 'सुपर व्यवस्थापक' : _getRoleLabel(r)),
          ),
        const PopupMenuDivider(),
        PopupMenuItem<String>(
          value: 'ban',
          child: Text(person.isBanned ? 'प्रतिबंध हटाएं' : 'प्रतिबंधित करें'),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final currentUser = context.watch<AuthProvider>().currentUserModel;
    final isSuperadmin = currentUser?.role == 'superadmin';
    return Scaffold(
      backgroundColor: ThemeConfig.background,
      appBar: AppBar(
        title: const Text('सभी प्रोफाइल (All Profiles)', style: TextStyle(color: ThemeConfig.textPrimary, fontWeight: FontWeight.bold)),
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
                hintText: 'नाम या ईमेल खोजें...',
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

          // People List
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => _fetchPeople(refresh: true),
              child: _people.isEmpty && !_isLoading && _loadError == null
                  ? ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.all(16),
                      children: [
                        const Center(child: Text('कोई प्रोफाइल नहीं मिली।', style: TextStyle(color: ThemeConfig.textSecondary))),
                      ],
                    )
                  : ListView.builder(
                      physics: const AlwaysScrollableScrollPhysics(),
                      controller: _scrollController,
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      itemCount: _people.length + (_hasMore || _isLoading || _loadError != null ? 1 : 0),
                      itemBuilder: (context, index) {
                        final error = _loadError;
                        final showErrorFirst = error != null && _retryRefresh;
                        if (error != null &&
                            index == (showErrorFirst ? 0 : _people.length)) {
                          return Column(
                            children: [
                              Text(error, textAlign: TextAlign.center),
                              TextButton(
                                onPressed: () => _fetchPeople(refresh: _retryRefresh),
                                child: const Text('फिर से कोशिश करें'),
                              ),
                            ],
                          );
                        }
                        if (index == _people.length && !showErrorFirst) {
                          if (!_isLoading) {
                            final isEnglish = Localizations.localeOf(context).languageCode == 'en';
                            return Center(
                              child: TextButton(
                                onPressed: () => _fetchPeople(),
                                child: Text(isEnglish ? 'Load more' : 'और लोड करें'),
                              ),
                            );
                          }
                          return const Padding(
                            padding: EdgeInsets.all(16.0),
                            child: Center(child: CircularProgressIndicator(color: ThemeConfig.primary)),
                          );
                        }

                        final person = _people[showErrorFirst ? index - 1 : index];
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
                                  backgroundImage: person.profilePhotoUrl.isNotEmpty
                                      ? NetworkImage(person.profilePhotoUrl)
                                      : null,
                                  child: person.profilePhotoUrl.isEmpty
                                      ? const Icon(Icons.person, size: 30, color: Colors.white)
                                      : null,
                                ),
                                const SizedBox(width: 12),

                                // Details
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Text(
                                            person.fullName.isNotEmpty ? person.fullName : 'अनाम',
                                            style: const TextStyle(
                                              fontSize: 16,
                                              fontWeight: FontWeight.bold,
                                              color: ThemeConfig.textPrimary,
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: _getRoleColor(person.role).withOpacity(0.1),
                                              borderRadius: BorderRadius.circular(4),
                                            ),
                                            child: Text(
                                              _getRoleLabel(person.role),
                                              style: TextStyle(color: _getRoleColor(person.role), fontSize: 10, fontWeight: FontWeight.bold),
                                            ),
                                          ),
                                        ],
                                      ),
                                      if (person.isBanned)
                                        const Text(
                                          'प्रतिबंधित',
                                          style: TextStyle(fontSize: 11, color: ThemeConfig.error, fontWeight: FontWeight.bold),
                                        ),
                                      const SizedBox(height: 4),
                                      Text(
                                        'गोत्र: ${person.gotra.isNotEmpty ? person.gotra : 'अप्राप्य'}',
                                        style: const TextStyle(fontSize: 13, color: ThemeConfig.textSecondary),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        'स्थान: ${person.village.isNotEmpty ? person.village : 'अप्राप्य'}, ${person.district.isNotEmpty ? person.district : 'अप्राप्य'}',
                                        style: const TextStyle(fontSize: 12, color: ThemeConfig.textHint),
                                      ),
                                    ],
                                  ),
                                ),

                                // Phone Action
                                if (person.contactNumber.isNotEmpty)
                                  IconButton(
                                    icon: const Icon(Icons.phone, color: ThemeConfig.success),
                                    onPressed: () {
                                      final messenger = ScaffoldMessenger.of(context);
                                      messenger.showSnackBar(
                                        SnackBar(
                                          content: Text('संपर्क नंबर: ${person.contactNumber}'),
                                          action: SnackBarAction(
                                            label: 'कॉपी करें',
                                            textColor: Colors.white,
                                            onPressed: () async {
                                              var message = 'नंबर कॉपी किया गया।';
                                              try {
                                                await Clipboard.setData(
                                                  ClipboardData(text: person.contactNumber),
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
                                if (isSuperadmin && currentUser != null && person.id != currentUser.id)
                                  _adminMenu(person),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
