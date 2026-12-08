import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../config/theme_config.dart';
import '../../providers/explore_provider.dart';

class CreateBusinessScreen extends StatefulWidget {
  const CreateBusinessScreen({super.key});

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

  String? _required(String? v) =>
      (v == null || v.trim().isEmpty) ? 'यह क्षेत्र अनिवार्य है' : null;

  String? _phone(String? v) {
    final t = v?.trim().replaceAll(' ', '') ?? '';
    if (t.isEmpty) return null;
    return _phoneRegex.hasMatch(t) ? null : 'मान्य मोबाइल नंबर दर्ज करें';
  }

  String? _emailCheck(String? v) {
    final t = v?.trim() ?? '';
    if (t.isEmpty) return null;
    return _emailRegex.hasMatch(t) ? null : 'मान्य ईमेल दर्ज करें';
  }

  String? _url(String? v) {
    final t = v?.trim() ?? '';
    if (t.isEmpty) return null;
    final uri = Uri.tryParse(t);
    final ok = uri != null &&
        (uri.scheme == 'http' || uri.scheme == 'https') &&
        uri.host.isNotEmpty;
    return ok ? null : 'मान्य वेबसाइट (https://...) दर्ज करें';
  }

  String? _opt(TextEditingController c) {
    final t = c.text.trim();
    return t.isEmpty ? null : t;
  }

  Future<void> _submit() async {
    if (_isSubmitting || !_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() => _isSubmitting = true);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final error = await context.read<ExploreProvider>().createBusiness({
      'business_name': _businessName.text.trim(),
      'owner_name': _ownerName.text.trim(),
      'category': _category.text.trim(),
      'description': _opt(_description),
      'address': _opt(_address),
      'mobile': _opt(_mobile)?.replaceAll(' ', ''),
      'whatsapp': _opt(_whatsapp)?.replaceAll(' ', ''),
      'email': _opt(_email),
      'website_url': _opt(_website),
    });
    if (!mounted) return;
    setState(() => _isSubmitting = false);
    if (error != null) {
      messenger.showSnackBar(SnackBar(content: Text(error)));
      return;
    }
    messenger.showSnackBar(
      const SnackBar(
        backgroundColor: Colors.green,
        content: Text('व्यवसाय जमा हो गया। एडमिन की स्वीकृति के बाद दिखेगा।'),
      ),
    );
    navigator.pop();
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    bool required = false,
    int maxLength = 100,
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
        textInputAction:
            maxLines > 1 ? TextInputAction.newline : TextInputAction.next,
        autovalidateMode: AutovalidateMode.onUserInteraction,
        decoration: InputDecoration(
          labelText: required ? '$label *' : label,
          counterText: '',
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        ),
        validator: validator ?? (required ? _required : null),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scaffold = Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        automaticallyImplyLeading: !_isSubmitting,
        title: const Text(
          'अपना व्यवसाय जोड़ें',
          style: TextStyle(
              color: ThemeConfig.textPrimary, fontWeight: FontWeight.bold),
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
              _field(_businessName, 'व्यवसाय का नाम', required: true),
              _field(_ownerName, 'मालिक का नाम', required: true),
              _field(_category, 'श्रेणी', required: true, maxLength: 50),
              _field(_description, 'विवरण', maxLength: 1000, maxLines: 4),
              _field(_address, 'पता', maxLength: 300, maxLines: 2),
              _field(_mobile, 'मोबाइल',
                  maxLength: 15,
                  keyboardType: TextInputType.phone,
                  validator: _phone),
              _field(_whatsapp, 'व्हाट्सएप',
                  maxLength: 15,
                  keyboardType: TextInputType.phone,
                  validator: _phone),
              _field(_email, 'ईमेल',
                  maxLength: 254,
                  keyboardType: TextInputType.emailAddress,
                  validator: _emailCheck),
              _field(_website, 'वेबसाइट',
                  maxLength: 300,
                  keyboardType: TextInputType.url,
                  validator: _url),
              const SizedBox(height: 8),
              ElevatedButton(
                onPressed: _isSubmitting ? null : _submit,
                style: ElevatedButton.styleFrom(
                  backgroundColor: ThemeConfig.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
                child: _isSubmitting
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white),
                      )
                    : const Text('स्वीकृति हेतु जमा करें'),
              ),
            ],
          ),
        ),
      ),
    );
    return PopScope(canPop: !_isSubmitting, child: scaffold);
  }
}
