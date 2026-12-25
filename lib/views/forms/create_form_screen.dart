import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../widgets/directory_app_bar.dart';
import '../../providers/auth_provider.dart';
import '../../config/theme_config.dart';
import 'form_validation.dart';
import '../../services/api_client.dart';
import '../../services/api_error.dart';

class _FieldDraft {
  final label = TextEditingController();
  final options = TextEditingController();
  String type = 'text';
  bool required = false;

  bool get hasOptions => type == 'select' || type == 'checkbox';

  bool get hasDraft =>
      label.text.isNotEmpty || options.text.isNotEmpty || type != 'text' || required;

  void dispose() {
    label.dispose();
    options.dispose();
  }
}

class CreateFormScreen extends StatelessWidget {
  const CreateFormScreen({super.key, required this.uid});

  final String uid;

  @override
  Widget build(BuildContext context) {
    final current = context.select((AuthProvider auth) => auth.firebaseUser?.uid);
    if (current != uid) {
      return Scaffold(
        appBar: AppBar(),
        body: Center(child: Text(Localizations.localeOf(context).languageCode == 'en'
            ? 'Account changed. Reopen the form editor.'
            : 'खाता बदल गया है। फ़ॉर्म एडिटर फिर से खोलें।')),
      );
    }
    return _FormEditor(uid: uid);
  }
}

class _FormEditor extends StatefulWidget {
  const _FormEditor({required this.uid});

  final String uid;

  @override
  State<_FormEditor> createState() => _FormEditorState();
}

class _FormEditorState extends State<_FormEditor> {
  bool get _isCurrent =>
      context.read<AuthProvider>().firebaseUser?.uid == widget.uid;

