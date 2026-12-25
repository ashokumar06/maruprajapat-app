import 'package:flutter/material.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../config/theme_config.dart';
import '../widgets/directory_app_bar.dart';
import '../../services/api_client.dart';
import '../../services/api_error.dart';
import '../../models/user_model.dart';
import '../../providers/auth_provider.dart';
import '../widgets/directory_avatar.dart';
import '../forms/form_validation.dart' show normalizeDevanagariDigits;

class AllPeopleScreen extends StatefulWidget {
  const AllPeopleScreen({super.key});

  @override
  State<AllPeopleScreen> createState() => _AllPeopleScreenState();
}

class _AllPeopleScreenState extends State<AllPeopleScreen> {
  late final String? _uid;

  @override
  void initState() {
    super.initState();
    _uid = context.read<AuthProvider>().firebaseUser?.uid;
  }

  @override
  Widget build(BuildContext context) {
    final uid = _uid;
    if (uid == null || context.watch<AuthProvider>().firebaseUser?.uid != uid) {
      return Scaffold(appBar: AppBar());
    }
    return _PeopleDirectory(uid);
  }
}

class _PeopleDirectory extends StatefulWidget {
  const _PeopleDirectory(this.uid);

  final String uid;

  @override
  State<_PeopleDirectory> createState() => _PeopleDirectoryState();
}

class _PeopleDirectoryState extends State<_PeopleDirectory> {
  bool get _isCurrent =>
      mounted && context.read<AuthProvider>().firebaseUser?.uid == widget.uid;

  bool get _canManage {
    if (!_isCurrent) return false;
    final user = context.read<AuthProvider>().currentUserModel;
    return user != null && user.uid == widget.uid && user.role == 'superadmin';
  }

  final List<UserModel> _people = [];
  bool _isLoading = false;
  String? _loadError;
  bool _retryRefresh = false;
  int _page = 1;
  int _requestId = 0;
  CancelToken? _activeRead;
  bool _hasMore = true;
  String _searchQuery = "";
  final ScrollController _scrollController = ScrollController();
  final TextEditingController _searchController = TextEditingController();
  final _searchFocus = FocusNode();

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
    _activeRead?.cancel();
    _scrollController.dispose();
    _searchController.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  // Preserve PATCH responses that arrive after the active directory read starts.
  final Map<int, UserModel> _editsDuringFetch = {};

