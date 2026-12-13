import 'package:flutter/material.dart';

import '../../models/notice_model.dart';
import '../../services/api_client.dart';
import '../../services/api_error.dart';
import '../forms/form_validation.dart';
import 'notices_screen.dart';

/// Admin form to post a notice (POST /notices/) or edit one (PUT /notices/{id}).
/// Pops `true` on success.
class AddNoticeScreen extends StatefulWidget {
  const AddNoticeScreen({super.key, this.initialCategory, this.initial});

  /// Backend NoticeCategory value to preselect; null means 'general'.
  final String? initialCategory;

  /// Notice to edit; null means create a new one.
  final NoticeModel? initial;

  @override
  State<AddNoticeScreen> createState() => _AddNoticeScreenState();
}

class _AddNoticeScreenState extends State<AddNoticeScreen> {
  static const _maxTitleLength = 500;

  /// Backend NoticeCategory values with Hindi labels.
  static const _categories = <String, String>{
    'general': 'सामान्य',
    'exam': 'परीक्षा',
    'scholarship': 'छात्रवृत्ति',
    'admission': 'प्रवेश',
    'job': 'नौकरी',
    'meeting': 'बैठक',
    'achievement': 'उपलब्धि',
    'condolence': 'शोक संदेश',
    'blood_request': 'रक्त अनुरोध',
    'emergency': 'आपातकाल',
    'lost_found': 'खोया-पाया',
  };

  final _formKey = GlobalKey<FormState>();
  late final _titleController =
      TextEditingController(text: widget.initial?.title ?? '');
  late final _contentController =
      TextEditingController(text: widget.initial?.content ?? '');
  late String _category = _categories.containsKey(
    widget.initial?.category ?? widget.initialCategory,
  )
      ? (widget.initial?.category ?? widget.initialCategory)!
      : 'general';
  late bool _isPinned = widget.initial?.isPinned ?? false;

  bool get _isEdit => widget.initial != null;
  bool _submitting = false;

  @override
  void dispose() {
    _titleController.dispose();
    _contentController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting || !validateAndRevealError(_formKey.currentState!)) return;
    setState(() => _submitting = true);
    final navigator = Navigator.of(context);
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
              data: data,
            )
          : await client.post<dynamic>(noticesApiPath(client), data: data);
      if (response.statusCode != (_isEdit ? 200 : 201)) {
        error = apiServerErrorText(response.data) ??
            (_isEdit ? 'सूचना अपडेट नहीं हो सकी।' : 'सूचना जोड़ी नहीं जा सकी।');
      }
    } catch (e) {
      error = apiErrorText(e);
    }
    if (!mounted) return;
    setState(() => _submitting = false);
    if (error != null) {
      messenger.showSnackBar(SnackBar(content: Text(error)));
      return;
    }
    messenger.showSnackBar(SnackBar(
      content: Text(_isEdit ? 'सूचना अपडेट की गई।' : 'सूचना जोड़ी गई।'),
    ));
    navigator.pop(true);
  }

  String? _required(String? v) =>
      (v?.trim().isEmpty ?? true) ? 'यह फ़ील्ड आवश्यक है' : null;

  String? _validateTitle(String? value) {
    final title = value?.trim() ?? '';
    if (title.isEmpty) return _required(title);
    if (title.runes.length > _maxTitleLength) {
      return 'शीर्षक में अधिकतम $_maxTitleLength अक्षर हो सकते हैं।';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final scaffold = Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: !_submitting,
        title: Text(_isEdit ? 'सूचना संपादित करें' : 'सूचना जोड़ें'),
      ),
      body: Form(
        key: _formKey,
        autovalidateMode: AutovalidateMode.onUserInteraction,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                controller: _titleController,
                enabled: !_submitting,
                decoration: const InputDecoration(
                  labelText: 'शीर्षक',
                  border: OutlineInputBorder(),
                ),
                textInputAction: TextInputAction.next,
                validator: _validateTitle,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _contentController,
                enabled: !_submitting,
                decoration: const InputDecoration(
                  labelText: 'विवरण',
                  border: OutlineInputBorder(),
                ),
                maxLines: 6,
                validator: _required,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _category,
                decoration: const InputDecoration(
                  labelText: 'श्रेणी',
                  border: OutlineInputBorder(),
                ),
                items: [
                  for (final entry in _categories.entries)
                    DropdownMenuItem(value: entry.key, child: Text(entry.value)),
                ],
                onChanged: _submitting
                    ? null
                    : (value) => setState(() => _category = value ?? 'general'),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('महत्वपूर्ण (ऊपर पिन करें)'),
                value: _isPinned,
                onChanged:
                    _submitting ? null : (v) => setState(() => _isPinned = v),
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
                    : const Text('सहेजें'),
              ),
            ],
          ),
        ),
      ),
    );
    return PopScope(canPop: !_submitting, child: scaffold);
  }
}
