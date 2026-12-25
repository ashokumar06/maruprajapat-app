import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../../config/theme_config.dart';
import 'form_validation.dart';
import '../../providers/auth_provider.dart';
import '../../services/api_client.dart';
import '../../services/image_validation.dart';
import '../../services/api_error.dart';
import '../home/photo_url.dart';
import 'form_responses_screen.dart';

class _FormField {
  final int id;
  final String label;
  final String type;
  final bool isRequired;
  final List<String> options;

  _FormField({
    required this.id,
    required this.label,
    required this.type,
    required this.isRequired,
    required this.options,
  });

  factory _FormField.fromJson(Map<String, dynamic> json) {
    final rawOptions = json['options'];
    return _FormField(
      id: json['id'] ?? 0,
      label: json['label']?.toString() ?? '',
      type: (json['field_type']?.toString() ?? 'text').toLowerCase(),
      isRequired: json['is_required'] == true,
      options: rawOptions is List ? rawOptions.map((e) => e.toString()).toSet().toList() : const [],
    );
  }

  bool get isAttachment => type == 'file' || type == 'upload' || type == 'image';

  bool get isPhone => type == 'phone' || type == 'tel';
  bool get isImage => type == 'image';
}

class FormDetailScreen extends StatefulWidget {
  final int formId;
  final String title;

  const FormDetailScreen({super.key, required this.formId, required this.title});

  @override
  State<FormDetailScreen> createState() => _FormDetailScreenState();
}

class _FormDetailScreenState extends State<FormDetailScreen> {
  String? _ownerUid;

  bool get _sameUser => _ownerUid != null &&
      context.read<AuthProvider>().firebaseUser?.uid == _ownerUid;

  bool get _isEnglish => Localizations.localeOf(context).languageCode == 'en';

  String _text(String en, String hi) =>
      _isEnglish ? en : hi;

  final _formKey = GlobalKey<FormState>();
  final Map<int, TextEditingController> _controllers = {};
  final Map<int, dynamic> _values = {};
  final Map<int, String> _attachUrls = {};
  final Map<int, String> _attachNames = {};
  final Set<int> _uploading = {};
  bool _pickingAttachment = false;

  bool _isLoading = true;
  bool _isSubmitting = false;
  String? _loadError;
  String? _submitError;
  String? _description;
  bool _isActive = true;
  List<_FormField> _fields = [];

