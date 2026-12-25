import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'community_category.dart';
import 'community_validation.dart';
import 'package:provider/provider.dart';
import '../forms/form_validation.dart';
import '../../config/theme_config.dart';
import '../../services/api_client.dart';
import '../../services/api_error.dart';
import '../../providers/auth_provider.dart';

class CreateCommunityScreen extends StatefulWidget {
  const CreateCommunityScreen({super.key});

  @override
  State<CreateCommunityScreen> createState() => _CreateCommunityScreenState();
}

class _CreateCommunityScreenState extends State<CreateCommunityScreen> {
  late final String? _uid;

  @override
  void initState() {
    super.initState();
    _uid = context.read<AuthProvider>().firebaseUser?.uid;
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final uid = _uid;
    if (uid == null || !_ownsDraft(auth, uid)) {
      return Scaffold(
        appBar: AppBar(),
        body: Center(
          child: Text(Localizations.localeOf(context).languageCode == 'en'
              ? 'Account changed. Reopen the community editor.'
              : 'खाता बदल गया है। समुदाय बनाने का फ़ॉर्म फिर से खोलें।'),
        ),
      );
    }
    return _CommunityEditor(uid);
  }
}

bool _ownsDraft(AuthProvider auth, String uid) =>
    auth.firebaseUser?.uid == uid && auth.currentUserModel?.uid == uid;

class _CommunityEditor extends StatefulWidget {
  const _CommunityEditor(this.uid);

  final String uid;

  @override
  State<_CommunityEditor> createState() => _CommunityEditorState();
}

class _CommunityEditorState extends State<_CommunityEditor> {
  bool get _active =>
      _ownsDraft(context.read<AuthProvider>(), widget.uid);

  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _descController = TextEditingController();
  final _locationController = TextEditingController();
  
  String? _selectedCategory;
  bool _isSubmitting = false;

  List<dynamic> _users = [];
  bool _isLoadingUsers = false;
  int _usersPage = 0;
  int _usersTotalPages = 0;
  Object? _usersError;
  int? _selectedAdminId;
  int? _initialAdminId;

  bool get _hasDraft =>
      _nameController.text.trim().isNotEmpty ||
      _descController.text.trim().isNotEmpty ||
      _locationController.text.trim().isNotEmpty ||
      _selectedCategory != null ||
      _selectedAdminId != _initialAdminId;

