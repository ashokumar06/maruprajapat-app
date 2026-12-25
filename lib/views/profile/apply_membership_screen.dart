import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../config/theme_config.dart';
import '../../providers/auth_provider.dart';
import '../../providers/membership_provider.dart';
import '../../services/api_error.dart';
import '../widgets/route_owner.dart';
import '../forms/form_validation.dart';

class ApplyMembershipScreen extends StatefulWidget {
  const ApplyMembershipScreen({super.key});

  @override
  State<ApplyMembershipScreen> createState() => _ApplyMembershipScreenState();
}

class _ApplyMembershipScreenState extends State<ApplyMembershipScreen> with RouteOwner<ApplyMembershipScreen> {
  bool get _isEnglish => Localizations.localeOf(context).languageCode == 'en';

  String _text(String english, String hindi) => _isEnglish ? english : hindi;

  final _formKey = GlobalKey<FormState>();

  late TextEditingController _fullNameController;
  late TextEditingController _fatherNameController;
  late TextEditingController _motherNameController;
  late TextEditingController _villageController;
  late TextEditingController _districtController;
  late TextEditingController _gotraController;
  late TextEditingController _phoneController;
  late TextEditingController _occupationController;
  late TextEditingController _educationController;
  late TextEditingController _referenceController;

  bool _isSubmitting = false;
  late final Map<TextEditingController, String> _initialDraft;

  bool get _hasChanges => _initialDraft.entries.any(
      (entry) => entry.key.text != entry.value,
  );

  Map<TextEditingController, String> _snapshotDraft() {
    final controllers = [
      _fullNameController,
      _fatherNameController,
      _motherNameController,
      _villageController,
      _districtController,
      _gotraController,
      _phoneController,
      _occupationController,
      _educationController,
      _referenceController,
    ];
    return {for (final field in controllers) field: field.text};
  }

  Future<void> _onPop(bool didPop, Object? result) async {
    if (didPop || _isSubmitting) return;
    final english = _isEnglish;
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
    if (mounted && discard == true) Navigator.pop(context, result);
  }

  @override
  void initState() {
    super.initState();
    final profile = context.read<AuthProvider>().currentUserModel;
    final user = profile?.uid == ownerUid ? profile : null;
    final latestReq = context.read<MembershipProvider>().latestFor(ownerUid);

    _fullNameController = TextEditingController(text: latestReq?.fullName ?? user?.fullName ?? '');
    _fatherNameController = TextEditingController(text: latestReq?.fatherName ?? user?.fatherName ?? '');
    _motherNameController = TextEditingController(text: latestReq?.motherName ?? '');
    _villageController = TextEditingController(text: latestReq?.village ?? user?.village ?? '');
    _districtController = TextEditingController(text: latestReq?.district ?? user?.district ?? '');
    _gotraController = TextEditingController(text: latestReq?.gotra ?? user?.gotra ?? '');
    _phoneController = TextEditingController(text: latestReq?.contactNumber ?? user?.contactNumber ?? '');
    _occupationController = TextEditingController(text: latestReq?.occupation ?? '');
    _educationController = TextEditingController(text: latestReq?.education ?? '');
    _referenceController = TextEditingController(text: latestReq?.referencePerson ?? '');
    _initialDraft = _snapshotDraft();
  }

  @override
  void dispose() {
    _fullNameController.dispose();
    _fatherNameController.dispose();
    _motherNameController.dispose();
    _villageController.dispose();
    _districtController.dispose();
    _gotraController.dispose();
    _phoneController.dispose();
    _occupationController.dispose();
    _educationController.dispose();
    _referenceController.dispose();
    super.dispose();
  }

