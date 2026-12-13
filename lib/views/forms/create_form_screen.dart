import 'package:flutter/material.dart';
import '../../config/theme_config.dart';
import 'form_validation.dart';
import '../../services/api_client.dart';
import '../../services/api_error.dart';

String? _validateFormText(String? value, String name) {
  final text = value?.trim() ?? '';
  if (text.isEmpty) return '$name आवश्यक है';
  // Match API code points, including combining marks in Hindi.
  if (text.runes.length > 500) return 'अधिकतम 500 अक्षर लिखें';
  return null;
}

class _FieldDraft {
  final label = TextEditingController();
  final options = TextEditingController();
  String type = 'text';
  bool required = false;

  void dispose() {
    label.dispose();
    options.dispose();
  }
}

class CreateFormScreen extends StatefulWidget {
  const CreateFormScreen({super.key});

  @override
  State<CreateFormScreen> createState() => _CreateFormScreenState();
}

class _CreateFormScreenState extends State<CreateFormScreen> {
  static const _types = {'text': 'टेक्स्ट', 'number': 'संख्या', 'select': 'चयन'};

  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _descController = TextEditingController();
  final List<_FieldDraft> _fields = [_FieldDraft()];
  bool _isSubmitting = false;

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
      raw.split(',').map((o) => o.trim()).where((o) => o.isNotEmpty).toList();

  Future<void> _submit() async {
    if (_isSubmitting || !validateAndRevealError(_formKey.currentState!)) return;
    final messenger = ScaffoldMessenger.of(context);
    if (_fields.isEmpty) {
      messenger.showSnackBar(const SnackBar(content: Text('कम से कम एक फ़ील्ड जोड़ें')));
      return;
    }
    setState(() => _isSubmitting = true);
    final desc = _descController.text.trim();
    try {
      await ApiClient().dio.post('/api/v1/forms/', data: {
        'title': _titleController.text.trim(),
        if (desc.isNotEmpty) 'description': desc,
        'is_active': true,
        'fields': [
          for (var i = 0; i < _fields.length; i++)
            {
              'label': _fields[i].label.text.trim(),
              'field_type': _fields[i].type,
              'is_required': _fields[i].required,
              if (_fields[i].type == 'select') 'options': _parseOptions(_fields[i].options.text),
              'order': i,
            },
        ],
      });
      if (!mounted) return;
      messenger.showSnackBar(const SnackBar(content: Text('फॉर्म बनाया गया')));
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(content: Text(apiErrorMessage(context, e))));
      setState(() => _isSubmitting = false);
    }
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
                  child: TextFormField(
                    controller: f.label,
                    enabled: !_isSubmitting,
                    decoration: InputDecoration(labelText: 'फ़ील्ड ${index + 1} लेबल'),
                    validator: (v) => _validateFormText(v, 'लेबल'),
                  ),
                ),
                IconButton(
                  tooltip: 'हटाएं',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: _isSubmitting
                      ? null
                      : () => setState(() => _fields.removeAt(index).dispose()),
                ),
              ],
            ),
            DropdownButtonFormField<String>(
              initialValue: f.type,
              decoration: const InputDecoration(labelText: 'प्रकार'),
              items: [
                for (final e in _types.entries) DropdownMenuItem(value: e.key, child: Text(e.value)),
              ],
              onChanged: _isSubmitting ? null : (v) => setState(() => f.type = v ?? 'text'),
            ),
            if (f.type == 'select')
              TextFormField(
                controller: f.options,
                enabled: !_isSubmitting,
                decoration: const InputDecoration(labelText: 'विकल्प (कॉमा से अलग)'),
                validator: (v) => _parseOptions(v ?? '').isEmpty ? 'कम से कम एक विकल्प दें' : null,
              ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('आवश्यक'),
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
      appBar: AppBar(
        automaticallyImplyLeading: !_isSubmitting,
        title: const Text('नया फॉर्म', style: TextStyle(color: ThemeConfig.textPrimary)),
        backgroundColor: Colors.transparent,
        elevation: 0,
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
                enabled: !_isSubmitting,
                decoration: const InputDecoration(labelText: 'शीर्षक'),
                validator: (v) => _validateFormText(v, 'शीर्षक'),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _descController,
                enabled: !_isSubmitting,
                minLines: 2,
                maxLines: 4,
                decoration: const InputDecoration(labelText: 'विवरण (वैकल्पिक)'),
              ),
              const SizedBox(height: 16),
              for (var i = 0; i < _fields.length; i++) _buildField(i),
              OutlinedButton.icon(
                onPressed: _isSubmitting ? null : () => setState(() => _fields.add(_FieldDraft())),
                icon: const Icon(Icons.add),
                label: const Text('फ़ील्ड जोड़ें'),
              ),
              const SizedBox(height: 24),
              ElevatedButton(
                onPressed: _isSubmitting ? null : _submit,
                child: _isSubmitting
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Text('फॉर्म बनाएं'),
              ),
            ],
          ),
        ),
      ),
    );
    return PopScope(canPop: !_isSubmitting, child: scaffold);
  }
}