  bool _english = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _english = Localizations.localeOf(context).languageCode == 'en';
  }

  String _t(String en, String hi) => _english ? en : hi;

  String? _validateFormText(String? value, String name) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return _t('$name is required', '$name आवश्यक है');
    // Match API code points, including combining marks in Hindi.
    if (text.runes.length > 500) return _t('Enter up to 500 characters', 'अधिकतम 500 अक्षर लिखें');
    return null;
  }

  Map<String, String> get _types => {
        'text': _t('Text', 'टेक्स्ट'),
        'number': _t('Number', 'संख्या'),
        'select': _t('Dropdown', 'चयन'),
        'checkbox': _t('Multiple choice', 'बहुविकल्प'),
        'date': _t('Date', 'तारीख'),
        'phone': _t('Phone', 'फ़ोन'),
        'email': _t('Email', 'ईमेल'),
        'file': _t('File', 'फ़ाइल'),
        'image': _t('Photo', 'फ़ोटो'),
      };

  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _descController = TextEditingController();
  final List<_FieldDraft> _fields = [_FieldDraft()];
  bool _isSubmitting = false;

  bool get _hasDraft =>
      _titleController.text.isNotEmpty ||
      _descController.text.isNotEmpty ||
      _fields.length != 1 ||
      _fields.single.hasDraft;

  Future<void> _removeField(_FieldDraft field, int index) async {
    if (_isSubmitting) return;
    if (field.hasDraft) {
      final remove = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          scrollable: true,
          title: Text(_t('Remove field ${index + 1}?', 'फ़ील्ड ${index + 1} हटाएँ?')),
          content: Text(_t(
            'All changes to this field will be lost.',
            'इस फ़ील्ड में किए गए सभी बदलाव मिट जाएँगे।',
          )),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(_t('Cancel', 'रद्द करें')),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(_t('Remove', 'हटाएँ')),
            ),
          ],
        ),
      );
      if (!mounted || !_isCurrent || remove != true || _isSubmitting) return;
    }
    setState(() {
      if (_fields.remove(field)) field.dispose();
    });
  }

  Future<void> _onPop(bool didPop, Object? result) async {
    if (didPop || _isSubmitting || ModalRoute.of(context)?.isCurrent != true) return;
    final discard = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        title: Text(_t('Discard this form?', 'यह फ़ॉर्म छोड़ें?')),
        content: Text(_t('Your changes will be lost.', 'आपके बदलाव मिट जाएंगे।')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(_t('Keep editing', 'बदलाव जारी रखें')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(_t('Discard', 'छोड़ें')),
          ),
        ],
      ),
    );
    if (mounted && _isCurrent && discard == true && !_isSubmitting && ModalRoute.of(context)?.isCurrent == true) {
      Navigator.pop(context);
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descController.dispose();
    for (final f in _fields) {
      f.dispose();
    }
    super.dispose();
  }

  List<String> _parseOptions(String raw) =>
      raw.split(',').map((o) => o.trim()).where((o) => o.isNotEmpty).toSet().toList();

  Future<void> _submit() async {
    if (!mounted || !_isCurrent || _isSubmitting || !validateAndRevealError(_formKey.currentState!)) return;
    final messenger = ScaffoldMessenger.of(context);
    if (_fields.isEmpty) {
      messenger.showSnackBar(SnackBar(content: Text(_t('Add at least one field', 'कम से कम एक फ़ील्ड जोड़ें'))));
      return;
    }
    setState(() => _isSubmitting = true);
    final desc = _descController.text.trim();
    try {
      await ApiClient().dio.post('/api/v1/forms/', options: ApiClient.forUser(widget.uid), data: {
        'title': _titleController.text.trim(),
        if (desc.isNotEmpty) 'description': desc,
        'is_active': true,
        'fields': [
          for (var i = 0; i < _fields.length; i++)
            {
              'label': _fields[i].label.text.trim(),
              'field_type': _fields[i].type,
              'is_required': _fields[i].required,
              if (_fields[i].hasOptions) 'options': _parseOptions(_fields[i].options.text),
              'order': i,
            },
        ],
      });
      if (!mounted || !_isCurrent) return;
      messenger.showSnackBar(SnackBar(content: Text(_t('Form created', 'फॉर्म बनाया गया'))));
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted || !_isCurrent) return;
      messenger.showSnackBar(SnackBar(content: Text(apiErrorMessage(context, e))));
      setState(() => _isSubmitting = false);
    }
  }

  Widget _labeledInput(String label, Widget input) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExcludeSemantics(child: Text(label)),
        const SizedBox(height: 8),
        Semantics(label: label, child: input),
      ],
    );
  }

  Widget _buildField(int index) {
    final f = _fields[index];
    return Card(
      key: ObjectKey(f),
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: _labeledInput(
                    _t('Field ${index + 1} label', 'फ़ील्ड ${index + 1} लेबल'),
                    TextFormField(
                      controller: f.label,
                      minLines: 1,
                      maxLines: null,
                      keyboardType: TextInputType.text,
                      textInputAction: TextInputAction.done,
                      inputFormatters: [FilteringTextInputFormatter.singleLineFormatter],
                      onChanged: (_) => setState(() {}),
                      enabled: !_isSubmitting,
                      decoration: const InputDecoration(errorMaxLines: 12),
                      autovalidateMode: AutovalidateMode.onUserInteractionIfError,
                      validator: (v) => _validateFormText(v, _t('Label', 'लेबल')),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: _t('Remove field', 'हटाएं'),
                  icon: const Icon(Icons.delete_outline),
                  onPressed: _isSubmitting
                      ? null
                      : () => _removeField(f, index),
                ),
              ],
            ),
            DropdownButtonFormField<String>(
              isExpanded: true,
              isDense: false,
              itemHeight: null,
              initialValue: f.type,
              decoration: InputDecoration(labelText: _t('Type', 'प्रकार')),
              items: [
                for (final e in _types.entries) DropdownMenuItem(value: e.key, child: Text(e.value)),
              ],
              onChanged: _isSubmitting ? null : (v) => setState(() => f.type = v ?? 'text'),
            ),
            if (f.hasOptions)
              _labeledInput(
                _t('Options (comma-separated)', 'विकल्प (कॉमा से अलग)'),
                TextFormField(
                  controller: f.options,
                  minLines: 1,
                  maxLines: null,
                  keyboardType: TextInputType.text,
                  textInputAction: TextInputAction.done,
                  inputFormatters: [FilteringTextInputFormatter.singleLineFormatter],
                  onChanged: (_) => setState(() {}),
                  enabled: !_isSubmitting,
                  decoration: const InputDecoration(errorMaxLines: 12),
                  autovalidateMode: AutovalidateMode.onUserInteractionIfError,
                  validator: (v) => _parseOptions(v ?? '').isEmpty ? _t('Enter at least one option', 'कम से कम एक विकल्प दें') : null,
                ),
              ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(_t('Required', 'आवश्यक')),
              value: f.required,
              onChanged: _isSubmitting ? null : (v) => setState(() => f.required = v),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scaffold = Scaffold(
      backgroundColor: ThemeConfig.background,
      appBar: directoryAppBar(
        context,
        _t('New form', 'नया फॉर्म'),
        automaticallyImplyLeading: !_isSubmitting,
        backgroundColor: Colors.transparent,
      ),
      body: Form(
        key: _formKey,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                controller: _titleController,
                minLines: 1,
                maxLines: null,
                keyboardType: TextInputType.text,
                textInputAction: TextInputAction.done,
                inputFormatters: [FilteringTextInputFormatter.singleLineFormatter],
                onChanged: (_) => setState(() {}),
                enabled: !_isSubmitting,
                decoration: InputDecoration(errorMaxLines: 12, labelText: _t('Title', 'शीर्षक')),
                autovalidateMode: AutovalidateMode.onUserInteractionIfError,
                validator: (v) => _validateFormText(v, _t('Title', 'शीर्षक')),
              ),
              const SizedBox(height: 12),
              _labeledInput(
                _t('Description (optional)', 'विवरण (वैकल्पिक)'),
                TextFormField(
                  controller: _descController,
                  onChanged: (_) => setState(() {}),
                  enabled: !_isSubmitting,
                  minLines: 2,
                  maxLines: 4,
                  decoration: const InputDecoration(),
                ),
              ),
              const SizedBox(height: 16),
              for (var i = 0; i < _fields.length; i++) _buildField(i),
              OutlinedButton.icon(
                onPressed: _isSubmitting ? null : () => setState(() => _fields.add(_FieldDraft())),
                icon: const Icon(Icons.add),
                label: Text(_t('Add field', 'फ़ील्ड जोड़ें')),
              ),
              const SizedBox(height: 24),
              ElevatedButton(
                onPressed: _isSubmitting ? null : _submit,
                child: _isSubmitting
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                    : Text(_t('Create form', 'फॉर्म बनाएं')),
              ),
            ],
          ),
        ),
      ),
    );
    return PopScope<Object?>(
      canPop: !_isSubmitting && !_hasDraft,
      onPopInvokedWithResult: _onPop,
      child: scaffold,
    );
  }
}
