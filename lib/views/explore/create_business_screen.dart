import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../config/theme_config.dart';
import '../../models/business_model.dart';
import '../../providers/explore_provider.dart';
import '../forms/form_validation.dart';

class CreateBusinessScreen extends StatefulWidget {
  const CreateBusinessScreen({super.key, this.existing});

  /// When set, the form edits this business (PUT) instead of creating one.
  final BusinessModel? existing;

  @override
  State<CreateBusinessScreen> createState() => _CreateBusinessScreenState();
}

class _CreateBusinessScreenState extends State<CreateBusinessScreen> {
  final _formKey = GlobalKey<FormState>();
  final _businessName = TextEditingController();
  final _ownerName = TextEditingController();
  final _category = TextEditingController();
  final _description = TextEditingController();
  final _address = TextEditingController();
  final _mobile = TextEditingController();
  final _whatsapp = TextEditingController();
  final _email = TextEditingController();
  final _website = TextEditingController();
  bool _isSubmitting = false;

  static final _phoneRegex = RegExp(r'^\+?[0-9]{10,13}$');
  static final _emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  bool get _english => Localizations.localeOf(context).languageCode == 'en';
  String _label(String hindi, String english) => _english ? english : hindi;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final b = widget.existing;
    if (b != null) {
      _businessName.text = b.businessName;
      _ownerName.text = b.ownerName;
      _category.text = b.category;
      _description.text = b.description ?? '';
      _address.text = b.address ?? '';
      _mobile.text = b.mobile ?? '';
      _whatsapp.text = b.whatsapp ?? '';
      _email.text = b.email ?? '';
      _website.text = b.websiteUrl ?? '';
    }
  }

  @override
  void dispose() {
    for (final c in [
      _businessName,
      _ownerName,
      _category,
      _description,
      _address,
      _mobile,
      _whatsapp,
      _email,
      _website,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _required(String? v) => (v == null || v.trim().isEmpty)
      ? _label('यह क्षेत्र अनिवार्य है', 'This field is required')
      : null;

  String? _normalizedPhone(String? value) {
    final raw = value?.trim() ?? '';
    if (raw.isEmpty) return null;
    // Validate after removing formatting so pasted numbers keep every digit.
    final number = normalizeDevanagariDigits(raw).replaceAll(RegExp(r'[\s().-]'), '');
    if (RegExp(r'^0091[0-9]{10}$').hasMatch(number)) {
      return '+${number.substring(2)}';
    }
    return number;
  }

  String? _phone(String? v) {
    final t = _normalizedPhone(v);
    if (t == null) return null;
    return _phoneRegex.hasMatch(t)
        ? null
        : _label('मान्य मोबाइल नंबर दर्ज करें', 'Enter a valid mobile number');
  }

  String? _emailCheck(String? v) {
    final t = v?.trim() ?? '';
    if (t.isEmpty) return null;
    return _emailRegex.hasMatch(t)
        ? null
        : _label('मान्य ईमेल दर्ज करें', 'Enter a valid email address');
  }

  String? _url(String? v) {
    final t = v?.trim() ?? '';
    if (t.isEmpty) return null;
    final uri = Uri.tryParse(t);
    final ok =
        uri != null &&
        (uri.scheme == 'http' || uri.scheme == 'https') &&
        uri.host.isNotEmpty;
    return ok
        ? null
        : _label(
            'मान्य वेबसाइट (https://...) दर्ज करें',
            'Enter a valid website URL (https://...)',
          );
  }

  String? _opt(TextEditingController c) {
    final t = c.text.trim();
    return t.isEmpty ? null : t;
  }

  Future<void> _submit() async {
    if (_isSubmitting || !validateAndRevealError(_formKey.currentState!)) {
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _isSubmitting = true);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final provider = context.read<ExploreProvider>();
    final payload = <String, dynamic>{
      'business_name': _businessName.text.trim(),
      'owner_name': _ownerName.text.trim(),
      'category': _category.text.trim(),
      'description': _opt(_description),
      'address': _opt(_address),
      'mobile': _normalizedPhone(_mobile.text),
      'whatsapp': _normalizedPhone(_whatsapp.text),
      'email': _opt(_email),
      'website_url': _opt(_website),
    };
    final existing = widget.existing;
    final error = existing != null
        ? await provider.updateBusiness(
            existing.id,
            payload,
            isEnglish: _english,
          )
        : await provider.createBusiness(payload, isEnglish: _english);
    if (!mounted) return;
    setState(() => _isSubmitting = false);
    if (error != null) {
      messenger.showSnackBar(SnackBar(content: Text(error)));
      return;
    }
    messenger.showSnackBar(
      SnackBar(
        backgroundColor: Colors.green,
        content: Text(
          _isEdit
              ? _label(
                  'व्यवसाय अपडेट हुआ। एडमिन की स्वीकृति के बाद दिखेगा।',
                  'Business updated. It will appear after admin approval.',
                )
              : _label(
                  'व्यवसाय जमा हो गया। एडमिन की स्वीकृति के बाद दिखेगा।',
                  'Business submitted. It will appear after admin approval.',
                ),
        ),
      ),
    );
    navigator.pop(true);
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    bool required = false,
    int? maxLength,
    int? databaseLimit,
    int maxLines = 1,
    TextInputType? keyboardType,
    String? Function(String?)? validator,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: controller,
        enabled: !_isSubmitting,
        maxLength: maxLength,
        maxLines: maxLines,
        keyboardType: keyboardType,
        textInputAction: maxLines > 1
            ? TextInputAction.newline
            : TextInputAction.next,
        autovalidateMode: AutovalidateMode.onUserInteraction,
        decoration: InputDecoration(
          labelText: required ? '$label *' : label,
          counterText: '',
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 12,
          ),
        ),
        validator: (value) {
          // PostgreSQL counts code points, Flutter maxLength counts graphemes.
          if (databaseLimit != null &&
              (value?.trim().runes.length ?? 0) > databaseLimit) {
            return _label(
              'अधिकतम $databaseLimit अक्षर',
              'Maximum $databaseLimit characters',
            );
          }
          return validator?.call(value) ?? (required ? _required(value) : null);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scaffold = Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        automaticallyImplyLeading: !_isSubmitting,
        title: Text(
          _isEdit
              ? _label('व्यवसाय संपादित करें', 'Edit business')
              : _label('अपना व्यवसाय जोड़ें', 'Add your business'),
          style: const TextStyle(
            color: ThemeConfig.textPrimary,
            fontWeight: FontWeight.bold,
          ),
        ),
        backgroundColor: Colors.white,
        elevation: 0.5,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _field(
                _businessName,
                _label('व्यवसाय का नाम', 'Business name'),
                required: true,
                databaseLimit: 500,
              ),
              _field(
                _ownerName,
                _label('मालिक का नाम', 'Owner name'),
                required: true,
                databaseLimit: 255,
              ),
              _field(
                _category,
                _label('श्रेणी', 'Category'),
                required: true,
                databaseLimit: 100,
              ),
              _field(
                _description,
                _label('विवरण', 'Description'),
                maxLength: 1000,
                maxLines: 4,
              ),
              _field(
                _address,
                _label('पता', 'Address'),
                maxLength: 300,
                maxLines: 2,
              ),
              _field(
                _mobile,
                _label('मोबाइल', 'Mobile number'),
                keyboardType: TextInputType.phone,
                validator: _phone,
              ),
              _field(
                _whatsapp,
                _label('व्हाट्सएप', 'WhatsApp'),
                keyboardType: TextInputType.phone,
                validator: _phone,
              ),
              _field(
                _email,
                _label('ईमेल', 'Email'),
                databaseLimit: 255,
                keyboardType: TextInputType.emailAddress,
                validator: _emailCheck,
              ),
              _field(
                _website,
                _label('वेबसाइट', 'Website'),
                maxLength: 300,
                keyboardType: TextInputType.url,
                validator: _url,
              ),
              const SizedBox(height: 8),
              ElevatedButton(
                onPressed: _isSubmitting ? null : _submit,
                style: ElevatedButton.styleFrom(
                  backgroundColor: ThemeConfig.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                child: _isSubmitting
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Text(
                        _isEdit
                            ? _label('बदलाव सहेजें', 'Save changes')
                            : _label(
                                'स्वीकृति हेतु जमा करें',
                                'Submit for approval',
                              ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
    return PopScope(canPop: !_isSubmitting, child: scaffold);
  }
}
