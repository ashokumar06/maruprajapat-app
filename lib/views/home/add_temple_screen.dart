import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../models/temple_model.dart';
import '../../providers/auth_provider.dart';
import '../../providers/temple_provider.dart';
import '../forms/form_validation.dart';
import 'photo_url.dart';

String? _adminUid(AuthProvider auth) {
  final user = auth.currentUserModel;
  final role = user?.role.toLowerCase();
  if (role != 'admin' && role != 'superadmin') return null;
  return user?.uid == auth.firebaseUser?.uid ? user?.uid : null;
}

Future<bool?> openTempleEditor(BuildContext context, {TempleModel? temple}) async {
  final uid = _adminUid(context.read<AuthProvider>());
  if (uid == null) return null;
  return Navigator.of(context).push<bool>(
    MaterialPageRoute(builder: (context) {
      if (_adminUid(context.watch<AuthProvider>()) != uid) {
        return Scaffold(appBar: AppBar());
      }
      return _TempleEditor(uid, temple);
    }),
  );
}

class _TempleEditor extends StatefulWidget {
  const _TempleEditor(this.uid, this.temple);

  final String uid;
  final TempleModel? temple;

  @override
  State<_TempleEditor> createState() => _AddTempleScreenState();
}

class _AddTempleScreenState extends State<_TempleEditor> {
  bool get _isCurrent =>
      mounted && _adminUid(context.read<AuthProvider>()) == widget.uid;

  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _cityController = TextEditingController();
  final _addressController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _photoController = TextEditingController();
  final _contactController = TextEditingController();
  bool _submitting = false;

  bool get _english => Localizations.localeOf(context).languageCode == 'en';
  bool get _isEdit => widget.temple != null;

  late final Record _initialDraft;
  Record get _draft => (
    _nameController.text,
    _cityController.text,
    _addressController.text,
    _descriptionController.text,
    _photoController.text,
    _contactController.text,
  );

  @override
  void initState() {
    super.initState();
    final t = widget.temple;
    if (t != null) {
      _nameController.text = t.name;
      _cityController.text = t.city;
      _addressController.text = t.address ?? '';
      _descriptionController.text = t.description ?? '';
      _photoController.text = t.photoUrl ?? '';
      _contactController.text = t.contact ?? '';
    }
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
    if (mounted && _isCurrent && discard == true) Navigator.pop(context, result);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _cityController.dispose();
    _addressController.dispose();
    _descriptionController.dispose();
    _photoController.dispose();
    _contactController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_isCurrent || _submitting || !validateAndRevealError(_formKey.currentState!)) return;
    setState(() => _submitting = true);
    final provider = context.read<TempleProvider>();
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final temple = widget.temple;
    final contact = normalizeDevanagariDigits(_contactController.text);
    final error = temple != null
        ? await provider.updateTemple(
            temple.id,
            uid: widget.uid,
            isEnglish: _english,
            name: _nameController.text,
            city: _cityController.text,
            address: _addressController.text,
            description: _descriptionController.text,
            photoUrl: _photoController.text,
            contact: contact,
          )
        : await provider.createTemple(
            uid: widget.uid,
            isEnglish: _english,
            name: _nameController.text,
            city: _cityController.text,
            address: _addressController.text,
            description: _descriptionController.text,
            photoUrl: _photoController.text,
            contact: contact,
          );
    if (!_isCurrent) return;
    setState(() => _submitting = false);
    if (error != null) {
      messenger.showSnackBar(SnackBar(content: Text(error)));
      return;
    }
    final message = _english
        ? (_isEdit ? 'Temple updated.' : 'Temple added.')
        : (_isEdit ? 'मन्दिर अपडेट किया गया।' : 'मन्दिर जोड़ा गया।');
    messenger.showSnackBar(SnackBar(content: Text(message)));
    navigator.pop(true);
  }

  String _lengthError(int max) =>
      _english ? 'Maximum $max characters' : 'अधिकतम $max अक्षर';

  String? _required(String? v, int max) {
    final t = v?.trim() ?? '';
    if (t.isEmpty) {
      return _english ? 'This field is required' : 'यह फ़ील्ड आवश्यक है';
    }
    if (t.runes.length > max) return _lengthError(max);
    return null;
  }

  String? _optional(String? v, int max) =>
      (v?.trim().runes.length ?? 0) > max ? _lengthError(max) : null;

  String? _photo(String? v) {
    final t = v?.trim() ?? '';
    if (t.isEmpty) return null;
    if (t.runes.length > 500) return _lengthError(500);
    if (validatedPhotoUrl(t) == null) {
      return _english
          ? 'Enter a full photo URL starting with http:// or https://'
          : 'http:// या https:// वाला पूरा फोटो लिंक लिखें';
    }
    return null;
  }

  Widget _field(
    TextEditingController controller,
    String label,
    String? Function(String?) validator, {
    TextInputType? keyboardType,
    int maxLines = 1,
    bool wrap = false,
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
        keyboardType: keyboardType ?? (wrap ? TextInputType.text : null),
        autocorrect: keyboardType != TextInputType.url,
        smartQuotesType: keyboardType == TextInputType.url ? SmartQuotesType.disabled : null,
        smartDashesType: keyboardType == TextInputType.url ? SmartDashesType.disabled : null,
        minLines: wrap ? 1 : null,
        maxLines: wrap ? 6 : maxLines,
        inputFormatters: wrap
            ? [FilteringTextInputFormatter.singleLineFormatter]
            : null,
        textInputAction: maxLines == 1
            ? TextInputAction.next
            : TextInputAction.newline,
        validator: validator,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final editorTitle = _english
        ? (_isEdit ? 'Edit temple' : 'Add temple')
        : (_isEdit ? 'मन्दिर संपादित करें' : 'मन्दिर जोड़ें');
    final headerHeight = MediaQuery.textScalerOf(context).scale(22) * 1.5 + 24;
    final scaffold = Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: !_submitting,
        toolbarHeight: headerHeight < kToolbarHeight ? kToolbarHeight : headerHeight,
        title: Tooltip(
          message: editorTitle,
          excludeFromSemantics: true,
          child: Text(
            editorTitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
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
              _field(
                _nameController,
                _english ? 'Temple name' : 'मन्दिर का नाम',
                (v) => _required(v, 200),
                wrap: true,
              ),
              _field(
                _cityController,
                _english ? 'City' : 'शहर',
                (v) => _required(v, 100),
                wrap: true,
              ),
              _field(
                _addressController,
                _english ? 'Address (optional)' : 'पता (वैकल्पिक)',
                (v) => _optional(v, 500),
                wrap: true,
              ),
              _field(
                _descriptionController,
                _english ? 'Description (optional)' : 'विवरण (वैकल्पिक)',
                (v) => _optional(v, 1000),
                maxLines: 4,
              ),
              _field(
                _photoController,
                _english ? 'Photo URL (optional)' : 'फोटो लिंक (वैकल्पिक)',
                _photo,
                keyboardType: TextInputType.url,
              ),
              _field(
                _contactController,
                _english
                    ? 'Contact number (optional)'
                    : 'संपर्क नंबर (वैकल्पिक)',
                (v) {
                  final error = _optional(v, 20);
                  final phone = v?.trim() ?? '';
                  if (error != null || phone.isEmpty) return error;
                  if (phone == widget.temple?.contact?.trim()) return null;
                  if (templeDialNumber(phone) != null) return null;
                  return _english
                      ? 'Enter a valid phone number'
                      : 'मान्य फ़ोन नंबर दर्ज करें';
                },
                keyboardType: TextInputType.phone,
                wrap: true,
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
