import 'dart:io';

import '../home/photo_url.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'pratibha_category.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:image_picker/image_picker.dart';
import 'package:dio/dio.dart';
import '../../config/theme_config.dart';
import 'package:provider/provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/honours_provider.dart';
import '../../providers/news_provider.dart';
import '../../services/api_client.dart';
import '../forms/form_validation.dart';


class ApplyHonourScreen extends StatefulWidget {
  final bool isAdminOrMember;
  final bool isBhamashah;
  final BhamashahModel? editBhamashah;
  final PratibhaModel? editPratibha;
  
  const ApplyHonourScreen({
    super.key, 
    this.isAdminOrMember = false,
    this.isBhamashah = false,
    this.editBhamashah,
    this.editPratibha,
  });

  @override
  State<ApplyHonourScreen> createState() => _ApplyHonourScreenState();
}

class _ApplyHonourScreenState extends State<ApplyHonourScreen> {
  late final String? _uid;

  @override
  void initState() {
    super.initState();
    _uid = context.read<AuthProvider>().firebaseUser?.uid;
  }

  @override
  Widget build(BuildContext context) {
    final uid = _uid;
    if (uid == null || !_ownsDraft(context.watch<AuthProvider>(), uid)) {
      return Scaffold(
        appBar: AppBar(),
        body: Center(child: Text(_accountMessage(context))),
      );
    }
    return _HonourEditor(uid, widget);
  }
}

bool _ownsDraft(AuthProvider auth, String uid) =>
    auth.firebaseUser?.uid == uid && auth.currentUserModel?.uid == uid;

String _accountMessage(BuildContext context) =>
    Localizations.localeOf(context).languageCode == 'en'
        ? 'Sign in and reopen the application.'
        : 'साइन इन करें और आवेदन फिर से खोलें।';

class _HonourEditor extends StatefulWidget {
  const _HonourEditor(this.uid, this.settings);

  final String uid;
  final ApplyHonourScreen settings;
  bool get isBhamashah => settings.isBhamashah;
  bool get isAdminOrMember => settings.isAdminOrMember;
  BhamashahModel? get editBhamashah => settings.editBhamashah;
  PratibhaModel? get editPratibha => settings.editPratibha;

  @override
  State<_HonourEditor> createState() => _HonourEditorState();
}

class _HonourEditorState extends State<_HonourEditor> {
  bool get _sameAccount =>
      _ownsDraft(context.read<AuthProvider>(), widget.uid);

  final _stepScroll = ScrollController();
  int _currentStep = 0;
  final _formKey0 = GlobalKey<FormState>();
  final _formKey1 = GlobalKey<FormState>();
  
  String? _photoUrl;
  bool _isUploading = false;
  bool _photoReplacementPending = false;
  bool _isSubmitting = false;
  
  bool get _isEditMode => widget.editBhamashah != null || widget.editPratibha != null;


  // Category (Only for Pratibha)
  String _selectedCategory = 'Anya';
  static final List<Map<String, dynamic>> _categories = [
    {'id': 'Shiksha', 'icon': Icons.school, 'color': Colors.blue},
    {'id': 'Sarkari Seva', 'icon': Icons.account_balance, 'color': Colors.red},
    {'id': 'Pratiyogi Pariksha', 'icon': Icons.military_tech, 'color': Colors.orange},
    {'id': 'Khel', 'icon': Icons.emoji_events, 'color': Colors.yellow.shade700},
    {'id': 'Seva', 'icon': Icons.favorite, 'color': Colors.pink},
    {'id': 'Kala', 'icon': Icons.palette, 'color': Colors.deepOrange},
    {'id': 'Vyavsay', 'icon': Icons.business_center, 'color': Colors.brown},
    {'id': 'Anya', 'icon': Icons.more_horiz, 'color': Colors.grey},
  ];

  // Info fields
  final _nameCtrl = TextEditingController();
  final _fatherNameCtrl = TextEditingController();
  final _dobCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _districtCtrl = TextEditingController();
  final _mobileCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();

  // Achievement fields (Pratibha)
  final _achievementCtrl = TextEditingController();
  final _yearCtrl = TextEditingController();
  final _instituteCtrl = TextEditingController();
  final _rankCtrl = TextEditingController();
  final _locationCtrl = TextEditingController();
  
  // Details (Both)
  final _detailsCtrl = TextEditingController();
  
  // Donation fields (Bhamashah)
  final _donationAmountCtrl = TextEditingController();

  late final _controllers = [
    _nameCtrl, _fatherNameCtrl, _dobCtrl, _addressCtrl, _districtCtrl,
    _mobileCtrl, _emailCtrl, _achievementCtrl, _yearCtrl, _instituteCtrl,
    _rankCtrl, _locationCtrl, _detailsCtrl, _donationAmountCtrl,
  ];
  late final _textChanges = Listenable.merge(_controllers);
  late final List<String?> _initialDraft;

  List<String?> get _draft => [
    for (final controller in _controllers) controller.text,
    _selectedCategory,
    _photoUrl,
  ];

