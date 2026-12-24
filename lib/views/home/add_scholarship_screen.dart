import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import '../../providers/scholarship_provider.dart';
import '../forms/form_validation.dart';
import 'scheme_link.dart';

String? schemeAdminUid(AuthProvider auth) {
  final user = auth.currentUserModel;
  final role = user?.role.toLowerCase();
  if (role != 'admin' && role != 'superadmin') return null;
  return user?.uid == auth.firebaseUser?.uid ? user?.uid : null;
}

/// Admin form to add a scholarship (POST /scholarships/), or edit [existing]
/// (PATCH /scholarships/{id}). Pops `true` on success.
class AddScholarshipScreen extends StatelessWidget {
  final String uid;
  final ScholarshipModel? existing;

  const AddScholarshipScreen({super.key, required this.uid, this.existing});

  @override
  Widget build(BuildContext context) {
    if (schemeAdminUid(context.watch<AuthProvider>()) != uid) {
      return Scaffold(appBar: AppBar());
    }
    return _SchemeEditor(uid, existing);
  }
}

class _SchemeEditor extends StatefulWidget {
  const _SchemeEditor(this.uid, this.existing);
  final String uid;
  final ScholarshipModel? existing;

  @override
  State<_SchemeEditor> createState() => _AddScholarshipScreenState();
}

class _AddScholarshipScreenState extends State<_SchemeEditor> {
  bool get _ownsDraft =>
      mounted && schemeAdminUid(context.read<AuthProvider>()) == widget.uid;

  bool get _english => Localizations.localeOf(context).languageCode == 'en';
  String _label(String hindi, String english) => _english ? english : hindi;

  static const _types = <String, (String, String)>{
    'community': ('समाज', 'Community'),
    'government': ('सरकारी', 'Government'),
  };

  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _eligibilityController = TextEditingController();
  final _linkController = TextEditingController();
  String _type = 'community';
  DateTime? _deadline;
  bool _submitting = false;
  late final Record _initial;
  late final Listenable _textChanges = Listenable.merge([
    _titleController, _descriptionController, _eligibilityController, _linkController,
  ]);

  Record get _draft => (
    _titleController.text,
    _descriptionController.text,
    _eligibilityController.text,
    _linkController.text,
    _type,
    _deadline,
  );