  Future<void> _fetchPeople({
    bool refresh = false,
    bool debounce = false,
  }) async {
    if (!_isCurrent || (_isLoading && !refresh)) return;
    final requestId = ++_requestId;
    _activeRead?.cancel();
    _activeRead = null;
    _editsDuringFetch.clear();
    final page = refresh ? 1 : _page;
    final search = _searchQuery.trim();
    setState(() {
      _isLoading = true;
      _loadError = null;
    });

    try {
      if (debounce && search.isNotEmpty) {
        await Future<void>.delayed(const Duration(milliseconds: 300));
        if (!_isCurrent || requestId != _requestId) return;
      }
      _activeRead = CancelToken();
      final client = ApiClient().dio;
      final response = await client.get(
        '/api/v1/users/',
        options: ApiClient.forUser(widget.uid),
        cancelToken: _activeRead,
        queryParameters: {
          'page': page,
          'per_page': 20,
          if (search.isNotEmpty) 'search': search,
        },
      );

      if (!_isCurrent || requestId != _requestId) return;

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
      if (!_isCurrent || requestId != _requestId) return;
      setState(() {
        _loadError = apiErrorText(error, isEnglish: _isEnglish);
        _retryRefresh = refresh;
      });
    } finally {
      if (mounted && requestId == _requestId) {
        _activeRead = null;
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
    _fetchPeople(refresh: true, debounce: true);
  }

  Future<void> _copyNumber(String rawNumber) async {
    final number = normalizeDevanagariDigits(rawNumber);
    if (!mounted || !_isCurrent) return;
    try {
      await Clipboard.setData(ClipboardData(text: number));
    } on PlatformException {
      if (!mounted || !_isCurrent || ModalRoute.of(context)?.isCurrent != true) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          scrollable: true,
          title: Text(_text('Could not copy number.', 'नंबर कॉपी नहीं हो सका।')),
          content: SelectableText(number),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(_text('Close', 'बंद करें')),
            ),
          ],
        ),
      );
      return;
    }
    if (!mounted || !_isCurrent) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(_text('Number copied.', 'नंबर कॉपी किया गया।'))),
    );
  }

  bool get _isEnglish => Localizations.localeOf(context).languageCode == 'en';

  String _text(String english, String hindi) => _isEnglish ? english : hindi;

  String _getRoleLabel(String role) {
    switch (role) {
      case 'superadmin':
        return _text('Super admin', 'सुपर व्यवस्थापक');
      case 'admin':
        return _text('Admin', 'व्यवस्थापक');
      case 'member':
        return _text('Member', 'सदस्य');
      case 'guest':
      default:
        return _text('Guest', 'अतिथि (Guest)');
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
    if (!_canManage || role == person.role || _busyIds.contains(person.id)) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busyIds.add(person.id));
    try {
      final res = await ApiClient().dio.patch(
        '/api/v1/users/${person.id}/role',
        options: ApiClient.forUser(widget.uid),
        data: {'role': role},
      );
      if (!_isCurrent) return;
      _replacePerson(person, res.data);
      messenger.showSnackBar(
        SnackBar(content: Text('${_text('Role changed to', 'भूमिका बदली गई')}: ${_getRoleLabel(role)}')),
      );
    } catch (e) {
      if (!_isCurrent) return;
      messenger.showSnackBar(
        SnackBar(content: Text(_errorDetail(e, _text('Could not change role.', 'भूमिका बदलने में विफल')))),
      );
    } finally {
      if (mounted) setState(() => _busyIds.remove(person.id));
    }
  }

  Future<void> _toggleBan(UserModel person) async {
    if (!_canManage || _busyIds.contains(person.id)) return;
    final ban = !person.isBanned;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Text(ban ? _text('Ban this user?', 'उपयोगकर्ता को प्रतिबंधित करें?') : _text('Unban this user?', 'प्रतिबंध हटाएं?')),
        content: Text(person.fullName.isNotEmpty ? person.fullName : _text('Unnamed', 'अनाम')),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(_text('Cancel', 'रद्द करें')),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(ban ? _text('Ban', 'प्रतिबंधित करें') : _text('Unban', 'प्रतिबंध हटाएं')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted || !_canManage || _busyIds.contains(person.id)) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busyIds.add(person.id));
    try {
      final res = await ApiClient().dio.patch(
        '/api/v1/users/${person.id}/ban',
        options: ApiClient.forUser(widget.uid),
        data: {'is_banned': ban},
      );
      if (!_isCurrent) return;
      _replacePerson(person, res.data);
      messenger.showSnackBar(
        SnackBar(content: Text(ban ? _text('User banned', 'उपयोगकर्ता प्रतिबंधित किया गया') : _text('User unbanned', 'प्रतिबंध हटाया गया'))),
      );
    } catch (e) {
      if (!_isCurrent) return;
      messenger.showSnackBar(
        SnackBar(content: Text(_errorDetail(e, _text('Could not update ban status.', 'प्रतिबंध बदलने में विफल')))),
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
      tooltip: _text('Manage', 'प्रबंधन'),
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
            child: Text(_getRoleLabel(r)),
          ),
        const PopupMenuDivider(),
        PopupMenuItem<String>(
          value: 'ban',
          child: Text(person.isBanned ? _text('Unban', 'प्रतिबंध हटाएं') : _text('Ban', 'प्रतिबंधित करें')),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final currentUser = context.watch<AuthProvider>().currentUserModel;
    final isSuperadmin = _canManage;
    return Scaffold(
      backgroundColor: ThemeConfig.background,
      appBar: directoryAppBar(
        context,
        _text('All Profiles', 'सभी प्रोफाइल (All Profiles)'),
        backgroundColor: Colors.transparent,
      ),
      body: Column(
        children: [
          // Search Field
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: TextField(
              minLines: 1,
              maxLines: 2,
              keyboardType: TextInputType.text,
              inputFormatters: [FilteringTextInputFormatter.singleLineFormatter],
              textInputAction: TextInputAction.done,
              controller: _searchController,
              focusNode: _searchFocus,
              onChanged: _onSearch,
              decoration: InputDecoration(
                hintMaxLines: 6,
                hintText: _text('Search by name or email...', 'नाम या ईमेल खोजें...'),
                hintStyle: const TextStyle(color: ThemeConfig.textHint),
                prefixIcon: const Icon(Icons.search, color: ThemeConfig.textHint),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        tooltip: _text('Clear search', 'खोज साफ़ करें'),
                        icon: const Icon(Icons.clear, color: ThemeConfig.textHint),
                        onPressed: () {
                          _searchController.clear();
                          _searchFocus.requestFocus();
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
                        Center(child: Text(_text('No profiles found.', 'कोई प्रोफाइल नहीं मिली।'), style: const TextStyle(color: ThemeConfig.textSecondary))),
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
                                child: Text(_text('Try again', 'फिर से कोशिश करें')),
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
                        final name = person.fullName.trim().isEmpty
                            ? _text('Unnamed', 'अनाम')
                            : person.fullName.trim();
                        return Container(
                          decoration: const BoxDecoration(
                            border: Border(bottom: BorderSide(color: ThemeConfig.divider, width: 1.0)),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 16.0),
                            child: Row(
                              children: [
                                // Avatar
                                DirectoryAvatar(person.profilePhotoUrl),
                                const SizedBox(width: 12),

                                // Details
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Wrap(
                                        spacing: 8,
                                        runSpacing: 4,
                                        crossAxisAlignment: WrapCrossAlignment.center,
                                        children: [
                                          Text(
                                            name,
                                            style: const TextStyle(
                                              fontSize: 16,
                                              fontWeight: FontWeight.bold,
                                              color: ThemeConfig.textPrimary,
                                            ),
                                          ),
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
                                        Text(
                                          _text('Banned', 'प्रतिबंधित'),
                                          style: const TextStyle(fontSize: 11, color: ThemeConfig.error, fontWeight: FontWeight.bold),
                                        ),
                                      const SizedBox(height: 4),
                                      Text(
                                        '${_text('Gotra', 'गोत्र')}: ${person.gotra.isNotEmpty ? person.gotra : _text('Unavailable', 'अप्राप्य')}',
                                        style: const TextStyle(fontSize: 13, color: ThemeConfig.textSecondary),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '${_text('Location', 'स्थान')}: ${person.village.isNotEmpty ? person.village : _text('Unavailable', 'अप्राप्य')}, ${person.district.isNotEmpty ? person.district : _text('Unavailable', 'अप्राप्य')}',
                                        style: const TextStyle(fontSize: 12, color: ThemeConfig.textHint),
                                      ),
                                    ],
                                  ),
                                ),

                                // Phone Action
                                if (person.contactNumber.isNotEmpty)
                                  IconButton(
                                    tooltip: _text(
                                      'Show contact number for $name',
                                      '$name का संपर्क नंबर दिखाएँ',
                                    ),
                                    icon: const Icon(Icons.phone, color: ThemeConfig.success),
                                    onPressed: () {
                                      final messenger = ScaffoldMessenger.of(context);
                                      messenger.showSnackBar(
                                        SnackBar(
                                          content: Text('${_text('Contact number', 'संपर्क नंबर')}: ${person.contactNumber}'),
                                          action: SnackBarAction(
                                            label: _text('Copy', 'कॉपी करें'),
                                            textColor: Colors.white,
                                            onPressed: () => _copyNumber(person.contactNumber),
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