  Future<void> _onPop(bool didPop, bool? result) async {
    if (didPop || _isSubmitting) return;
    final dialogLabel = _dialogLabel(context);
    final discard = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        scrollable: true,
        title: Text(dialogLabel('बदलाव छोड़ें?', 'Discard changes?')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: Text(dialogLabel('संपादन जारी रखें', 'Keep editing')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(dialogLabel('छोड़ें', 'Discard')),
          ),
        ],
      ),
    );
    if (mounted && _sameAccount && discard == true) Navigator.pop(context, result);
  }

  @override
  void dispose() {
    for (final controller in _controllers) {
      controller.dispose();
    }
    _stepScroll.dispose();
    super.dispose();
  }

  void _goToStep(int step) {
    FocusScope.of(context).unfocus();
    _stepScroll.jumpTo(0);
    setState(() => _currentStep = step);
  }

  @override
  void initState() {
    super.initState();
    if (widget.editBhamashah != null) {
      _nameCtrl.text = widget.editBhamashah!.name;
      _fatherNameCtrl.text = widget.editBhamashah!.fatherHusbandName ?? '';
      _dobCtrl.text = widget.editBhamashah!.dob ?? '';
      _addressCtrl.text = widget.editBhamashah!.address ?? '';
      _districtCtrl.text = widget.editBhamashah!.district ?? '';
      _mobileCtrl.text = widget.editBhamashah!.mobileNumber ?? '';
      _emailCtrl.text = widget.editBhamashah!.email ?? '';
      _donationAmountCtrl.text = widget.editBhamashah!.donationAmount?.toString() ?? '';
      _detailsCtrl.text = widget.editBhamashah!.details ?? '';
      _photoUrl = validatedPhotoUrl(widget.editBhamashah!.photoUrl);
    } else if (widget.editPratibha != null) {
      _nameCtrl.text = widget.editPratibha!.name;
      _fatherNameCtrl.text = widget.editPratibha!.fatherHusbandName ?? '';
      _dobCtrl.text = widget.editPratibha!.dob ?? '';
      _addressCtrl.text = widget.editPratibha!.address ?? '';
      _districtCtrl.text = widget.editPratibha!.district ?? '';
      _mobileCtrl.text = widget.editPratibha!.mobileNumber ?? '';
      _emailCtrl.text = widget.editPratibha!.email ?? '';
      _selectedCategory = widget.editPratibha!.category;
      _achievementCtrl.text = widget.editPratibha!.achievement;
      _yearCtrl.text = widget.editPratibha!.year ?? '';
      _instituteCtrl.text = widget.editPratibha!.instituteDept ?? '';
      _rankCtrl.text = widget.editPratibha!.rankPlace ?? '';
      _locationCtrl.text = widget.editPratibha!.location ?? '';
      _detailsCtrl.text = widget.editPratibha!.details ?? '';
      _photoUrl = validatedPhotoUrl(widget.editPratibha!.photoUrl);
    }
    _initialDraft = _draft;
  }



  Future<void> _pickImage() async {
    if (!mounted || !_sameAccount || _isUploading) return;
    setState(() => _isUploading = true);
    try {
      final pickedFile = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        imageQuality: 70,
      );
      if (!mounted || !_sameAccount || pickedFile == null) return;
      _photoReplacementPending = _photoUrl?.trim().isNotEmpty == true;

      final file = File(pickedFile.path);
      final size = await file.length();
      if (!mounted || !_sameAccount) return;
      if (size > 5 * 1024 * 1024) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(label(
            'फोटो 5 MB से बड़ी है। छोटी फोटो चुनें।',
            'Photo exceeds 5 MB. Choose a smaller photo.',
          ))),
        );
        return;
      }

      var readable = true;
      await precacheImage(
        ResizeImage(FileImage(file), width: 200, allowUpscaling: false),
        context,
        onError: (error, stackTrace) => readable = false,
      );
      if (!mounted || !_sameAccount) return;
      if (!readable) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(label(
            'फोटो खुल नहीं सकी। दूसरी फोटो चुनें।',
            'Cannot open photo. Choose another photo.',
          ))),
        );
        return;
      }

      final formData = FormData.fromMap({
        'file': await MultipartFile.fromFile(pickedFile.path),
        'folder': 'honours',
      });
      if (!mounted || !_sameAccount) return;

      final response = await ApiClient().dio.post(
        '/api/v1/upload/image',
        options: ApiClient.forUser(widget.uid),
        data: formData,
      );
      if (!mounted || !_sameAccount) return;

      final data = response.data;
      final rawUrl = data is Map ? data['url'] : null;
      final url = rawUrl is String ? validatedPhotoUrl(rawUrl) : null;
      if (response.statusCode != 200 ||
          data is! Map ||
          data['success'] != true ||
          url == null) {
        throw const FormatException('Invalid photo upload response');
      }

      setState(() {
        _photoUrl = url;
        _photoReplacementPending = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(label('फोटो अपलोड हो गया!', 'Photo uploaded.'))),
      );
    } catch (error) {
      if (!mounted || !_sameAccount) return;
      final message = error is DioException && error.response?.statusCode == 413
          ? label('फोटो बहुत बड़ी है। छोटी फोटो चुनें।', 'Photo too large. Choose a smaller photo.')
          : label('फोटो अपलोड विफल रहा। फिर से कोशिश करें।', 'Photo upload failed. Try again.');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
    } finally {
      if (mounted && _sameAccount) setState(() => _isUploading = false);
    }
  }

  static String Function(String, String) _dialogLabel(BuildContext context) {
    final english = Localizations.localeOf(context).languageCode == "en";
    return (hi, en) => english ? en : hi;
  }

  String label(String hi, String en) =>
      Localizations.localeOf(context).languageCode == 'en' ? en : hi;

  Future<void> _submit() async {
    if (!mounted || !_sameAccount || _isSubmitting || _isUploading || _photoReplacementPending) return;

    // Validation is done per step.
    if (_photoUrl?.trim().isNotEmpty != true) {
       ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(label('कृपया फोटो अपलोड करें', 'Please upload a photo.'))));
       return;
    }
    
    setState(() => _isSubmitting = true);
    final provider = context.read<HonoursProvider>();
    final isEnglish = Localizations.localeOf(context).languageCode == 'en';
    String? saveError;
    final mobile = normalizeDevanagariDigits(_mobileCtrl.text.trim());
    
    if (widget.isBhamashah) {
      final amount = double.tryParse(
        normalizeDevanagariDigits(_donationAmountCtrl.text.trim()),
      );
      if (_isEditMode) {
        saveError = await provider.updateBhamashah(widget.editBhamashah!.id, {
        'name': _nameCtrl.text,
        'father_husband_name': _fatherNameCtrl.text,
        'dob': _dobCtrl.text,
        'address': _addressCtrl.text,
        'district': _districtCtrl.text,
        'mobile_number': mobile,
        'email': _emailCtrl.text.trim(),
        'photo_url': _photoUrl,
        'donation_amount': amount,
        'details': _detailsCtrl.text,
      }, expectedUid: widget.uid, isEnglish: isEnglish);
      } else {
        saveError = await provider.applyBhamashah({
          'name': _nameCtrl.text,
          'father_husband_name': _fatherNameCtrl.text,
          'dob': _dobCtrl.text,
          'address': _addressCtrl.text,
          'district': _districtCtrl.text,
          'mobile_number': mobile,
          'email': _emailCtrl.text.trim(),
          'photo_url': _photoUrl,
          'donation_amount': amount,
          'details': _detailsCtrl.text,
        }, expectedUid: widget.uid, isEnglish: isEnglish);
      }
    } else {
      if (_isEditMode) {
        saveError = await provider.updatePratibha(widget.editPratibha!.id, {
          'name': _nameCtrl.text,
          'father_husband_name': _fatherNameCtrl.text,
          'dob': _dobCtrl.text,
          'address': _addressCtrl.text,
          'district': _districtCtrl.text,
          'mobile_number': mobile,
          'email': _emailCtrl.text.trim(),
          'photo_url': _photoUrl,
          'category': _selectedCategory,
          'achievement': _achievementCtrl.text,
          'year': _yearCtrl.text,
          'institute_dept': _instituteCtrl.text,
          'rank_place': _rankCtrl.text,
          'location': _locationCtrl.text,
          'details': _detailsCtrl.text,
        }, expectedUid: widget.uid, isEnglish: isEnglish);
      } else {
        saveError = await provider.applyPratibha({
          'name': _nameCtrl.text,
          'father_husband_name': _fatherNameCtrl.text,
          'dob': _dobCtrl.text,
          'address': _addressCtrl.text,
          'district': _districtCtrl.text,
          'mobile_number': mobile,
          'email': _emailCtrl.text.trim(),
          'photo_url': _photoUrl,
          'category': _selectedCategory,
          'achievement': _achievementCtrl.text,
          'year': _yearCtrl.text,
          'institute_dept': _instituteCtrl.text,
          'rank_place': _rankCtrl.text,
          'location': _locationCtrl.text,
          'details': _detailsCtrl.text,
        }, expectedUid: widget.uid, isEnglish: isEnglish);
      }
    }

    if (!mounted || !_sameAccount) return;
    if (saveError == null) {
      var shareFeedback = '';
      if (widget.isAdminOrMember && !_isEditMode) {
        final content = widget.isBhamashah
            ? label(
                'समाज को गर्व है! नए भामाशाह श्री ${_nameCtrl.text} जी ने ₹${_donationAmountCtrl.text} का योगदान दिया है।\nविवरण: ${_detailsCtrl.text}',
                'Thank you to ${_nameCtrl.text} for contributing ₹${_donationAmountCtrl.text} to our community.\nDetails: ${_detailsCtrl.text}',
              )
            : label(
                'समाज को गर्व है! नई प्रतिभा ${_nameCtrl.text} ने ${_achievementCtrl.text} में सफलता प्राप्त की है।\nविवरण: ${_detailsCtrl.text}',
                'Congratulations to ${_nameCtrl.text} on this achievement: ${_achievementCtrl.text}\nDetails: ${_detailsCtrl.text}',
              );
        final uid = widget.uid;
        final wantToPost = await showDialog<bool>(
          context: context,
          builder: (ctx) {
            final dialogLabel = _dialogLabel(ctx);
            if (!mounted || !_ownsDraft(ctx.watch<AuthProvider>(), uid)) {
              return AlertDialog(
                scrollable: true,
                content: Text(_accountMessage(ctx)),
              );
            }
            return AlertDialog(
              scrollable: true,
              title: Text(dialogLabel('न्यूज़ फीड में पोस्ट करें?', 'Post to the news feed?')),
              content: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(dialogLabel(
                    'आपकी अपलोड की गई फोटो के साथ यह संदेश शेयर होगा।',
                    'This message will be shared with the uploaded photo.',
                  )),
                  const SizedBox(height: 12),
                  Text(content),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: Text(dialogLabel('नहीं', 'Skip')),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: Text(dialogLabel('हाँ, पोस्ट करें', 'Post')),
                ),
              ],
            );
          },
        );
        if (wantToPost == true && mounted && _sameAccount) {
          final shared = await context.read<NewsProvider>().createPost(
            expectedUid: widget.uid,
            text: content,
            mediaUrl: _photoUrl,
            postType: _photoUrl != null ? 'image' : 'text',
          );
          if (!mounted || !_sameAccount) return;
          shareFeedback = shared
              ? label(' पोस्ट शेयर कर दी गई है।', ' Shared to the news feed.')
              : label(' न्यूज़ फीड में पोस्ट शेयर नहीं हो सकी।', ' Could not share to the news feed.');
        }
      }

      if (mounted && _sameAccount) {
        final saveFeedback = _isEditMode
            ? label('बदलाव सफलतापूर्वक सहेजे गए हैं।', 'Changes saved.')
            : widget.isAdminOrMember
                ? (widget.isBhamashah
                    ? label('भामाशाह सफलतापूर्वक जोड़ दिया गया है।', 'Bhamashah added.')
                    : label('प्रतिभा सफलतापूर्वक जोड़ दी गई है।', 'Pratibha added.'))
                : label('आवेदन सफलतापूर्वक जमा कर दिया गया है।', 'Application submitted.');
        final messenger = ScaffoldMessenger.of(context);
        Navigator.pop(context, true);
        messenger.showSnackBar(
          SnackBar(
            content: Text('$saveFeedback$shareFeedback'),
            backgroundColor: ThemeConfig.success,
          ),
        );
      }
    } else {
      setState(() => _isSubmitting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(saveError),
          backgroundColor: ThemeConfig.error,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = _isEditMode
          ? (widget.isBhamashah ? label('भामाशाह अपडेट करें', 'Update Bhamashah') : label('प्रतिभा अपडेट करें', 'Update Pratibha'))
          : widget.isAdminOrMember
            ? (widget.isBhamashah ? label('नए भामाशाह जोड़ें', 'Add Bhamashah') : label('नई प्रतिभा जोड़ें', 'Add Pratibha'))
            : (widget.isBhamashah ? label('भामाशाह आवेदन', 'Bhamashah application') : label('प्रतिभा आवेदन', 'Pratibha application'));
    final headerHeight = MediaQuery.textScalerOf(context).scale(18) * 1.5 + 24;
    final scaffold = Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: !_isSubmitting,
        toolbarHeight: headerHeight < kToolbarHeight ? kToolbarHeight : headerHeight,
        title: Tooltip(
          message: title,
          excludeFromSemantics: true,
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        backgroundColor: Colors.white,
        elevation: 0,
        iconTheme: const IconThemeData(color: ThemeConfig.textPrimary),
        titleTextStyle: const TextStyle(color: ThemeConfig.textPrimary, fontWeight: FontWeight.bold, fontSize: 18),
      ),
      backgroundColor: Colors.white,
      body: Theme(
        data: Theme.of(context).copyWith(
          colorScheme: const ColorScheme.light(primary: ThemeConfig.primary),
        ),
        child: Stepper(
            type: StepperType.horizontal,
            controller: _stepScroll,
            currentStep: _currentStep,
            onStepContinue: (_isUploading ||
                    _isSubmitting ||
                    (_currentStep == 2 && _photoReplacementPending))
                ? null
                : () {
                  if (_currentStep == 0) {
                    if (!validateAndRevealError(_formKey0.currentState!)) return;
                  } else if (_currentStep == 1) {
                    if (!validateAndRevealError(_formKey1.currentState!)) return;
                  } else if (_currentStep == 2) {
                    if (_photoUrl?.trim().isNotEmpty != true) {
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(label('कृपया फोटो अपलोड करें', 'Please upload a photo.'))));
                      return;
                    }
                  }

                  if (_currentStep < 3) {
                    _goToStep(_currentStep + 1);
                  } else {
                    _submit();
                  }
                },
            onStepCancel: _isSubmitting ? null : () {
              if (_isSubmitting) return;
              if (_currentStep > 0) {
                _goToStep(_currentStep - 1);
              } else {
                Navigator.maybePop(context);
              }
            },
            controlsBuilder: (context, details) {
              return Padding(
                padding: const EdgeInsets.only(top: 24.0),
                child: Row(
                  children: [
                    if (_currentStep > 0)
                      Expanded(
                        child: OutlinedButton(
                          onPressed: details.onStepCancel,
                          style: OutlinedButton.styleFrom(
                            side: const BorderSide(color: ThemeConfig.border),
                            padding: const EdgeInsets.symmetric(vertical: 14),
                          ),
                          child: Text(label('पीछे जाएं', 'Back'), style: const TextStyle(color: ThemeConfig.textPrimary)),
                        ),
                      ),
                    if (_currentStep > 0) const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: details.onStepContinue,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: ThemeConfig.primary,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        child: Text(
                          _isSubmitting
                              ? label('कृपया प्रतीक्षा करें…', 'Please wait…')
                              : _currentStep == 3
                                  ? (_isEditMode
                                      ? label('बदलाव सहेजें', 'Save changes')
                                      : widget.isAdminOrMember ? label('प्रकाशित करें', 'Publish') : label('जमा करें', 'Submit'))
                                  : label('आगे बढ़ें', 'Next'),
                          style: const TextStyle(color: Colors.white),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
            steps: [
              Step(
                title: const SizedBox.shrink(),
                label: Text(label('जानकारी', 'Info'), style: const TextStyle(fontSize: 10)),
                content: _buildStep1Info(),
                isActive: _currentStep >= 0,
                state: _currentStep > 0 ? StepState.complete : StepState.indexed,
              ),
              Step(
                title: const SizedBox.shrink(),
                label: Text(widget.isBhamashah ? label('योगदान', 'Donation') : label('उपलब्धि', 'Merit'), style: const TextStyle(fontSize: 10)),
                content: widget.isBhamashah ? _buildStep2Donation() : _buildStep2Achievement(),
                isActive: _currentStep >= 1,
                state: _currentStep > 1 ? StepState.complete : StepState.indexed,
              ),
              Step(
                title: const SizedBox.shrink(),
                label: Text(label('फोटो', 'Photo'), style: const TextStyle(fontSize: 10)),
                content: _buildStep3Photo(),
                isActive: _currentStep >= 2,
                state: _currentStep > 2 ? StepState.complete : StepState.indexed,
              ),
              Step(
                title: const SizedBox.shrink(),
                label: Text(label('समीक्षा', 'Review'), style: const TextStyle(fontSize: 10)),
                content: _buildStep4Review(),
                isActive: _currentStep >= 3,
              ),
            ],
          ),
        ),
    );
    return ListenableBuilder(
      listenable: _textChanges,
      child: scaffold,
      builder: (context, child) => PopScope<bool>(
        canPop: !_isSubmitting && !_isUploading && listEquals(_draft, _initialDraft),
        onPopInvokedWithResult: _onPop,
        child: child!,
      ),
    );
  }

  // PostgreSQL varchar limits count code points in the untrimmed payload.
  String? _validateText(String? value, int limit, {String? requiredError}) {
    final text = value ?? '';
    if (requiredError != null && text.trim().isEmpty) return requiredError;
    if (text.runes.length > limit) return label('अधिकतम $limit अक्षर लिखें', 'Use at most $limit characters');
    return null;
  }

  Widget _buildStep1Info() {
    final categories = _categories;
    return Form(
      key: _formKey0,
      autovalidateMode: AutovalidateMode.onUserInteractionIfError,
      child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!widget.isBhamashah) ...[
          Text(_isEditMode ? label('श्रेणी चुनें', 'Select category') : label('किस श्रेणी में आवेदन करना चाहते हैं?', 'Which category are you applying for?'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, constraints) {
              final minWidth = MediaQuery.textScalerOf(context).scale(11) * 7;
              final columns = ((constraints.maxWidth + 10) / (minWidth + 10))
                  .floor()
                  .clamp(1, 3);
              final tileWidth = (constraints.maxWidth - 10 * (columns - 1)) / columns;
              return Wrap(
                spacing: 10,
                runSpacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: List.generate(categories.length, (index) {
                  final cat = categories[index];
                  final isSelected = _selectedCategory == cat['id'];
                  return Semantics(
                    selected: isSelected,
                    child: SizedBox(
                      width: tileWidth,
                      child: OutlinedButton(
                        onPressed: () => setState(() => _selectedCategory = cat['id']),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 96),
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          backgroundColor: isSelected
                              ? ThemeConfig.primary.withValues(alpha: 0.1)
                              : Colors.white,
                          foregroundColor: Theme.of(context).colorScheme.onSurface,
                          side: BorderSide(
                            color: isSelected ? ThemeConfig.primary : ThemeConfig.border,
                            width: isSelected ? 2 : 1,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(cat['icon'], color: cat['color'], size: 32),
                            const SizedBox(height: 8),
                            Text(pratibhaCategoryLabel(context, cat['id']), textAlign: TextAlign.center, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
              );
            },
          ),
          const SizedBox(height: 24),
        ],
        
        Text(widget.isBhamashah ? label('भामाशाह की जानकारी', 'Bhamashah details') : label('व्यक्ति की जानकारी', 'Personal details'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        const SizedBox(height: 16),
        TextFormField(
          controller: _nameCtrl,
          minLines: 1,
          maxLines: 6,
          keyboardType: TextInputType.text,
          textInputAction: TextInputAction.done,
          inputFormatters: [FilteringTextInputFormatter.singleLineFormatter],
          decoration: InputDecoration(errorMaxLines: 12, labelText: label('पूर्ण नाम *', 'Full name *'), border: const OutlineInputBorder()),
          validator: (v) => _validateText(v, 100, requiredError: label('नाम आवश्यक है', 'Name is required')),
        ),
        const SizedBox(height: 16),
        TextFormField(
          controller: _fatherNameCtrl,
          minLines: 1,
          maxLines: 6,
          keyboardType: TextInputType.text,
          textInputAction: TextInputAction.done,
          inputFormatters: [FilteringTextInputFormatter.singleLineFormatter],
          decoration: InputDecoration(errorMaxLines: 12, labelText: label('पिता / पति का नाम *', 'Father’s or husband’s name *'), border: const OutlineInputBorder()),
          validator: (v) => _validateText(v, 100, requiredError: label('यह जानकारी आवश्यक है', 'This field is required')),
        ),
        const SizedBox(height: 16),
        ExcludeSemantics(child: Text(label('जन्म तिथि (DD/MM/YYYY)', 'Date of birth (DD/MM/YYYY)'))),
        const SizedBox(height: 8),
        Semantics(
          label: label('जन्म तिथि (DD/MM/YYYY)', 'Date of birth (DD/MM/YYYY)'),
          child: TextFormField(
            controller: _dobCtrl,
            minLines: 1,
            maxLines: null,
            readOnly: true,
            onTap: () async {
              final today = DateTime.now();
              final first = DateTime(1900);
              final format = DateFormat('dd/MM/yyyy', 'en');
              final saved = format.tryParseStrict(_dobCtrl.text);
              final date = await showDatePicker(
                context: context,
                initialDate: saved == null || saved.isBefore(first) || saved.isAfter(today)
                    ? today
                    : saved,
                firstDate: first,
                lastDate: today,
              );
              if (mounted && _sameAccount && date != null) {
                setState(() => _dobCtrl.text = format.format(date));
              }
            },
            decoration: InputDecoration(
              border: const OutlineInputBorder(),
              suffixIcon: _dobCtrl.text.isEmpty
                  ? const Icon(Icons.calendar_today)
                  : IconButton(
                      tooltip: label('जन्म तिथि हटाएँ', 'Clear date of birth'),
                      icon: const Icon(Icons.clear),
                      onPressed: () => setState(_dobCtrl.clear),
                    ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        TextFormField(
          controller: _addressCtrl,
          decoration: InputDecoration(errorMaxLines: 12, labelText: label('पता *', 'Address *'), border: const OutlineInputBorder()),
          maxLines: 2,
          validator: (v) => _validateText(v, 200, requiredError: label('पता आवश्यक है', 'Address is required')),
        ),
        const SizedBox(height: 16),
        TextFormField(
          controller: _districtCtrl,
          minLines: 1,
          maxLines: 6,
          keyboardType: TextInputType.text,
          textInputAction: TextInputAction.done,
          inputFormatters: [FilteringTextInputFormatter.singleLineFormatter],
          decoration: InputDecoration(errorMaxLines: 12, labelText: label('ज़िला *', 'District *'), border: const OutlineInputBorder()),
          validator: (v) => _validateText(v, 100, requiredError: label('ज़िला आवश्यक है', 'District is required')),
        ),
        const SizedBox(height: 16),
        TextFormField(
          controller: _mobileCtrl,
          minLines: 1,
          maxLines: 6,
          textInputAction: TextInputAction.done,
          inputFormatters: [FilteringTextInputFormatter.singleLineFormatter],
          validator: (v) {
            final error = _validateText(v, 20);
            final phone = v?.trim() ?? '';
            if (error != null || phone.isEmpty) return error;
            if (hasPhoneFormat(phone)) return null;
            return label('मान्य फ़ोन नंबर दर्ज करें', 'Enter a valid phone number');
          },
          decoration: InputDecoration(errorMaxLines: 12, labelText: label('मोबाइल नंबर', 'Mobile number'), border: const OutlineInputBorder()),
          keyboardType: TextInputType.phone,
        ),
        const SizedBox(height: 16),
        TextFormField(
          controller: _emailCtrl,
          minLines: 1,
          maxLines: 6,
          textInputAction: TextInputAction.done,
          inputFormatters: [FilteringTextInputFormatter.singleLineFormatter],
          validator: (value) {
            final email = value?.trim() ?? '';
            final error = _validateText(email, 100);
            if (error != null || email.isEmpty) return error;
            if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
              return label('मान्य ईमेल दर्ज करें', 'Enter a valid email address');
            }
            return null;
          },
          decoration: InputDecoration(errorMaxLines: 12, labelText: label('ईमेल (वैकल्पिक)', 'Email (optional)'), border: const OutlineInputBorder()),
          keyboardType: TextInputType.emailAddress,
          autocorrect: false,
          smartQuotesType: SmartQuotesType.disabled,
          smartDashesType: SmartDashesType.disabled,
        ),
      ],
    ));
  }

  Widget _buildStep2Achievement() {
    return Form(
      key: _formKey1,
      autovalidateMode: AutovalidateMode.onUserInteractionIfError,
      child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label('उपलब्धि विवरण', 'Achievement details'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        const SizedBox(height: 16),
        TextFormField(
          controller: _achievementCtrl,
          minLines: 1,
          maxLines: 6,
          keyboardType: TextInputType.text,
          textInputAction: TextInputAction.done,
          inputFormatters: [FilteringTextInputFormatter.singleLineFormatter],
          decoration: InputDecoration(errorMaxLines: 12, hintMaxLines: 6, labelText: label('परीक्षा / पद / उपलब्धि का नाम *', 'Exam, position or achievement *'), hintText: label('जैसे - RAS, REET, राज्य टॉपर आदि', 'e.g. RAS, REET, state topper'), border: const OutlineInputBorder()),
          validator: (v) => _validateText(v, 200, requiredError: label('उपलब्धि आवश्यक है', 'Achievement is required')),
        ),
        const SizedBox(height: 16),
        TextFormField(
          controller: _yearCtrl,
          readOnly: true,
          onTap: () {
            final today = DateTime.now();
            final year = int.tryParse(normalizeDevanagariDigits(_yearCtrl.text.trim()));
            showDialog(
              context: context,
              builder: (context) {
                return AlertDialog(
                  scrollable: true,
                  title: Text(label('वर्ष चुनें', 'Select year')),
                  content: SizedBox(
                    width: 300,
                    height: 300,
                    child: YearPicker(
                      firstDate: DateTime(1900),
                      lastDate: today,
                      selectedDate: year != null && year >= 1900 && year <= today.year
                          ? DateTime(year)
                          : today,
                      onChanged: (DateTime date) {
                        setState(() {
                          _yearCtrl.text = date.year.toString();
                        });
                        Navigator.pop(context);
                      },
                    ),
                  ),
                );
              },
            );
          },
          decoration: InputDecoration(errorMaxLines: 12, labelText: label('वर्ष *', 'Year *'), border: const OutlineInputBorder(), suffixIcon: const Icon(Icons.calendar_today)),
          validator: (v) => (v?.trim().isEmpty ?? true) ? label('वर्ष आवश्यक है', 'Year is required') : null,
        ),
        const SizedBox(height: 16),
        TextFormField(
          controller: _instituteCtrl,
          minLines: 1,
          maxLines: 6,
          keyboardType: TextInputType.text,
          textInputAction: TextInputAction.done,
          inputFormatters: [FilteringTextInputFormatter.singleLineFormatter],
          validator: (v) => _validateText(v, 150),
          decoration: InputDecoration(errorMaxLines: 12, hintMaxLines: 6, labelText: label('संस्थान / विभाग', 'Institution / department'), hintText: label('संस्थान / विभाग का नाम', 'Name of institution or department'), border: const OutlineInputBorder()),
        ),
        const SizedBox(height: 16),
        TextFormField(
          controller: _rankCtrl,
          minLines: 1,
          maxLines: 6,
          keyboardType: TextInputType.text,
          textInputAction: TextInputAction.done,
          inputFormatters: [FilteringTextInputFormatter.singleLineFormatter],
          validator: (v) => _validateText(v, 100),
          decoration: InputDecoration(errorMaxLines: 12, hintMaxLines: 6, labelText: label('प्राप्त स्थान / रैंक (यदि लागू हो)', 'Rank (if applicable)'), hintText: label('जैसे - AIR 145, राज्य में प्रथम आदि', 'e.g. AIR 145, first in the state'), border: const OutlineInputBorder()),
        ),
        const SizedBox(height: 16),
        TextFormField(
          controller: _locationCtrl,
          minLines: 1,
          maxLines: 6,
          keyboardType: TextInputType.text,
          textInputAction: TextInputAction.done,
          inputFormatters: [FilteringTextInputFormatter.singleLineFormatter],
          validator: (v) => _validateText(v, 100),
          decoration: InputDecoration(errorMaxLines: 12, hintMaxLines: 6, labelText: label('स्थल / ज़िला', 'Location / district'), hintText: label('चुनें', 'Enter location'), border: const OutlineInputBorder()),
        ),
        const SizedBox(height: 16),
        TextFormField(
          controller: _detailsCtrl,
          decoration: InputDecoration(errorMaxLines: 12, hintMaxLines: 6, labelText: label('विवरण *', 'Description *'), hintText: label('संक्षिप्त विवरण लिखें...', 'Write a short description…'), border: const OutlineInputBorder()),
          maxLines: 4,
          validator: (v) => (v?.trim().isEmpty ?? true) ? label('विवरण आवश्यक है', 'Description is required') : null,
        ),
      ],
    ));
  }
  
  Widget _buildStep2Donation() {
    return Form(
      key: _formKey1,
      autovalidateMode: AutovalidateMode.onUserInteractionIfError,
      child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label('योगदान विवरण', 'Contribution details'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        const SizedBox(height: 16),
        TextFormField(
          controller: _donationAmountCtrl,
          decoration: InputDecoration(errorMaxLines: 12, hintMaxLines: 6, labelText: label('योगदान राशि (₹) *', 'Amount (₹) *'), hintText: label('जैसे - 51000', 'e.g. 51000'), border: const OutlineInputBorder()),
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          validator: (value) {
            final text = normalizeDevanagariDigits(value?.trim() ?? '');
            if (text.isEmpty) return label('राशि आवश्यक है', 'Amount is required');
            if (!RegExp(r'^(?:[0-9]+(?:\.[0-9]{0,2})?|\.[0-9]{1,2})$').hasMatch(text)) {
              return label('राशि अंकों में लिखें, दशमलव के बाद अधिकतम दो अंक रखें', 'Enter a number with up to two decimal places');
            }
            final amount = double.parse(text);
            if (amount <= 0 || amount > 99999999.99) {
              return label('₹0.01 से ₹9,99,99,999.99 तक की राशि दर्ज करें', 'Enter an amount from ₹0.01 to ₹9,99,99,999.99');
            }
            return null;
          },
        ),
        const SizedBox(height: 16),
        TextFormField(
          controller: _detailsCtrl,
          decoration: InputDecoration(errorMaxLines: 12, hintMaxLines: 6, labelText: label('योगदान का उद्देश्य / विवरण *', 'Purpose of contribution *'), hintText: label('जैसे - समाज भवन निर्माण हेतु...', 'e.g. Building a community hall…'), border: const OutlineInputBorder()),
          maxLines: 4,
          validator: (v) => (v?.trim().isEmpty ?? true) ? label('विवरण आवश्यक है', 'Description is required') : null,
        ),
      ],
    ));
  }

  Widget _buildStep3Photo() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label('फोटो अपलोड करें', 'Upload photo'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        const SizedBox(height: 16),
        _buildUploadBox(label('फोटो *', 'Photo *'), label('पासपोर्ट साइज़ फोटो', 'Passport-size photo')),
        if (_photoReplacementPending && !_isUploading) ...[
          Text(label('नई फोटो अपलोड नहीं हुई। फिर कोशिश करें या मौजूदा फोटो रखें।', 'New photo upload failed. Try again or keep the current photo.')),
          TextButton(
            onPressed: () => setState(() => _photoReplacementPending = false),
            child: Text(label('मौजूदा फोटो रखें', 'Keep current photo')),
          ),
        ],
        const SizedBox(height: 16),
        if (_photoUrl != null)
          Center(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.network(
                _photoUrl!,
                height: 120,
                errorBuilder: (_, _, _) => const SizedBox(
                  height: 120,
                  child: Center(child: _PhotoPreviewUnavailable()),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildUploadBox(String title, String subtitle) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        border: Border.all(color: ThemeConfig.border),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: ThemeConfig.primary.withOpacity(0.1), borderRadius: BorderRadius.circular(8)),
                child: const Icon(Icons.file_copy_outlined, color: ThemeConfig.primary),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                    const SizedBox(height: 4),
                    Text(subtitle, style: const TextStyle(color: ThemeConfig.textSecondary, fontSize: 12)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: _isUploading ? null : _pickImage,
            child: _isUploading
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                : Text(_photoUrl != null ? label('बदलें', 'Change') : label('अपलोड करें', 'Upload'), style: const TextStyle(color: ThemeConfig.primary, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Widget _buildStep4Review() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label('समीक्षा करें', 'Review details'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        const SizedBox(height: 16),
        Text(label('कृपया सबमिट करने से पहले सभी जानकारी जांच लें।', 'Check all details before submitting.'), style: const TextStyle(color: ThemeConfig.textSecondary)),
        const SizedBox(height: 16),
        Card(
          elevation: 0,
          color: ThemeConfig.background,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_photoUrl != null)
                  Center(
                    child: ClipOval(
                      child: Image.network(
                        _photoUrl!,
                        width: 80,
                        height: 80,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => const CircleAvatar(
                          radius: 40,
                          child: _PhotoPreviewUnavailable(),
                        ),
                      ),
                    ),
                  ),
                const SizedBox(height: 16),
                _buildReviewRow(label('नाम:', 'Name:'), _nameCtrl.text),
                _buildReviewRow(label('पिता / पति का नाम:', 'Father / husband:'), _fatherNameCtrl.text),
                _buildReviewRow(label('जन्म तिथि:', 'Date of birth:'), _dobCtrl.text),
                _buildReviewRow(label('पता:', 'Address:'), _addressCtrl.text),
                _buildReviewRow(label('ज़िला:', 'District:'), _districtCtrl.text),
                _buildReviewRow(label('मोबाइल:', 'Mobile:'), _mobileCtrl.text),
                _buildReviewRow(label('ईमेल:', 'Email:'), _emailCtrl.text),
                if (widget.isBhamashah)
                  _buildReviewRow(label('योगदान राशि:', 'Amount:'), '₹${_donationAmountCtrl.text}')
                else ...[
                  _buildReviewRow(label('श्रेणी:', 'Category:'),
                      pratibhaCategoryLabel(context, _selectedCategory)),
                  _buildReviewRow(label('उपलब्धि:', 'Achievement:'), _achievementCtrl.text),
                  _buildReviewRow(label('वर्ष:', 'Year:'), _yearCtrl.text),
                  _buildReviewRow(label('संस्थान / विभाग:', 'Institution / department:'), _instituteCtrl.text),
                  _buildReviewRow(label('स्थान / रैंक:', 'Rank:'), _rankCtrl.text),
                  _buildReviewRow(label('स्थल / ज़िला:', 'Location / district:'), _locationCtrl.text),
                ],
                _buildReviewRow(label('विवरण:', 'Description:'), _detailsCtrl.text),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildReviewRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 80, child: Text(label, style: const TextStyle(color: ThemeConfig.textSecondary, fontSize: 13))),
          Expanded(child: Text(value.isEmpty ? '-' : value, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13))),
        ],
      ),
    );
  }
}

class _PhotoPreviewUnavailable extends StatelessWidget {
  const _PhotoPreviewUnavailable();

  @override
  Widget build(BuildContext context) {
    return Icon(
      Icons.broken_image_outlined,
      color: ThemeConfig.textSecondary,
      semanticLabel: Localizations.localeOf(context).languageCode == 'en'
          ? 'Photo preview unavailable'
          : 'फोटो का पूर्वावलोकन उपलब्ध नहीं है',
    );
  }
}
