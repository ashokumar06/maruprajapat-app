import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import '../../models/notice_model.dart';
import 'notice_categories.dart';
import '../../services/api_client.dart';
import '../../services/api_error.dart';
import '../forms/form_validation.dart';
import 'notices_screen.dart';

String? noticeAdminUid(AuthProvider auth) {
  final user = auth.currentUserModel;
  final role = user?.role.toLowerCase();
  if (role != 'admin' && role != 'superadmin') return null;
  return user?.uid == auth.firebaseUser?.uid ? user?.uid : null;
}

/// Admin form to post a notice (POST /notices/) or edit one (PUT /notices/{id}).
/// Pops `true` on success.
class AddNoticeScreen extends StatelessWidget {
  const AddNoticeScreen({
    super.key,
    required this.uid,
    this.initialCategory,
    this.initial,
  });

  final String uid;

  /// Backend NoticeCategory value to preselect; null means 'general'.
  final String? initialCategory;

  /// Notice to edit; null means create a new one.
  final NoticeModel? initial;

  @override
  Widget build(BuildContext context) {
    if (noticeAdminUid(context.watch<AuthProvider>()) != uid) {
      return Scaffold(appBar: AppBar());
    }
    return _NoticeEditor(uid, initialCategory, initial);
  }
}

class _NoticeEditor extends StatefulWidget {
  const _NoticeEditor(this.uid, this.initialCategory, this.initial);

  final String uid;
  final String? initialCategory;
  final NoticeModel? initial;

  @override
  State<_NoticeEditor> createState() => _AddNoticeScreenState();
}

class _AddNoticeScreenState extends State<_NoticeEditor> {
  bool get _isCurrent =>
      mounted && noticeAdminUid(context.read<AuthProvider>()) == widget.uid;

  static const _maxTitleLength = 500;

  bool get _english => Localizations.localeOf(context).languageCode == 'en';

  final _formKey = GlobalKey<FormState>();
  late final _titleController = TextEditingController(
    text: widget.initial?.title ?? '',
  );
  late final _contentController = TextEditingController(
    text: widget.initial?.content ?? '',
  );
  late String _category =
      noticeCategories.containsKey(
        widget.initial?.category ?? widget.initialCategory,
      )
      ? (widget.initial?.category ?? widget.initialCategory)!
      : 'general';
  late bool _isPinned = widget.initial?.isPinned ?? false;

  bool get _isEdit => widget.initial != null;
  bool _submitting = false;

  late final Record _initialDraft;
  Record get _draft =>
      (_titleController.text, _contentController.text, _category, _isPinned);

  @override
  void initState() {
    super.initState();
    _initialDraft = _draft;
  }