  Future<void> _onPop(bool didPop, bool? result) async {
    if (didPop || _submitting) return;
    final discard = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        scrollable: true,
        title: Text(_label('बदलाव छोड़ें?', 'Discard changes?')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: Text(_label('संपादन जारी रखें', 'Keep editing')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(_label('छोड़ें', 'Discard')),
          ),
        ],
      ),
    );
    if (mounted && _ownsDraft && discard == true) Navigator.pop(context, result);
  }

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    if (e != null) _loadExisting(e);
    _initial = _draft;
  }

  void _loadExisting(ScholarshipModel e) {
    _titleController.text = e.title;
    _descriptionController.text = e.description ?? '';
    _eligibilityController.text = e.eligibility ?? '';
    _linkController.text = e.externalLink ?? '';
    _type = e.scholarshipType;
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
    final endOfRange = DateTime(today.year + 5, 12, 31);
    final deadline = _deadline;
    final initialDate =
        deadline == null || deadline.isBefore(today) ? today : deadline;
    final lastDate = initialDate.isAfter(endOfRange) ? initialDate : endOfRange;
    final picked = await showDatePicker(
      context: context,
      currentDate: today,
      initialDate: initialDate,
      firstDate: today,
      lastDate: lastDate,
    );
    if (picked != null && _ownsDraft) setState(() => _deadline = picked);
  }

  Future<void> _submit() async {
    if (!_ownsDraft || _submitting || !validateAndRevealError(_formKey.currentState!)) return;
    final existing = widget.existing;
    final changes = existing == null ? null : _changes(existing);
    final sendsDeadline = changes == null || changes.containsKey('application_deadline');
    if (sendsDeadline && (_deadline?.isBefore(_todayInIndia()) ?? false)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_label('अंतिम तिथि बीत चुकी है। नई तिथि चुनें या तिथि हटाएँ।', 'Deadline has passed. Choose a new date or clear it.'))),
      );
      return;
    }
    setState(() => _submitting = true);
    final provider = context.read<ScholarshipProvider>();
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final error = existing == null
        ? await provider.createScholarship(
            uid: widget.uid,
            isEnglish: _english,
            title: _titleController.text,
            scholarshipType: _type,
            description: _descriptionController.text,
            eligibility: _eligibilityController.text,
            applicationDeadline: _deadlineIso,
            externalLink: _linkController.text,
          )
        : await provider.updateScholarship(existing.id, changes!, uid: widget.uid, isEnglish: _english);
    if (!_ownsDraft) return;
    setState(() => _submitting = false);
    if (error != null) {
      messenger.showSnackBar(SnackBar(content: Text(error)));
      return;
    }
    messenger.showSnackBar(SnackBar(
      content: Text(existing == null ? _label('योजना जोड़ी गई।', 'Scheme added.') : _label('योजना अपडेट की गई।', 'Scheme updated.')),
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
      if (_type != existing.scholarshipType) 'scholarship_type': _type,
      'description': opt(_descriptionController.text),
      'eligibility': opt(_eligibilityController.text),
      'external_link': opt(_linkController.text),
      if (deadline != oldIso) 'application_deadline': deadline,
    };
  }

  String? _title(String? v) {
    final t = v?.trim() ?? '';
    if (t.isEmpty) return _label('यह फ़ील्ड आवश्यक है', 'This field is required');
    if (t.length > 500) return _label('अधिकतम 500 अक्षर', 'Maximum 500 characters');
    return null;
  }

  String? _link(String? v) {
    final t = v?.trim() ?? '';
    if (t.isEmpty) return null;
    if (t.length > 500) return _label('अधिकतम 500 अक्षर', 'Maximum 500 characters');
    if (parseSchemeLink(t) == null) {
      return _label('सही http:// या https:// लिंक लिखें', 'Enter a valid http:// or https:// link');
    }
    return null;
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    String? Function(String?)? validator,
    TextInputType? keyboardType,
    int? multilineRows,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: controller,
        enabled: !_submitting,
        decoration: InputDecoration(
          errorMaxLines: 12,
          labelText: label,
          border: const OutlineInputBorder(),
        ),
        keyboardType: keyboardType ??
            (multilineRows == null ? TextInputType.text : TextInputType.multiline),
        autocorrect: keyboardType != TextInputType.url,
        smartQuotesType: keyboardType == TextInputType.url ? SmartQuotesType.disabled : null,
        smartDashesType: keyboardType == TextInputType.url ? SmartDashesType.disabled : null,
        minLines: multilineRows ?? 1,
        maxLines: multilineRows ?? 6,
        inputFormatters: multilineRows == null
            ? [FilteringTextInputFormatter.singleLineFormatter]
            : null,
        textInputAction:
            multilineRows == null ? TextInputAction.next : TextInputAction.newline,
        validator: validator,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final deadline = _deadline;
    final editorTitle = widget.existing == null
        ? _label('योजना जोड़ें', 'Add scheme')
        : _label('योजना संपादित करें', 'Edit scheme');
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
        autovalidateMode: AutovalidateMode.onUserInteraction,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _field(_titleController, _label('योजना का नाम', 'Scheme name'), validator: _title),
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: DropdownButtonFormField<String>(
                  isExpanded: true,
                  isDense: false,
                  itemHeight: null,
                  initialValue: _type,
                  decoration: InputDecoration(
                    labelText: _label('प्रकार', 'Type'),
                    border: const OutlineInputBorder(),
                  ),
                  items: [
                    if (widget.existing case final existing? when !_types.containsKey(existing.scholarshipType))
                      DropdownMenuItem(
                        value: existing.scholarshipType,
                        child: Text(existing.scholarshipType.trim().isEmpty
                            ? _label('निर्दिष्ट नहीं', 'Unspecified')
                            : existing.scholarshipType),
                      ),
                    for (final entry in _types.entries)
                      DropdownMenuItem(value: entry.key, child: Text(_english ? entry.value.$2 : entry.value.$1)),
                  ],
                  onChanged: _submitting
                      ? null
                      : (value) => setState(() => _type = value ?? 'community'),
                ),
              ),
              _field(_descriptionController, _label('विवरण (वैकल्पिक)', 'Description (optional)'), multilineRows: 4),
              _field(_eligibilityController, _label('पात्रता (वैकल्पिक)', 'Eligibility (optional)'), multilineRows: 3),
              _field(
                _linkController,
                _label('आवेदन लिंक (वैकल्पिक)', 'Application link (optional)'),
                validator: _link,
                keyboardType: TextInputType.url,
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.event),
                title: Text(
                  deadline == null
                      ? _label('अंतिम तिथि (वैकल्पिक)', 'Deadline (optional)')
                      : _label('अंतिम तिथि: ${MaterialLocalizations.of(context).formatMediumDate(deadline)}', 'Deadline: ${MaterialLocalizations.of(context).formatMediumDate(deadline)}'),
                ),
                trailing: deadline == null
                    ? null
                    : IconButton(
                        tooltip: _label('तिथि हटाएं', 'Clear date'),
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
                    : Text(_label('सहेजें', 'Save')),
              ),
            ],
          ),
        ),
      ),
    );
    return ListenableBuilder(
      listenable: _textChanges,
      child: scaffold,
      builder: (context, child) => PopScope<bool>(
        canPop: !_submitting && _draft == _initial,
        onPopInvokedWithResult: _onPop,
        child: child!,
      ),
    );
  }
}
