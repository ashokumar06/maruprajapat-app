import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:provider/provider.dart';
import '../../config/theme_config.dart';
import '../../providers/auth_provider.dart';
import '../../services/api_error.dart';
import '../widgets/route_owner.dart';
import '../forms/form_validation.dart';

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> with RouteOwner<EditProfileScreen> {
  late final String? _draftUid;

  @override
  bool get isOwner => super.isOwner && _draftUid == ownerUid;
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _nameController;
  late TextEditingController _fatherNameController;
  late TextEditingController _villageController;
  late TextEditingController _districtController;
  late TextEditingController _gotraController;
  late TextEditingController _phoneController;

  late final Map<String, String> _initialData;
  bool _hasChanges = false;
  Map<String, String> get _profileData => {
      'full_name': _nameController.text.trim(),
      'father_name': _fatherNameController.text.trim(),
      'village': _villageController.text.trim(),
      'district': _districtController.text.trim(),
      'gotra': _gotraController.text.trim(),
      'phone': normalizeDevanagariDigits(_phoneController.text.trim()),
    };

  bool _isSaving = false;

  String _label(String english, String hindi) =>
      Localizations.localeOf(context).languageCode == 'en' ? english : hindi;

  @override
  void initState() {
    super.initState();
    final user = context.read<AuthProvider>().currentUserModel;
    _draftUid = user?.uid;
    _nameController = TextEditingController(text: user?.fullName ?? '');
    _fatherNameController = TextEditingController(text: user?.fatherName ?? '');
    _villageController = TextEditingController(text: user?.village ?? '');
    _districtController = TextEditingController(text: user?.district ?? '');
    _gotraController = TextEditingController(text: user?.gotra ?? '');
    _phoneController = TextEditingController(text: user?.contactNumber ?? '');
    _initialData = _profileData;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _fatherNameController.dispose();
    _villageController.dispose();
    _districtController.dispose();
    _gotraController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _confirmDiscard() async {
    final discard = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        title: Text(_label('Discard changes?', 'बदलाव छोड़ें?')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(_label('Keep editing', 'संपादन जारी रखें')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(_label('Discard', 'छोड़ें')),
          ),
        ],
      ),
    );
    if (mounted && isOwner && discard == true && !_isSaving && ModalRoute.of(context)?.isCurrent == true) {
      Navigator.pop(context);
    }
  }

  Future<void> _saveProfile() async {
    if (!isOwner || _isSaving || !validateAndRevealError(_formKey.currentState!)) return;
    setState(() => _isSaving = true);

    try {
      final authProvider = context.read<AuthProvider>();
      await authProvider.updateProfile(_profileData, uid: ownerUid!);
      if (mounted && isOwner) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_label('Profile updated successfully', 'प्रोफाइल सफलतापूर्वक अपडेट हो गई'))),
        );
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted && isOwner) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(apiErrorMessage(context, e)), backgroundColor: ThemeConfig.error),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget buildOwnerView(BuildContext context) {
    final formTitle = _label('Edit profile', 'प्रोफाइल एडिट करें');
    final headerHeight = MediaQuery.textScalerOf(context).scale(22) * 1.5 + 24;
    final scaffold = Scaffold(
      backgroundColor: ThemeConfig.background,
      appBar: AppBar(
        automaticallyImplyLeading: !_isSaving,
        toolbarHeight: headerHeight < kToolbarHeight ? kToolbarHeight : headerHeight,
        title: Tooltip(
          message: formTitle,
          excludeFromSemantics: true,
          child: Text(
            formTitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: ThemeConfig.textPrimary),
          ),
        ),
        backgroundColor: Colors.white,
        elevation: 0,
        iconTheme: const IconThemeData(color: ThemeConfig.textPrimary),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Form(
          key: _formKey,
          onChanged: () {
            final changed = !mapEquals(_profileData, _initialData);
            if (changed != _hasChanges) setState(() => _hasChanges = changed);
          },
          child: Column(
            children: [
              _buildTextField(_label('Full name', 'पूरा नाम'), _nameController, Icons.person, true),
              const SizedBox(height: 16),
              _buildTextField(_label('Father’s name', 'पिता का नाम'), _fatherNameController, Icons.person_outline, false),
              const SizedBox(height: 16),
              _buildTextField(_label('Phone number', 'फोन नंबर'), _phoneController, Icons.phone, false, TextInputType.phone),
              const SizedBox(height: 16),
              _buildTextField(_label('Village', 'गाँव'), _villageController, Icons.home, false),
              const SizedBox(height: 16),
              _buildTextField(_label('District', 'जिला'), _districtController, Icons.location_city, false),
              const SizedBox(height: 16),
              _buildTextField(_label('Gotra', 'गोत्र'), _gotraController, Icons.groups, false),
              const SizedBox(height: 32),
              ConstrainedBox(
                constraints: const BoxConstraints(minWidth: double.infinity, minHeight: 50),
                child: ElevatedButton(
                  onPressed: _isSaving ? null : _saveProfile,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: ThemeConfig.primary,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: _isSaving
                      ? const CircularProgressIndicator(color: Colors.white)
                      : Text(_label('Save', 'सुरक्षित करें'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return PopScope(
      canPop: !_isSaving && !_hasChanges,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_isSaving && _hasChanges) _confirmDiscard();
      },
      child: scaffold,
    );
  }

  Widget _buildTextField(String label, TextEditingController controller, IconData icon, bool isRequired, [TextInputType type = TextInputType.text]) {
    final wrap = type == TextInputType.text;
    return TextFormField(
      autovalidateMode: AutovalidateMode.onUserInteractionIfError,
      enabled: !_isSaving,
      controller: controller,
      keyboardType: type,
      minLines: 1,
      maxLines: wrap ? null : 1,
      textInputAction: TextInputAction.done,
      inputFormatters: wrap ? [FilteringTextInputFormatter.singleLineFormatter] : null,
      decoration: InputDecoration(
        errorMaxLines: 12,
        labelText: label,
        prefixIcon: Icon(icon, color: ThemeConfig.textHint),
        filled: true,
        fillColor: ThemeConfig.surface,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
      ),
      validator: (value) {
        if (isRequired && (value == null || value.trim().isEmpty)) {
          return _label('$label is required', '$label अनिवार्य है');
        }
        if (controller == _phoneController) {
          final phone = value?.trim() ?? '';
          if (phone.runes.length > 20) {
            return _label('Enter at most 20 characters', 'अधिकतम 20 अक्षर लिखें');
          }
          if (phone.isNotEmpty && memberDialNumber(phone) == null) {
            return _label('Enter a valid phone number', 'मान्य फ़ोन नंबर दर्ज करें');
          }
        }
        return null;
      },
    );
  }
}