  Future<void> _submitApplication() async {
    if (!isOwner || _isSubmitting || !validateAndRevealError(_formKey.currentState!)) return;

    FocusScope.of(context).unfocus();

    setState(() => _isSubmitting = true);

    try {
      final user = context.read<AuthProvider>().currentUserModel;
      final success = await context.read<MembershipProvider>().applyForMembership({
        'full_name': _fullNameController.text.trim(),
        'father_name': _fatherNameController.text.trim(),
        'mother_name': _motherNameController.text.trim(),
        'village': _villageController.text.trim(),
        'district': _districtController.text.trim(),
        'gotra': _gotraController.text.trim(),
        'contact_number': normalizeDevanagariDigits(_phoneController.text.trim()),
        'occupation': _occupationController.text.trim().isEmpty ? null : _occupationController.text.trim(),
        'education': _educationController.text.trim().isEmpty ? null : _educationController.text.trim(),
        'reference_person': _referenceController.text.trim().isEmpty ? null : _referenceController.text.trim(),
        'profile_photo_url': user?.uid == ownerUid ? user!.profilePhotoUrl : '',
        'aadhaar_front_url': null,
        'aadhaar_back_url': null,
      }, uid: ownerUid!, isEnglish: _isEnglish);

      if (success && mounted && isOwner) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_text('Membership application submitted for admin review.', 'सदस्यता आवेदन सफलतापूर्वक जमा हो गया है। व्यवस्थापक द्वारा समीक्षा की जाएगी।')),
            backgroundColor: ThemeConfig.success,
          ),
        );
        Navigator.pop(context);
      } else if (mounted && isOwner) {
        final errorMsg = context.read<MembershipProvider>().error ?? _text('Could not submit your application.', 'आवेदन जमा करने में विफल रहा।');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(errorMsg),
            backgroundColor: ThemeConfig.error,
          ),
        );
      }
    } catch (e) {
      if (mounted && isOwner) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(apiErrorMessage(context, e)),
            backgroundColor: ThemeConfig.error,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget buildOwnerView(BuildContext context) {
    final formTitle = _text('Apply for membership', 'सदस्यता के लिए आवेदन');
    final headerHeight = MediaQuery.textScalerOf(context).scale(22) * 1.5 + 24;
    final scaffold = Scaffold(
      backgroundColor: ThemeConfig.background,
      appBar: AppBar(
        automaticallyImplyLeading: !_isSubmitting,
        toolbarHeight: headerHeight < kToolbarHeight ? kToolbarHeight : headerHeight,
        title: Tooltip(
          message: formTitle,
          excludeFromSemantics: true,
          child: Text(
            formTitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: ThemeConfig.textPrimary, fontWeight: FontWeight.bold),
          ),
        ),
        backgroundColor: Colors.white,
        elevation: 0,
        iconTheme: const IconThemeData(color: ThemeConfig.textPrimary),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20.0),
        child: Form(
          onChanged: () => setState(() {}),
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Info Banner
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: ThemeConfig.primary.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: ThemeConfig.primary.withOpacity(0.2)),
                ),
                child: Row(
                  children: [
                    Icon(Icons.info_outline, color: ThemeConfig.primary, size: 24),
                    SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        _text('Check your details before submitting. An admin will review your application before approving your membership.', 'कृपया सभी जानकारी सही भरें। आपके विवरण की व्यवस्थापक (Admin) द्वारा जाँच की जाएगी, जिसके बाद आपकी सदस्यता स्वीकृत की जाएगी।'),
                        style: TextStyle(
                          color: ThemeConfig.textPrimary,
                          fontSize: 13,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              Text(
                _text('Personal details', 'व्यक्तिगत विवरण'),
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: ThemeConfig.primary,
                ),
              ),
              const SizedBox(height: 12),
              _buildTextField(_text('Full name *', 'पूरा नाम (Full Name) *'), _fullNameController, Icons.person, true),
              const SizedBox(height: 16),
              _buildTextField(_text('Father’s name *', 'पिता का नाम (Father\'s Name) *'), _fatherNameController, Icons.person_outline, true),
              const SizedBox(height: 16),
              _buildTextField(_text('Mother’s name *', 'माता का नाम (Mother\'s Name) *'), _motherNameController, Icons.person_outline, true),
              const SizedBox(height: 16),
              _buildTextField(_text('Phone number *', 'फोन नंबर (Phone Number) *'), _phoneController, Icons.phone, true, TextInputType.phone),
              const SizedBox(height: 16),
              _buildTextField(_text('Gotra *', 'गोत्र (Gotra) *'), _gotraController, Icons.groups_outlined, true),

              const SizedBox(height: 24),
              Text(
                _text('Address', 'पता (Address)'),
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: ThemeConfig.primary,
                ),
              ),
              const SizedBox(height: 12),
              _buildTextField(_text('Village *', 'गाँव (Village) *'), _villageController, Icons.home_outlined, true),
              const SizedBox(height: 16),
              _buildTextField(_text('District *', 'जिला (District) *'), _districtController, Icons.location_city_outlined, true),

              const SizedBox(height: 24),
              Text(
                _text('Other details (optional)', 'अन्य विवरण (Optional)'),
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: ThemeConfig.primary,
                ),
              ),
              const SizedBox(height: 12),
              _buildTextField(_text('Occupation', 'व्यवसाय (Occupation)'), _occupationController, Icons.work_outline, false),
              const SizedBox(height: 16),
              _buildTextField(_text('Education', 'शिक्षा (Education)'), _educationController, Icons.school_outlined, false),
              const SizedBox(height: 16),
              _buildTextField(_text('Reference (community member)', 'संदर्भ व्यक्ति (Reference Person) — समाज का कोई सदस्य'), _referenceController, Icons.handshake_outlined, false),

              const SizedBox(height: 32),
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 50),
                child: ElevatedButton(
                  onPressed: _isSubmitting ? null : _submitApplication,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: ThemeConfig.primary,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: _isSubmitting
                      ? const CircularProgressIndicator(color: Colors.white)
                      : Text(
                          _text('Submit application', 'आवेदन जमा करें'),
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white),
                        ),
                ),
              ),
              const SizedBox(height: 40),
            ],
          ),
        ),
      ),
    );
    return PopScope<Object?>(
      canPop: !_isSubmitting && !_hasChanges,
      onPopInvokedWithResult: _onPop,
      child: scaffold,
    );
  }

  Widget _buildTextField(
    String label,
    TextEditingController controller,
    IconData icon,
    bool isRequired, [
    TextInputType type = TextInputType.text,
  ]) {
    return TextFormField(
      controller: controller,
      readOnly: _isSubmitting,
      keyboardType: type,
      minLines: 1,
      maxLines: type == TextInputType.phone ? null : 6,
      textInputAction: TextInputAction.done,
      inputFormatters: [FilteringTextInputFormatter.singleLineFormatter],
      decoration: InputDecoration(
        errorMaxLines: 12,
        labelText: label,
        prefixIcon: Icon(icon, color: ThemeConfig.textHint),
        filled: true,
        fillColor: ThemeConfig.surface,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
      ),
      autovalidateMode: AutovalidateMode.onUserInteractionIfError,
      validator: (value) {
        if (isRequired && (value == null || value.trim().isEmpty)) {
          return _text('This field is required', '$label अनिवार्य है');
        }
        final limit = controller == _phoneController ? 20 : 255;
        if ((value ?? "").trim().runes.length > limit) {
          return _text(
            "Enter at most $limit characters",
            "अधिकतम $limit अक्षर लिखें",
          );
        }
        if (controller == _phoneController) {
          final phone = value?.trim() ?? '';
          if (phone.isNotEmpty && memberDialNumber(phone) == null) {
            return _text('Enter a valid phone number', 'मान्य फ़ोन नंबर दर्ज करें');
          }
        }
        return null;
      },
    );
  }
}