  @override
  void initState() {
    super.initState();
    _ownerUid = context.read<AuthProvider>().firebaseUser?.uid;
    if (_ownerUid != null) _load();
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    if (!_sameUser) return;
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    try {
      final response = await ApiClient().dio.get(
        '/api/v1/forms/${widget.formId}',
        options: ApiClient.forUser(_ownerUid!),
      );
      final data = response.data;
      if (data is! Map) throw Exception('bad response');
      final fields = (data['fields'] as List? ?? [])
          .whereType<Map>()
          .map((e) => _FormField.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      if (!mounted || !_sameUser) return;
      setState(() {
        _description = data['description']?.toString();
        _isActive = data['is_active'] != false;
        _fields = fields;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted || !_sameUser) return;
      setState(() {
        _loadError = apiErrorText(e, isEnglish: _isEnglish);
        _isLoading = false;
      });
    }
  }

  TextEditingController _controllerFor(int id) =>
      _controllers.putIfAbsent(id, () => TextEditingController());

  bool _isMulti(_FormField f) => f.type == 'checkbox' || f.type == 'multiselect';

  bool _isSingleChoice(_FormField f) =>
      (f.type == 'select' || f.type == 'dropdown' || f.type == 'radio') && f.options.isNotEmpty;

  num? _parseNumber(String text) {
    final normalized = normalizeDevanagariDigits(text);
    // Avoid rounding oversized integer answers through a double fallback.
    if (RegExp(r'^[+-]?\d+$').hasMatch(normalized)) {
      return int.tryParse(normalized, radix: 10);
    }
    final value = double.tryParse(normalized);
    return value != null && value.isFinite ? value : null;
  }

  Map<String, dynamic> _collectAnswers() {
    final answers = <String, dynamic>{};
    for (final f in _fields) {
      final key = f.id.toString();
      if (f.isAttachment) {
        final url = _attachUrls[f.id];
        if (url != null) answers[key] = url;
        continue;
      }
      if (_isMulti(f)) {
        if (f.options.isEmpty) {
          answers[key] = _values[f.id] == true;
        } else {
          answers[key] = List<String>.from(_values[f.id] as List? ?? const []);
        }
      } else if (_isSingleChoice(f)) {
        final v = _values[f.id];
        if (v != null) answers[key] = v;
      } else {
        final text = _controllerFor(f.id).text.trim();
        if (text.isEmpty) continue;
        answers[key] = f.type == 'number' ? _parseNumber(text)! : text;
      }
    }
    return answers;
  }

  Future<void> _pickAndUpload(_FormField f, FormFieldState<String> state) async {
    if (!mounted || !_sameUser || !state.mounted || _isSubmitting || _attachUrls.containsKey(f.id)) return;
    if (_pickingAttachment || _uploading.contains(f.id)) return;
    setState(() {
      _pickingAttachment = true;
      _uploading.add(f.id);
    });
    try {
      await _selectAndUpload(f, state);
    } finally {
      if (mounted) setState(() => _uploading.remove(f.id));
    }
  }

  Future<void> _selectAndUpload(_FormField f, FormFieldState<String> state) async {
    final messenger = ScaffoldMessenger.of(context);
    String? path;
    String name;
    try {
      if (f.isImage) {
        final img = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 85);
        if (img == null) return;
        path = img.path;
        name = img.name;
      } else {
        final file = await FilePicker.pickFile(
          type: FileType.custom,
          allowedExtensions: const ['pdf', 'doc', 'docx', 'jpg', 'jpeg', 'png', 'webp'],
        );
        if (file == null) return;
        path = file.path;
        name = file.name;
      }
    } catch (_) {
      if (!mounted || !_sameUser) return;
      messenger.showSnackBar(SnackBar(
        content: Text(_text('Could not select the file. Try again.', 'फ़ाइल नहीं चुनी जा सकी। फिर से कोशिश करें।')),
        backgroundColor: ThemeConfig.error,
      ));
      return;
    } finally {
      if (mounted) setState(() => _pickingAttachment = false);
    }
    if (!mounted || !_sameUser || !state.mounted) return;
    if (path == null || path.trim().isEmpty) {
      messenger.showSnackBar(SnackBar(
        content: Text(_text(
          'Cannot access this file. Save it on your device and select it again.',
          'यह फ़ाइल नहीं खुल सकी। इसे अपने डिवाइस पर सेव करके फिर से चुनें।',
        )),
        backgroundColor: ThemeConfig.error,
      ));
      return;
    }
    final pickedPath = path;
    final pickedName = name.isEmpty ? pickedPath.split('/').last : name;
    try {
      final attachment = await MultipartFile.fromFile(pickedPath, filename: pickedName);
      if (!mounted || !_sameUser || !state.mounted) return;
      if (attachment.length == 0) {
        messenger.showSnackBar(SnackBar(
          content: Text(_text(
            'This file is empty. Choose another file.',
            'यह फ़ाइल खाली है। दूसरी फ़ाइल चुनें।',
          )),
          backgroundColor: ThemeConfig.error,
        ));
        return;
      }
      final limitMb = f.isImage ? 5 : 10;
      if (attachment.length > limitMb * 1024 * 1024) {
        messenger.showSnackBar(SnackBar(
          content: Text(_text(
            'Choose a file of $limitMb MB or less.',
            '$limitMb MB या उससे छोटी फ़ाइल चुनें।',
          )),
          backgroundColor: ThemeConfig.error,
        ));
        return;
      }
      final isPhotoFile = RegExp(r'\.(jpe?g|png|webp)$', caseSensitive: false)
          .hasMatch(pickedName);
      if (f.isImage || isPhotoFile) {
        final readable = await canDecodePhoto(pickedPath);
        if (!mounted || !_sameUser || !state.mounted) return;
        if (!readable) {
          messenger.showSnackBar(SnackBar(
            content: Text(_text(
              'Cannot open this photo. Choose another photo.',
              'यह फ़ोटो नहीं खुल सकी। दूसरी फ़ोटो चुनें।',
            )),
            backgroundColor: ThemeConfig.error,
          ));
          return;
        }
      }
      final formData = FormData.fromMap({
        'file': attachment,
        'folder': f.isImage ? 'images' : 'documents',
      });
      final r = await ApiClient().dio.post(
        f.isImage ? '/api/v1/upload/image' : '/api/v1/upload/file',
        options: ApiClient.forUser(_ownerUid!),
        data: formData,
      );
      final data = r.data;
      final rawUrl = data is Map ? data['url'] : null;
      final url = rawUrl is String ? validatedPhotoUrl(rawUrl) : null;
      if (data is! Map || data['success'] != true || url == null) {
        throw const FormatException('Invalid attachment upload response');
      }
      if (!mounted || !_sameUser) return;
      setState(() {
        _attachUrls[f.id] = url;
        _attachNames[f.id] = pickedName;
      });
      state.didChange(url);
    } catch (e) {
      if (!mounted || !_sameUser) return;
      messenger.showSnackBar(SnackBar(
        content: Text('${_text('Upload failed', 'अपलोड विफल')}: ${apiErrorText(e, isEnglish: _isEnglish)}'),
        backgroundColor: ThemeConfig.error,
        action: SnackBarAction(
          label: _text('Retry', 'फिर से'),
          textColor: Colors.white,
          onPressed: () => _pickAndUpload(f, state),
        ),
      ));
    }
  }

  Widget _buildAttachmentField(_FormField f) {
    return FormField<String>(
      initialValue: _attachUrls[f.id],
      validator: (v) {
        if (_uploading.contains(f.id)) return _text('Wait for the upload to finish', 'अपलोड पूरा होने दें');
        return f.isRequired && (v == null || v.isEmpty) ? _text('Attach a file', 'फ़ाइल लगाना ज़रूरी है') : null;
      },
      builder: (state) {
        final url = _attachUrls[f.id];
        final name = _attachNames[f.id];
        final uploading = _uploading.contains(f.id);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_labelText(f), style: const TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            if (uploading)
              Row(
                children: [
                  const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
                  const SizedBox(width: 12),
                  Expanded(child: Text(_text('Uploading...', 'अपलोड हो रहा है...'))),
                ],
              )
            else if (url != null)
              Row(
                children: [
                  if (f.isImage)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: Image.network(
                        url,
                        width: 56,
                        height: 56,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => const Icon(Icons.image, size: 40),
                      ),
                    )
                  else
                    const Icon(Icons.insert_drive_file, size: 32),
                  const SizedBox(width: 12),
                  Expanded(child: Text(name ?? url)),
                  IconButton(
                    tooltip: _text('Remove', 'हटाएं'),
                    icon: const Icon(Icons.close),
                    onPressed: _isSubmitting
                        ? null
                        : () {
                            setState(() {
                              _attachUrls.remove(f.id);
                              _attachNames.remove(f.id);
                            });
                            state.didChange(null);
                          },
                  ),
                ],
              )
            else
              OutlinedButton.icon(
                onPressed: _isSubmitting || _pickingAttachment ? null : () => _pickAndUpload(f, state),
                icon: Icon(f.isImage ? Icons.image : Icons.attach_file),
                label: Text(f.isImage ? _text('Choose photo', 'फ़ोटो चुनें') : _text('Choose file', 'फ़ाइल चुनें')),
              ),
            if (state.hasError)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(state.errorText!, style: const TextStyle(color: ThemeConfig.error, fontSize: 12)),
              ),
          ],
        );
      },
    );
  }

  bool get _hasDraft =>
      _attachUrls.isNotEmpty ||
      _controllers.values.any((c) => c.text.isNotEmpty) ||
      _values.values.any((v) =>
          v == true || (v is List && v.isNotEmpty) || (v is String && v.isNotEmpty));

  Future<void> _confirmDiscard() async {
    if (!_sameUser || _isSubmitting || _uploading.isNotEmpty) return;
    final discard = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        scrollable: true,
        title: Text(_text('Discard your answers?', 'अपने जवाब हटाएँ?')),
        content: Text(_text('Your answers will be lost.', 'आपके जवाब सहेजे नहीं जाएँगे।')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: Text(_text('Keep editing', 'भरना जारी रखें')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(_text('Discard', 'हटाएँ')),
          ),
        ],
      ),
    );
    if (mounted && _sameUser && discard == true) Navigator.pop(context);
  }

  Future<void> _submit() async {
    if (!_sameUser || _isSubmitting || _uploading.isNotEmpty) return;
    setState(() => _submitError = null);
    final form = _formKey.currentState;
    if (form == null || !validateAndRevealError(form)) return;

    setState(() => _isSubmitting = true);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      final response = await ApiClient().dio.post(
        '/api/v1/forms/${widget.formId}/responses',
        options: ApiClient.forUser(_ownerUid!),
        data: {'answers': _collectAnswers()},
      );
      if (!mounted || !_sameUser) return;
      final data = response.data;
      final message = data is Map ? data['message'] : null;
      const defaultMessage = 'फॉर्म सफलतापूर्वक जमा हो गया';
      final feedback = message is String && message != defaultMessage
          ? message
          : _text('Form submitted successfully', defaultMessage);
      messenger.showSnackBar(SnackBar(content: Text(feedback)));
      navigator.pop(true);
    } catch (e) {
      if (!mounted || !_sameUser) return;
      setState(() {
        _submitError = apiErrorText(e, isEnglish: _isEnglish);
        _isSubmitting = false;
      });
    }
  }

  String _labelText(_FormField f) => f.isRequired ? '${f.label} *' : f.label;

  Widget _buildField(_FormField f) {
    if (f.isAttachment) return _buildAttachmentField(f);

    if (_isMulti(f)) {
      if (f.options.isEmpty) {
        return FormField<bool>(
          initialValue: _values[f.id] == true,
          validator: (v) => f.isRequired && v != true ? _text('Required', 'यह आवश्यक है') : null,
          builder: (state) => CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: state.value ?? false,
            title: Text(_labelText(f)),
            subtitle: state.hasError
                ? Text(state.errorText!, style: const TextStyle(color: ThemeConfig.error))
                : null,
            onChanged: _isSubmitting
                ? null
                : (v) {
                    setState(() => _values[f.id] = v ?? false);
                    state.didChange(v ?? false);
                  },
          ),
        );
      }
      return FormField<List<String>>(
        initialValue: List<String>.from(_values[f.id] as List? ?? const []),
        validator: (v) => f.isRequired && (v == null || v.isEmpty) ? _text('Select at least one option', 'कम से कम एक चुनें') : null,
        builder: (state) {
          final selected = state.value ?? const <String>[];
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_labelText(f), style: const TextStyle(fontWeight: FontWeight.w600)),
              ...f.options.map((o) => CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: selected.contains(o),
                    title: Text(o),
                    onChanged: _isSubmitting
                        ? null
                        : (v) {
                            final next = List<String>.from(selected);
                            if (v == true) {
                              next.add(o);
                            } else {
                              next.remove(o);
                            }
                            setState(() => _values[f.id] = next);
                            state.didChange(next);
                          },
                  )),
              if (state.hasError)
                Text(state.errorText!, style: const TextStyle(color: ThemeConfig.error, fontSize: 12)),
            ],
          );
        },
      );
    }

    final question = _labelText(f);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExcludeSemantics(
          child: Text(question, style: const TextStyle(fontWeight: FontWeight.w600)),
        ),
        const SizedBox(height: 8),
        Semantics(label: question, child: _buildInput(f)),
      ],
    );
  }

  Widget _buildInput(_FormField f) {
    if (_isSingleChoice(f)) {
      final selected = _values[f.id] as String?;
      return DropdownButtonFormField<String>(
        initialValue: selected,
        isExpanded: true,
        isDense: false,
        itemHeight: null,
        decoration: InputDecoration(
          errorMaxLines: 12,
          border: const OutlineInputBorder(),
          suffixIcon: !f.isRequired && selected != null
              ? IconButton(
                  tooltip: _text('Clear selection', 'चयन हटाएँ'),
                  icon: const Icon(Icons.clear),
                  onPressed: _isSubmitting
                      ? null
                      : () => setState(() => _values.remove(f.id)),
                )
              : null,
        ),
        items: f.options.map((o) => DropdownMenuItem(value: o, child: Text(o))).toList(),
        validator: (v) => f.isRequired && (v == null || v.isEmpty) ? _text('Required', 'यह आवश्यक है') : null,
        onChanged: _isSubmitting ? null : (v) => setState(() => _values[f.id] = v),
      );
    }

    if (f.type == 'date') {
      final controller = _controllerFor(f.id);
      return TextFormField(
        controller: controller,
        readOnly: true,
        minLines: 1,
        maxLines: null,
        decoration: InputDecoration(
          errorMaxLines: 12,
          border: const OutlineInputBorder(),
          suffixIcon: !f.isRequired && controller.text.isNotEmpty
              ? IconButton(
                  tooltip: _text('Clear date', 'तिथि हटाएँ'),
                  icon: const Icon(Icons.clear),
                  onPressed: _isSubmitting ? null : () => setState(controller.clear),
                )
              : const Icon(Icons.calendar_today),
        ),
        validator: (v) => f.isRequired && (v == null || v.isEmpty) ? _text('Required', 'यह आवश्यक है') : null,
        onTap: _isSubmitting
            ? null
            : () async {
                final now = DateTime.now();
                final firstDate = DateTime(1900);
                final lastDate = DateTime(now.year + 10, 12, 31);
                final saved = DateTime.tryParse(controller.text);
                final picked = await showDatePicker(
                  context: context,
                  initialDate: saved == null || saved.isBefore(firstDate) || saved.isAfter(lastDate)
                      ? now
                      : saved,
                  firstDate: firstDate,
                  lastDate: lastDate,
                );
                if (picked == null || !mounted || !_sameUser) return;
                final iso = picked.toIso8601String().substring(0, 10);
                setState(() => controller.text = iso);
              },
      );
    }

    TextInputType keyboard = TextInputType.text;
    if (f.type == 'number') {
      keyboard = const TextInputType.numberWithOptions(decimal: true, signed: true);
    }
    if (f.type == 'email') keyboard = TextInputType.emailAddress;
    if (f.isPhone) keyboard = TextInputType.phone;
    final isTextarea = f.type == 'textarea';

    return TextFormField(
      controller: _controllerFor(f.id),
      enabled: !_isSubmitting,
      onChanged: (_) => setState(() {}),
      keyboardType: isTextarea ? TextInputType.multiline : keyboard,
      autocorrect: keyboard != TextInputType.emailAddress,
      smartQuotesType: keyboard == TextInputType.emailAddress ? SmartQuotesType.disabled : null,
      smartDashesType: keyboard == TextInputType.emailAddress ? SmartDashesType.disabled : null,
      minLines: isTextarea ? 4 : 1,
      maxLines: isTextarea ? 4 : 6,
      textInputAction: isTextarea ? TextInputAction.newline : TextInputAction.done,
      inputFormatters: isTextarea ? null : [FilteringTextInputFormatter.deny(RegExp(r'[\r\n]'))],
      decoration: const InputDecoration(errorMaxLines: 12, border: OutlineInputBorder()),
      validator: (v) {
        final text = v?.trim() ?? '';
        if (text.isEmpty) return f.isRequired ? _text('Required', 'यह आवश्यक है') : null;
        if (f.type == 'number' && _parseNumber(text) == null) {
          return _text('Enter a valid number', 'मान्य संख्या दर्ज करें');
        }
        if (f.isPhone && !hasPhoneFormat(text)) {
          return _text('Enter a valid phone number', 'मान्य फ़ोन नंबर दर्ज करें');
        }
        if (f.type == 'email' && !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(text)) {
          return _text('Enter a valid email address', 'मान्य ईमेल दर्ज करें');
        }
        return null;
      },
    );
  }

  Widget _buildBody() {
    if (_isLoading) return const Center(child: CircularProgressIndicator());
    if (_loadError != null) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_loadError!, textAlign: TextAlign.center),
              TextButton(onPressed: _load, child: Text(_text('Try again', 'फिर से कोशिश करें'))),
            ],
          ),
        ),
      );
    }
    return Form(
      key: _formKey,
      autovalidateMode: AutovalidateMode.onUserInteractionIfError,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_description != null && _description!.isNotEmpty) ...[
              Text(_description!, style: const TextStyle(color: ThemeConfig.textSecondary)),
              const SizedBox(height: 16),
            ],
            if (_fields.isEmpty) Text(_text('This form has no questions.', 'इस फॉर्म में कोई प्रश्न नहीं है।')),
            ..._fields.map((f) => Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: _buildField(f),
                )),
            if (_submitError != null) ...[
              Text(_submitError!, style: const TextStyle(color: ThemeConfig.error)),
              const SizedBox(height: 12),
            ],
            if (!_isActive)
              Text(_text('This form is no longer active.', 'यह फॉर्म अब सक्रिय नहीं है।'), style: const TextStyle(color: ThemeConfig.error))
            else
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: ElevatedButton(
                  onPressed: _isSubmitting || _uploading.isNotEmpty || _fields.isEmpty ? null : _submit,
                  child: _isSubmitting
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(_text('Submit', 'जमा करें'), textAlign: TextAlign.center),
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    if (_ownerUid == null || auth.firebaseUser?.uid != _ownerUid) {
      // Never restore a stale draft if the original account returns.
      _ownerUid = null;
      return Scaffold(
        appBar: AppBar(),
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Text(
              _text(
                'Account changed. Reopen the form.',
                'खाता बदल गया है। फ़ॉर्म फिर से खोलें।',
              ),
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }
    final role = (auth.currentUserModel?.role ?? 'guest').toLowerCase();
    final isAdmin = role == 'admin' || role == 'superadmin';
    final headerHeight = MediaQuery.textScalerOf(context).scale(22) * 1.5 + 24;
    final scaffold = Scaffold(
      backgroundColor: ThemeConfig.background,
      appBar: AppBar(
        automaticallyImplyLeading: !_isSubmitting && _uploading.isEmpty,
        toolbarHeight: headerHeight < kToolbarHeight ? kToolbarHeight : headerHeight,
        title: Tooltip(
          message: widget.title,
          excludeFromSemantics: true,
          child: Text(
            widget.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: ThemeConfig.textPrimary),
          ),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        actions: [
          if (isAdmin)
            IconButton(
              tooltip: _text('Responses', 'जवाब'),
              icon: const Icon(Icons.list_alt, color: ThemeConfig.textPrimary),
              onPressed: _isSubmitting || _isLoading
                  ? null
                  : () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => FormResponsesScreen(
                            formId: widget.formId,
                            title: widget.title,
                            fieldLabels: {
                              for (final field in _fields)
                                if (field.label.trim().isNotEmpty)
                                  field.id.toString(): field.label.trim(),
                            },
                            attachmentFieldIds: {
                              for (final field in _fields)
                                if (field.isAttachment) field.id.toString(),
                            },
                          ),
                        ),
                      ),
            ),
        ],
      ),
      body: _buildBody(),
    );
    return PopScope<bool>(
      canPop: !_isSubmitting && _uploading.isEmpty && !_hasDraft,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _confirmDiscard();
      },
      child: scaffold,
    );
  }
}