  Future<void> _onPop(bool didPop, bool? result) async {
    if (didPop || _submitting) return;
    final english = _english;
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
    if (mounted && _isCurrent && discard == true) {
      Navigator.pop(context, result);
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _contentController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_isCurrent ||
        _submitting ||
        !validateAndRevealError(_formKey.currentState!)) {
      return;
    }
    setState(() => _submitting = true);
    final navigator = Navigator.of(context);
    final english = _english;
    final messenger = ScaffoldMessenger.of(context);
    String? error;
    try {
      final client = ApiClient().dio;
      final data = {
        'title': _titleController.text.trim(),
        'content': _contentController.text.trim(),
        'category': _category,
        'media_url': widget.initial?.mediaUrl,
        'is_pinned': _isPinned,
      };
      final initial = widget.initial;
      final response = initial != null
          ? await client.put<dynamic>(
              '${noticesApiPath(client)}${initial.id}',
              options: ApiClient.forUser(widget.uid),
              data: data,
            )
          : await client.post<dynamic>(
              noticesApiPath(client),
              options: ApiClient.forUser(widget.uid),
              data: data,
            );
      if (response.statusCode != (_isEdit ? 200 : 201)) {
        error =
            apiServerErrorText(response.data) ??
            (english
                ? (_isEdit
                      ? 'Could not update notice.'
                      : 'Could not add notice.')
                : _isEdit
                ? 'सूचना अपडेट नहीं हो सकी।'
                : 'सूचना जोड़ी नहीं जा सकी।');
      }
    } catch (e) {
      error = apiErrorText(e, isEnglish: english);
    }
    if (!_isCurrent) return;
    setState(() => _submitting = false);
    if (error != null) {
      messenger.showSnackBar(SnackBar(content: Text(error)));
      return;
    }
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          english
              ? (_isEdit ? 'Notice updated.' : 'Notice added.')
              : _isEdit
              ? 'सूचना अपडेट की गई।'
              : 'सूचना जोड़ी गई।',
        ),
      ),
    );
    navigator.pop(true);
  }

  String? _required(String? v) => (v?.trim().isEmpty ?? true)
      ? _english
            ? 'This field is required'
            : 'यह फ़ील्ड आवश्यक है'
      : null;

  String? _validateTitle(String? value) {
    final title = value?.trim() ?? '';
    if (title.isEmpty) return _required(title);
    if (title.runes.length > _maxTitleLength) {
      return _english
          ? 'Title cannot exceed $_maxTitleLength characters.'
          : 'शीर्षक में अधिकतम $_maxTitleLength अक्षर हो सकते हैं।';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final editorTitle = _english
        ? (_isEdit ? 'Edit notice' : 'Add notice')
        : (_isEdit ? 'सूचना संपादित करें' : 'सूचना जोड़ें');
    final headerHeight = MediaQuery.textScalerOf(context).scale(22) * 1.5 + 24;
    final scaffold = Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: !_submitting,
        toolbarHeight: headerHeight < kToolbarHeight ? kToolbarHeight : headerHeight,
        title: Tooltip(
          message: editorTitle,
          excludeFromSemantics: true,
          child: Text(editorTitle, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
      ),
      body: Form(
        key: _formKey,
        onChanged: () => setState(() {}),
        autovalidateMode: AutovalidateMode.onUserInteraction,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                controller: _titleController,
                minLines: 1,
                maxLines: 6,
                keyboardType: TextInputType.text,
                inputFormatters: [FilteringTextInputFormatter.singleLineFormatter],
                enabled: !_submitting,
                decoration: InputDecoration(
                  errorMaxLines: 12,
                  labelText: _english ? 'Title' : 'शीर्षक',
                  border: const OutlineInputBorder(),
                ),
                textInputAction: TextInputAction.next,
                validator: _validateTitle,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _contentController,
                enabled: !_submitting,
                decoration: InputDecoration(
                  errorMaxLines: 12,
                  labelText: _english ? 'Description' : 'विवरण',
                  border: const OutlineInputBorder(),
                ),
                maxLines: 6,
                validator: _required,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                isExpanded: true,
                isDense: false,
                itemHeight: null,
                initialValue: _category,
                decoration: InputDecoration(
                  labelText: _english ? 'Category' : 'श्रेणी',
                  border: const OutlineInputBorder(),
                ),
                items: [
                  for (final key in noticeCategories.keys)
                    DropdownMenuItem(
                      value: key,
                      child: Text(noticeCategoryLabel(key, _english)),
                    ),
                ],
                onChanged: _submitting
                    ? null
                    : (value) => setState(() => _category = value ?? 'general'),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  _english
                      ? 'Important (pin to top)'
                      : 'महत्वपूर्ण (ऊपर पिन करें)',
                ),
                value: _isPinned,
                onChanged: _submitting
                    ? null
                    : (v) => setState(() => _isPinned = v),
              ),
              const SizedBox(height: 8),
              ElevatedButton(
                onPressed: _submitting ? null : _submit,
                child: _submitting
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(_english ? 'Save' : 'सहेजें'),
              ),
            ],
          ),
        ),
      ),
    );
    return PopScope<bool>(
      canPop: !_submitting && _draft == _initialDraft,
      onPopInvokedWithResult: _onPop,
      child: scaffold,
    );
  }
}
