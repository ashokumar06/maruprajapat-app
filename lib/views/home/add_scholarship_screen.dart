import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/scholarship_provider.dart';
import '../forms/form_validation.dart';

/// Admin form to add a scholarship (POST /scholarships/), or edit [existing]
/// (PATCH /scholarships/{id}). Pops `true` on success.
class AddScholarshipScreen extends StatefulWidget {
  final ScholarshipModel? existing;

  const AddScholarshipScreen({super.key, this.existing});

  @override
  State<AddScholarshipScreen> createState() => _AddScholarshipScreenState();
}

class _AddScholarshipScreenState extends State<AddScholarshipScreen> {
  static const _types = <String, String>{
    'community': 'समाज',
    'government': 'सरकारी',
  };

  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _eligibilityController = TextEditingController();
  final _linkController = TextEditingController();
  String _type = 'community';
  DateTime? _deadline;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    if (e == null) return;
    _titleController.text = e.title;
    _descriptionController.text = e.description ?? '';
    _eligibilityController.text = e.eligibility ?? '';
    _linkController.text = e.externalLink ?? '';
    if (_types.containsKey(e.scholarshipType)) _type = e.scholarshipType;
    final d = e.applicationDeadline == null ? null : DateTime.tryParse(e.applicationDeadline!);
    _deadline = d == null ? null : DateUtils.dateOnly(d);
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _eligibilityController.dispose();
    _linkController.dispose();
    super.dispose();
  }

  String? get _deadlineIso {
    final d = _deadline;
    if (d == null) return null;
    String two(int n) => n.toString().padLeft(2, '0');
    return '${d.year}-${two(d.month)}-${two(d.day)}';
  }

  // API deadlines use Indian calendar dates. Picker expects local date fields.
  DateTime _todayInIndia() {
    final india = DateTime.now().toUtc().add(const Duration(hours: 5, minutes: 30));
    return DateTime(india.year, india.month, india.day);
  }

  Future<void> _pickDeadline() async {
    final today = _todayInIndia();
    final lastDate = DateTime(today.year + 5);
    final deadline = _deadline;
    final initialDate =
        deadline != null &&
            !deadline.isBefore(today) &&
            !deadline.isAfter(lastDate)
        ? deadline
        : today;
    final picked = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: today,
      lastDate: lastDate,
    );
    if (picked != null && mounted) setState(() => _deadline = picked);
  }

  Future<void> _submit() async {
    if (_submitting || !validateAndRevealError(_formKey.currentState!)) return;
    final existing = widget.existing;
    final changes = existing == null ? null : _changes(existing);
    final sendsDeadline = changes == null || changes.containsKey('application_deadline');
    if (sendsDeadline && (_deadline?.isBefore(_todayInIndia()) ?? false)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('अंतिम तिथि बीत चुकी है। नई तिथि चुनें या तिथि हटाएँ।')),
      );
      return;
    }
    setState(() => _submitting = true);
    final provider = context.read<ScholarshipProvider>();
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final error = existing == null
        ? await provider.createScholarship(
            title: _titleController.text,
            scholarshipType: _type,
            description: _descriptionController.text,
            eligibility: _eligibilityController.text,
            applicationDeadline: _deadlineIso,
            externalLink: _linkController.text,
          )
        : await provider.updateScholarship(existing.id, changes!);
    if (!mounted) return;
    setState(() => _submitting = false);
    if (error != null) {
      messenger.showSnackBar(SnackBar(content: Text(error)));
      return;
    }
    messenger.showSnackBar(SnackBar(
      content: Text(existing == null ? 'योजना जोड़ी गई।' : 'योजना अपडेट की गई।'),
    ));
    navigator.pop(true);
  }

  /// Edit payload. Empty optional text clears the field; the deadline is sent
  /// only when changed so an old past deadline does not block other edits.
  Map<String, dynamic> _changes(ScholarshipModel existing) {
    String? opt(String v) => v.trim().isEmpty ? null : v.trim();
    final deadline = _deadlineIso;
    final oldDeadline = existing.applicationDeadline;
    final oldIso = oldDeadline == null || oldDeadline.length < 10
        ? oldDeadline
        : oldDeadline.substring(0, 10);
    return {
      'title': _titleController.text.trim(),
      'scholarship_type': _type,
      'description': opt(_descriptionController.text),
      'eligibility': opt(_eligibilityController.text),
      'external_link': opt(_linkController.text),
      if (deadline != oldIso) 'application_deadline': deadline,
    };
  }

  String? _title(String? v) {
    final t = v?.trim() ?? '';
    if (t.isEmpty) return 'यह फ़ील्ड आवश्यक है';
    if (t.length > 500) return 'अधिकतम 500 अक्षर';
    return null;
  }

  String? _link(String? v) {
    final t = v?.trim() ?? '';
    if (t.isEmpty) return null;
    if (t.length > 500) return 'अधिकतम 500 अक्षर';
    final lower = t.toLowerCase();
    if (!lower.startsWith('http://') && !lower.startsWith('https://')) {
      return 'http:// या https:// से शुरू होने वाला लिंक लिखें';
    }
    return null;
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    String? Function(String?)? validator,
    TextInputType? keyboardType,
    int maxLines = 1,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: controller,
        enabled: !_submitting,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
        ),
        keyboardType: keyboardType,
        maxLines: maxLines,
        textInputAction:
            maxLines == 1 ? TextInputAction.next : TextInputAction.newline,
        validator: validator,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final deadline = _deadline;
    final scaffold = Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: !_submitting,
        title: Text(widget.existing == null ? 'योजना जोड़ें' : 'योजना संपादित करें'),
      ),
      body: Form(
        key: _formKey,
        autovalidateMode: AutovalidateMode.onUserInteraction,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _field(_titleController, 'योजना का नाम', validator: _title),
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: DropdownButtonFormField<String>(
                  initialValue: _type,
                  decoration: const InputDecoration(
                    labelText: 'प्रकार',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    for (final entry in _types.entries)
                      DropdownMenuItem(value: entry.key, child: Text(entry.value)),
                  ],
                  onChanged: _submitting
                      ? null
                      : (value) => setState(() => _type = value ?? 'community'),
                ),
              ),
              _field(_descriptionController, 'विवरण (वैकल्पिक)', maxLines: 4),
              _field(_eligibilityController, 'पात्रता (वैकल्पिक)', maxLines: 3),
              _field(
                _linkController,
                'आवेदन लिंक (वैकल्पिक)',
                validator: _link,
                keyboardType: TextInputType.url,
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.event),
                title: Text(
                  deadline == null
                      ? 'अंतिम तिथि (वैकल्पिक)'
                      : 'अंतिम तिथि: ${MaterialLocalizations.of(context).formatMediumDate(deadline)}',
                ),
                trailing: deadline == null
                    ? null
                    : IconButton(
                        tooltip: 'तिथि हटाएं',
                        icon: const Icon(Icons.clear),
                        onPressed: _submitting
                            ? null
                            : () => setState(() => _deadline = null),
                      ),
                onTap: _submitting ? null : _pickDeadline,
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
