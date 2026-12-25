import 'package:dio/dio.dart' show CancelToken;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../config/theme_config.dart';
import '../widgets/directory_app_bar.dart';
import '../../services/api_client.dart';
import '../../services/api_error.dart';
import '../../models/user_model.dart';
import '../../providers/auth_provider.dart';
import '../widgets/directory_avatar.dart';
import '../forms/form_validation.dart';

class MembersListScreen extends StatelessWidget {
  final String initialQuery;
  const MembersListScreen({super.key, this.initialQuery = ''});

  @override
  Widget build(BuildContext context) {
    final uid = context.select(_directoryUid);
    if (uid != null) {
      return _MembersList(key: ValueKey(uid), uid: uid, initialQuery: initialQuery);
    }

    final isEnglish = Localizations.localeOf(context).languageCode == 'en';
    return Scaffold(
      backgroundColor: ThemeConfig.background,
      appBar: directoryAppBar(
        context,
        isEnglish ? 'Members' : 'सदस्य सूची',
        backgroundColor: Colors.transparent,
      ),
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

String? _directoryUid(AuthProvider auth) {
  final user = auth.firebaseUser;
  return user == null || user.isAnonymous ? null : user.uid;
}

bool _canContact(AuthProvider auth, String uid) {
  final profile = auth.currentUserModel;
  return _directoryUid(auth) == uid &&
      profile != null &&
      profile.uid == uid &&
      const {'member', 'admin', 'superadmin'}.contains(profile.role);
}

class _MembersList extends StatefulWidget {
  final String initialQuery;
  final String uid;
  const _MembersList({super.key, required this.uid, this.initialQuery = ''});

  @override
  State<_MembersList> createState() => _MembersListScreenState();
}

class _MembersListScreenState extends State<_MembersList> {
  final List<UserModel> _members = [];
  bool _isLoading = false;
  String? _loadError;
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
    final initial = widget.initialQuery.trim();
    if (initial.isNotEmpty) {
      _searchQuery = initial;
      _searchController.text = initial;
    }
    _fetchMembers();
    _scrollController.addListener(() {
      if (_scrollController.position.pixels >= _scrollController.position.maxScrollExtent - 200) {
        if (!_isLoading && _loadError == null && _hasMore) {
          _fetchMembers();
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

  Future<void> _fetchMembers({
    bool refresh = false,
    bool debounce = false,
  }) async {
    if (_isLoading && !refresh) return;
    final requestId = ++_requestId;
    _activeRead?.cancel();
    _activeRead = null;
    final page = refresh ? 1 : _page;
    final search = _searchQuery.trim();
    final previousError = _loadError;
    setState(() {
      _isLoading = true;
      _loadError = null;
    });

    try {
      if (debounce && search.isNotEmpty) {
        await Future<void>.delayed(const Duration(milliseconds: 300));
        if (!mounted || requestId != _requestId) return;
      }
      _activeRead = CancelToken();
      final client = ApiClient().dio;
      final response = await client.get(
        '/api/v1/users/public',
        options: ApiClient.forUser(widget.uid),
        cancelToken: _activeRead,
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
      final members = items.map((item) {
        final uid = item['firebase_uid'] ?? item['id']?.toString() ?? '';
        return UserModel.fromJson(item, uid);
      }).toList();

      setState(() {
        if (refresh) _members.clear();
        final seen = _members.map((user) => user.id).toSet();
        _members.addAll(members.where((user) => seen.add(user.id)));
        _page = page + 1;
        _hasMore = _page <= totalPages;
      });
    } catch (error) {
      if (!mounted || requestId != _requestId) return;
      final isEnglish = Localizations.localeOf(context).languageCode == 'en';
      final reason = apiFailureReason(error, isEnglish);
      if (refresh && _members.isNotEmpty) {
        setState(() => _loadError = previousError);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(reason ?? (isEnglish
                ? 'Could not refresh members.'
                : 'सदस्य सूची रीफ़्रेश नहीं हो सकी।')),
          ),
        );
      } else {
        setState(() {
          _page = page;
          _loadError = reason ?? (isEnglish
              ? 'Could not load members.'
              : 'सदस्य सूची लोड करने में विफल।');
        });
      }
    } finally {
      if (mounted && requestId == _requestId) {
        _activeRead = null;
        setState(() => _isLoading = false);
      }
    }
  }

  void _onSearch(String val) {
    setState(() {
      _searchQuery = val;
      _members.clear();
      _page = 1;
      _hasMore = true;
    });
    _fetchMembers(refresh: true, debounce: true);
  }

  Widget _buildRetry(BuildContext context) {
    final isEnglish = Localizations.localeOf(context).languageCode == 'en';
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          _loadError!,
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
    final isEnglish = Localizations.localeOf(context).languageCode == 'en';
    final unavailable = isEnglish ? 'Unavailable' : 'अप्राप्य';
    final isVerifiedMember = _canContact(context.watch<AuthProvider>(), widget.uid);

    return Scaffold(
      backgroundColor: ThemeConfig.background,
      appBar: directoryAppBar(
        context,
        isEnglish ? 'Members' : 'सदस्य सूची',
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
                hintText: isEnglish ? 'Search by name or gotra...' : 'सदस्य का नाम या गोत्र खोजें...',
                hintStyle: const TextStyle(color: ThemeConfig.textHint),
                prefixIcon: const Icon(Icons.search, color: ThemeConfig.textHint),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        tooltip: isEnglish ? 'Clear search' : 'खोज साफ़ करें',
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

          // Member List
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => _fetchMembers(refresh: true),
              child: _members.isEmpty && !_isLoading
                  ? ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.all(16),
                      children: [
                        Center(
                          child: _loadError != null
                              ? _buildRetry(context)
                              : Text(isEnglish ? 'No members found.' : 'कोई सदस्य नहीं मिला।', style: const TextStyle(color: ThemeConfig.textSecondary)),
                        ),
                      ],
                    )
                  : ListView.builder(
                      physics: const AlwaysScrollableScrollPhysics(),
                      controller: _scrollController,
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      itemCount: _members.length + (_hasMore || _isLoading ? 1 : 0),
                      itemBuilder: (context, index) {
                        if (index == _members.length) {
                          if (_loadError != null) return _buildRetry(context);
                          if (!_isLoading) {
                            return Center(
                              child: TextButton(
                                onPressed: () => _fetchMembers(),
                                child: Text(isEnglish ? 'Load more' : 'और लोड करें'),
                              ),
                            );
                          }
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
                                DirectoryAvatar(member.profilePhotoUrl),
                                const SizedBox(width: 12),

                                // Details
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        member.fullName.isNotEmpty ? member.fullName : (isEnglish ? 'Unnamed' : 'अनाम'),
                                        style: const TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.bold,
                                          color: ThemeConfig.textPrimary,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        '${isEnglish ? 'Gotra' : 'गोत्र'}: ${member.gotra.isNotEmpty ? member.gotra : unavailable}',
                                        style: const TextStyle(fontSize: 13, color: ThemeConfig.textSecondary),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '${isEnglish ? 'Location' : 'स्थान'}: ${member.village.isNotEmpty ? member.village : unavailable}, ${member.district.isNotEmpty ? member.district : unavailable}',
                                        style: const TextStyle(fontSize: 12, color: ThemeConfig.textHint),
                                      ),
                                    ],
                                  ),
                                ),

                                // Action Call / Info (Only show if current user is a verified member)
                                if (isVerifiedMember && member.contactNumber.isNotEmpty)
                                  IconButton(
                                    tooltip: member.fullName.trim().isEmpty
                                        ? (isEnglish ? 'Contact member' : 'सदस्य से संपर्क करें')
                                        : (isEnglish
                                            ? 'Contact ${member.fullName}'
                                            : '${member.fullName} से संपर्क करें'),
                                    icon: const Icon(Icons.phone, color: ThemeConfig.success),
                                    onPressed: () => _showContactSheet(context, widget.uid, member.contactNumber),
                                  ),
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

Future<void> _showContactSheet(BuildContext context, String uid, String phone) {
  bool allowed() => context.mounted && _canContact(context.read<AuthProvider>(), uid);
  if (!allowed()) return Future<void>.value();

  Widget guard(BuildContext routeContext, Widget child) {
    if (_canContact(routeContext.watch<AuthProvider>(), uid)) return child;
    return const SafeArea(
      child: Center(heightFactor: 1, child: Material(child: CloseButton())),
    );
  }

  final isEnglish = Localizations.localeOf(context).languageCode == 'en';
  final messenger = ScaffoldMessenger.of(context);
  final copyNumber = normalizeDevanagariDigits(phone);
  final dialNumber = memberDialNumber(phone);
  final number = dialNumber ?? '';
  String? whatsapp;
  if (RegExp(r'^(?:0|91)?[1-9]\d{9}$').hasMatch(number)) {
    whatsapp = '91${number.substring(number.length - 10)}';
  } else if (number.startsWith('+')) {
    whatsapp = number.substring(1);
  }

  Future<void> open(Uri uri) async {
    if (!allowed()) return;
    var ok = false;
    try {
      ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } on PlatformException {
      ok = false;
    }
    if (!ok && messenger.mounted) {
      messenger.showSnackBar(SnackBar(content: Text(isEnglish ? 'Could not open app.' : 'ऐप नहीं खुल सका।')));
    }
  }

  Future<void> copy() async {
    if (!allowed()) return;
    final message = isEnglish ? 'Number copied.' : 'नंबर कॉपी किया गया।';
    try {
      await Clipboard.setData(ClipboardData(text: copyNumber));
    } on PlatformException {
      if (!context.mounted || !allowed()) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => guard(dialogContext, AlertDialog(
          scrollable: true,
          title: Text(isEnglish ? 'Could not copy number.' : 'नंबर कॉपी नहीं हो सका।'),
          content: SelectableText(copyNumber),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(isEnglish ? 'Close' : 'बंद करें'),
            ),
          ],
        )),
      );
      return;
    }
    if (messenger.mounted) messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  return showModalBottomSheet<void>(
    context: context,
    builder: (sheetContext) => guard(sheetContext, SafeArea(
      child: ListView(
        shrinkWrap: true,
        padding: EdgeInsets.zero,
        children: [
          ListTile(title: Text(phone, style: const TextStyle(fontWeight: FontWeight.bold))),
          if (dialNumber != null)
            ListTile(
              leading: const Icon(Icons.call, color: ThemeConfig.success),
              title: Text(isEnglish ? 'Call' : 'कॉल करें'),
              onTap: () {
                Navigator.pop(sheetContext);
                open(Uri(scheme: 'tel', path: dialNumber));
              },
            ),
          if (whatsapp != null)
            ListTile(
              leading: const Icon(Icons.chat, color: ThemeConfig.success),
              title: const Text('WhatsApp'),
              onTap: () {
                Navigator.pop(sheetContext);
                open(Uri.parse('https://wa.me/$whatsapp'));
              },
            ),
          ListTile(
            leading: const Icon(Icons.copy),
            title: Text(isEnglish ? 'Copy number' : 'नंबर कॉपी करें'),
            onTap: () {
              Navigator.pop(sheetContext);
              copy();
            },
          ),
        ],
      ),
    )),
  );
}