  Future<void> _onPop(bool didPop, Object? result) async {
    if (didPop || _isSubmitting) return;
    final english = Localizations.localeOf(context).languageCode == 'en';
    final discard = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        scrollable: true,
        title: Text(english ? 'Discard changes?' : 'बदलाव छोड़ें?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: Text(english ? 'Keep editing' : 'संपादन जारी रखें'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(english ? 'Discard' : 'छोड़ें'),
          ),
        ],
      ),
    );
    if (mounted && _active && discard == true) Navigator.pop(context, result);
  }

  @override
  void initState() {
    super.initState();
    _fetchUsers();
  }

  Future<void> _fetchUsers() async {
    if (!mounted || !_active || _isLoadingUsers || _isSubmitting) return;

    final page = _usersPage + 1;
    setState(() {
      _isLoadingUsers = true;
      _usersError = null;
    });
    try {
      final response = await ApiClient().dio.get(
        '/api/v1/users/',
        options: ApiClient.forUser(widget.uid),
        queryParameters: {'page': page, 'per_page': 100},
      );
      if (!mounted || !_active) return;
      final usersById = <int, dynamic>{
        for (final user in _users) user['id'] as int: user,
        for (final user in response.data['items'] as List)
          user['id'] as int: user,
      };
      final currentUser = context.read<AuthProvider>().currentUserModel;
      if (page == 1 && currentUser != null) {
        usersById.putIfAbsent(currentUser.id, () => {
              'id': currentUser.id,
              'full_name': currentUser.fullName,
              'gotra': currentUser.gotra,
            });
      }
      final totalPages = response.data['total_pages'] as int;
      setState(() {
        _users = usersById.values.toList();
        if (page == 1) {
          _initialAdminId = currentUser?.id;
          _selectedAdminId = _initialAdminId;
        }
        _usersPage = page;
        _usersTotalPages = totalPages;
      });
    } catch (error) {
      if (mounted && _active) setState(() => _usersError = error);
    } finally {
      if (mounted && _active) setState(() => _isLoadingUsers = false);
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descController.dispose();
    _locationController.dispose();
    super.dispose();
  }

  Future<void> _submitForm() async {
    if (!mounted || !_active || _isSubmitting) return;

    if (!validateAndRevealError(_formKey.currentState!) ||
        _selectedCategory == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(Localizations.localeOf(context).languageCode == 'en'
            ? 'Please fill all mandatory fields!'
            : 'कृपया सभी अनिवार्य क्षेत्र भरें!')),
      );
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      final response = await ApiClient().dio.post(
          '/api/v1/communities/', options: ApiClient.forUser(widget.uid), data: {
        'name': _nameController.text.trim(),
        'category': _selectedCategory,
        'description': _descController.text.trim(),
        'location': _locationController.text.trim().isNotEmpty ? _locationController.text.trim() : null,
        'logo_url': null,
        'admin_id': _selectedAdminId,
      });

      if (response.statusCode == 200 || response.statusCode == 201) {
        if (!mounted || !_active) return;
        final user = context.read<AuthProvider>().currentUserModel;
        final role = (user?.role ?? 'guest').toLowerCase();
        final isAdmin = role == 'admin' || role == 'superadmin';

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: Colors.green,
            content: Text(isAdmin
                ? (Localizations.localeOf(context).languageCode == 'en'
                    ? 'Community created successfully!'
                    : 'समुदाय सफलतापूर्वक बनाया गया!')
                : (Localizations.localeOf(context).languageCode == 'en'
                    ? 'Community request sent successfully! Admin approval required.'
                    : 'समुदाय निर्माण अनुरोध सफलतापूर्वक भेजा गया! एडमिन की स्वीकृति आवश्यक है।')),
          ),
        );
        Navigator.pop(context);
      }
    } catch (e) {
      if (!mounted || !_active) return;
      final isEnglish = Localizations.localeOf(context).languageCode == 'en';
      final response = e is DioException ? e.response : null;
      final data = response?.data;
      final isDuplicateName = response?.statusCode == 400 &&
          data is Map<String, dynamic> &&
          data['detail'] == 'इस नाम का समुदाय पहले से मौजूद है।';
      final message = isDuplicateName
          ? (isEnglish
              ? 'A community with this name already exists. Choose a different name.'
              : 'इस नाम का समुदाय पहले से मौजूद है। कोई दूसरा नाम चुनें।')
          : apiFailureReason(e, isEnglish) ??
              (isEnglish
                  ? 'Could not submit your community. Please try again.'
                  : 'समुदाय का अनुरोध नहीं भेजा जा सका। कृपया फिर से प्रयास करें।');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
    } finally {
      if (mounted && _active) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEnglish = Localizations.localeOf(context).languageCode == 'en';
    final user = context.watch<AuthProvider>().currentUserModel;
    final role = (user?.role ?? 'guest').toLowerCase();
    final isAdmin = role == 'admin' || role == 'superadmin';

    final editorTitle = isEnglish ? 'Create Community' : 'समुदाय बनाएं';
    final headerHeight = MediaQuery.textScalerOf(context).scale(22) * 1.5 + 24;
    final scaffold = Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        toolbarHeight: headerHeight < kToolbarHeight ? kToolbarHeight : headerHeight,
        title: Tooltip(
          message: editorTitle,
          excludeFromSemantics: true,
          child: Text(
            editorTitle,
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
        leading: IconButton(
          tooltip: isEnglish ? 'Back' : 'वापस जाएँ',
          icon: const Icon(Icons.arrow_back, color: ThemeConfig.textPrimary),
          onPressed: _isSubmitting ? null : () => Navigator.maybePop(context),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header image/icon banner
              Center(
                child: Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: ThemeConfig.primaryLight,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.group_add_outlined,
                        color: ThemeConfig.primary,
                        size: 48,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      isEnglish ? 'Create New Community' : 'नया समुदाय बनाएं',
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: ThemeConfig.textPrimary),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      isEnglish 
                          ? 'Create a new community for positive changes in society'
                          : 'समाज में सकारात्मक परिवर्तन के लिए नया समुदाय बनाएं',
                      style: const TextStyle(fontSize: 12, color: ThemeConfig.textSecondary),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // Community Name
              Text(
                (isEnglish ? 'Community Name' : 'समुदाय का नाम') + ' *',
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: ThemeConfig.textPrimary),
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _nameController,
                minLines: 1,
                maxLines: 6,
                keyboardType: TextInputType.text,
                textInputAction: TextInputAction.done,
                inputFormatters: [FilteringTextInputFormatter.singleLineFormatter],
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  errorMaxLines: 12,
                  hintMaxLines: 6,
                  hintText: isEnglish ? 'e.g. Maru Prajapat Hostel Committee' : 'जैसे: मारू प्रजापत हॉस्टल समिति',
                  hintStyle: const TextStyle(color: ThemeConfig.textHint, fontSize: 13),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                ),
                autovalidateMode: AutovalidateMode.onUserInteractionIfError,
                validator: (val) => validateCommunityName(val, isEnglish),
              ),
              const SizedBox(height: 16),

              // Category
              Text(
                (isEnglish ? 'Category' : 'श्रेणी') + ' *',
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: ThemeConfig.textPrimary),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                isExpanded: true,
                isDense: false,
                itemHeight: null,
                value: _selectedCategory,
                hint: Text(
                  isEnglish ? 'Select Category' : 'श्रेणी चुनें',
                  style: const TextStyle(color: ThemeConfig.textHint, fontSize: 13),
                ),
                decoration: InputDecoration(
                  errorMaxLines: 12,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                ),
                items: communityCategories.keys.map((cat) {
                  return DropdownMenuItem<String>(
                    value: cat,
                    child: Text(communityCategoryLabel(cat, isEnglish), style: const TextStyle(fontSize: 13)),
                  );
                }).toList(),
                onChanged: (val) {
                  setState(() {
                    _selectedCategory = val;
                  });
                },
                autovalidateMode: AutovalidateMode.onUserInteractionIfError,
                validator: (val) {
                  if (val == null) {
                    return isEnglish ? 'Category is required' : 'श्रेणी चुनना अनिवार्य है';
                  }
                  return null;
                },
              ),
              // Select Admin Dropdown
              Text(
                (isEnglish ? 'Select Community Admin' : 'समुदाय एडमिन चुनें') + ' *',
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: ThemeConfig.textPrimary),
              ),
              const SizedBox(height: 8),
              _usersPage == 0 && _isLoadingUsers
                  ? const Center(child: Padding(padding: EdgeInsets.all(8.0), child: CircularProgressIndicator()))
                  : _usersPage == 0 && _usersError != null
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(apiFailureReason(_usersError!, isEnglish) ??
                            (isEnglish
                                ? 'Could not load users.'
                                : 'उपयोगकर्ताओं की सूची लोड नहीं हो सकी।')),
                        TextButton(
                          onPressed: _fetchUsers,
                          child: Text(isEnglish ? 'Retry' : 'फिर कोशिश करें'),
                        ),
                      ],
                    )
                  : DropdownButtonFormField<int>(
                      isExpanded: true,
                      isDense: false,
                      itemHeight: null,
                      value: _selectedAdminId,
                      hint: Text(
                        isEnglish ? 'Select Admin' : 'एडमिन चुनें',
                        style: const TextStyle(color: ThemeConfig.textHint, fontSize: 13),
                      ),
                      decoration: InputDecoration(
                        errorMaxLines: 12,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      ),
                      items: _users.map<DropdownMenuItem<int>>((user) {
                        final String name = user['full_name'] ?? '';
                        final String gotra = user['gotra'] ?? '';
                        final String displayName = gotra.isNotEmpty 
                            ? '$name ($gotra)' 
                            : name;
                        return DropdownMenuItem<int>(
                          value: user['id'] as int,
                          child: Text(
                            displayName,
                            style: const TextStyle(fontSize: 13),
                          ),
                        );
                      }).toList(),
                      onChanged: (val) {
                        setState(() {
                          _selectedAdminId = val;
                        });
                      },
                      autovalidateMode: AutovalidateMode.onUserInteractionIfError,
                      validator: (val) {
                        if (val == null) {
                          return isEnglish ? 'Admin is required' : 'एडमिन चुनना अनिवार्य है';
                        }
                        return null;
                      },
                    ),
              if (_usersPage > 0 && _usersPage < _usersTotalPages) ...[
                if (_usersError != null)
                  Text(apiFailureReason(_usersError!, isEnglish) ??
                      (isEnglish
                          ? 'Could not load more users.'
                          : 'और उपयोगकर्ताओं को लोड नहीं किया जा सका।')),
                TextButton(
                  onPressed: _isLoadingUsers || _isSubmitting ? null : _fetchUsers,
                  child: Text(_isLoadingUsers
                      ? (isEnglish ? 'Loading users…' : 'उपयोगकर्ता लोड हो रहे हैं…')
                      : _usersError != null
                          ? (isEnglish ? 'Retry' : 'फिर कोशिश करें')
                          : (isEnglish ? 'Load more users' : 'और उपयोगकर्ता लोड करें')),
                ),
              ],
              const SizedBox(height: 16),

              // Description
              Text(
                (isEnglish ? 'Description' : 'विवरण') + ' *',
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: ThemeConfig.textPrimary),
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _descController,
                maxLines: 4,
                maxLength: 300,
                decoration: InputDecoration(
                  errorMaxLines: 12,
                  hintText: isEnglish 
                      ? 'Describe objectives and work of this community...' 
                      : 'समुदाय के उद्देश्य और कार्यों का विवरण दें...',
                  hintStyle: const TextStyle(color: ThemeConfig.textHint, fontSize: 13),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  contentPadding: const EdgeInsets.all(12),
                  counterText: "",
                ),
                onChanged: (val) => setState(() {}),
                autovalidateMode: AutovalidateMode.onUserInteractionIfError,
                validator: (val) => validateCommunityDescription(val, isEnglish),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: Padding(
                  padding: const EdgeInsets.only(top: 4.0),
                  child: Text(
                    '${_descController.text.trim().runes.length}/300',
                    style: const TextStyle(fontSize: 11, color: ThemeConfig.textHint),
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Location
              Text(
                isEnglish ? 'Community Location' : 'समुदाय का स्थान',
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: ThemeConfig.textPrimary),
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _locationController,
                minLines: 1,
                maxLines: 6,
                keyboardType: TextInputType.text,
                textInputAction: TextInputAction.done,
                inputFormatters: [FilteringTextInputFormatter.singleLineFormatter],
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintMaxLines: 6,
                  hintText: isEnglish ? 'Select Location' : 'स्थान चुनें / दर्ज करें',
                  hintStyle: const TextStyle(color: ThemeConfig.textHint, fontSize: 13),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                ),
              ),
              const SizedBox(height: 32),

              // Buttons
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _isSubmitting ? null : () => Navigator.maybePop(context),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        side: const BorderSide(color: ThemeConfig.border),
                      ),
                      child: Text(
                        isEnglish ? 'Cancel' : 'रद्द करें',
                        style: const TextStyle(color: ThemeConfig.textSecondary, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: _isSubmitting || _selectedAdminId == null
                          ? null
                          : _submitForm,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: ThemeConfig.primary,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      child: _isSubmitting
                          ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                          : Text(
                              isAdmin
                                  ? (isEnglish ? 'Create' : 'बनाएं')
                                  : (isEnglish ? 'Submit Request' : 'अनुरोध भेजें'),
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                            ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    return PopScope(
      canPop: !_isSubmitting && !_hasDraft,
      onPopInvokedWithResult: _onPop,
      child: scaffold,
    );
  }
}
