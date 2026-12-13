import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:image_picker/image_picker.dart';
import 'package:dio/dio.dart';
import '../../config/theme_config.dart';
import 'package:provider/provider.dart';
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
  final List<Map<String, dynamic>> _categories = [
    {'id': 'Shiksha', 'icon': Icons.school, 'color': Colors.blue, 'label': 'शिक्षा'},
    {'id': 'Sarkari Seva', 'icon': Icons.account_balance, 'color': Colors.red, 'label': 'सरकारी सेवा'},
    {'id': 'Pratiyogi Pariksha', 'icon': Icons.military_tech, 'color': Colors.orange, 'label': 'प्रतियोगी परीक्षा'},
    {'id': 'Khel', 'icon': Icons.emoji_events, 'color': Colors.yellow.shade700, 'label': 'खेल'},
    {'id': 'Seva', 'icon': Icons.favorite, 'color': Colors.pink, 'label': 'सेवा / समाज'},
    {'id': 'Kala', 'icon': Icons.palette, 'color': Colors.deepOrange, 'label': 'कला / संस्कृति'},
    {'id': 'Vyavsay', 'icon': Icons.business_center, 'color': Colors.brown, 'label': 'व्यवसाय'},
    {'id': 'Anya', 'icon': Icons.more_horiz, 'color': Colors.grey, 'label': 'अन्य'},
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
      _photoUrl = widget.editBhamashah!.photoUrl;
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
      _photoUrl = widget.editPratibha!.photoUrl;
    }
  }



  Future<void> _pickImage() async {
    if (_isUploading) return;
    setState(() => _isUploading = true);
    try {
      final pickedFile = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        imageQuality: 70,
      );
      if (!mounted || pickedFile == null) return;
      _photoReplacementPending = _photoUrl?.trim().isNotEmpty == true;

      final formData = FormData.fromMap({
        'file': await MultipartFile.fromFile(pickedFile.path),
        'folder': 'honours',
      });
      if (!mounted) return;

      final response = await ApiClient().dio.post(
        '/api/v1/upload/image',
        data: formData,
      );
      if (!mounted) return;

      final data = response.data;
      final url = data is Map ? data['url'] : null;
      if (response.statusCode != 200 ||
          data is! Map ||
          data['success'] != true ||
          url is! String ||
          url.trim().isEmpty) {
        throw const FormatException('Invalid photo upload response');
      }

      setState(() {
        _photoUrl = url.trim();
        _photoReplacementPending = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('फोटो अपलोड हो गया!')),
      );
    } catch (error) {
      if (!mounted) return;
      final message = error is DioException && error.response?.statusCode == 413
          ? 'फोटो बहुत बड़ी है। छोटी फोटो चुनें।'
          : 'फोटो अपलोड विफल रहा। फिर से कोशिश करें।';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
    } finally {
      if (mounted) setState(() => _isUploading = false);
    }
  }

  String label(String hi, String en) =>
      Localizations.localeOf(context).languageCode == 'en' ? en : hi;

  Future<void> _submit() async {
    if (_isSubmitting || _isUploading || _photoReplacementPending) return;

    // Validation is done per step.
    if (_photoUrl?.trim().isNotEmpty != true) {
       ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(label('कृपया फोटो अपलोड करें', 'Please upload a photo.'))));
       return;
    }
    
    setState(() => _isSubmitting = true);
    final provider = context.read<HonoursProvider>();
    String? saveError;
    
    if (widget.isBhamashah) {
      if (_isEditMode) {
        saveError = await provider.updateBhamashah(widget.editBhamashah!.id, {
        'name': _nameCtrl.text,
        'father_husband_name': _fatherNameCtrl.text,
        'dob': _dobCtrl.text,
        'address': _addressCtrl.text,
        'district': _districtCtrl.text,
        'mobile_number': _mobileCtrl.text,
        'email': _emailCtrl.text,
        'photo_url': _photoUrl,
        'donation_amount': double.tryParse(_donationAmountCtrl.text),
        'details': _detailsCtrl.text,
      });
      } else {
        saveError = await provider.applyBhamashah({
          'name': _nameCtrl.text,
          'father_husband_name': _fatherNameCtrl.text,
          'dob': _dobCtrl.text,
          'address': _addressCtrl.text,
          'district': _districtCtrl.text,
          'mobile_number': _mobileCtrl.text,
          'email': _emailCtrl.text,
          'photo_url': _photoUrl,
          'donation_amount': double.tryParse(_donationAmountCtrl.text),
          'details': _detailsCtrl.text,
        });
      }
    } else {
      if (_isEditMode) {
        saveError = await provider.updatePratibha(widget.editPratibha!.id, {
          'name': _nameCtrl.text,
          'father_husband_name': _fatherNameCtrl.text,
          'dob': _dobCtrl.text,
          'address': _addressCtrl.text,
          'district': _districtCtrl.text,
          'mobile_number': _mobileCtrl.text,
          'email': _emailCtrl.text,
          'photo_url': _photoUrl,
          'category': _selectedCategory,
          'achievement': _achievementCtrl.text,
          'year': _yearCtrl.text,
          'institute_dept': _instituteCtrl.text,
          'rank_place': _rankCtrl.text,
          'location': _locationCtrl.text,
          'details': _detailsCtrl.text,
        });
      } else {
        saveError = await provider.applyPratibha({
          'name': _nameCtrl.text,
          'father_husband_name': _fatherNameCtrl.text,
          'dob': _dobCtrl.text,
          'address': _addressCtrl.text,
          'district': _districtCtrl.text,
          'mobile_number': _mobileCtrl.text,
          'email': _emailCtrl.text,
          'photo_url': _photoUrl,
          'category': _selectedCategory,
          'achievement': _achievementCtrl.text,
          'year': _yearCtrl.text,
          'institute_dept': _instituteCtrl.text,
          'rank_place': _rankCtrl.text,
          'location': _locationCtrl.text,
          'details': _detailsCtrl.text,
        });
      }
    }

    if (!mounted) return;
    if (saveError == null) {
      var shareFeedback = '';
      if (widget.isAdminOrMember && !_isEditMode) {
        final content = widget.isBhamashah
            ? 'समाज को गर्व है! नए भामाशाह श्री ${_nameCtrl.text} जी ने ₹${_donationAmountCtrl.text} का योगदान दिया है।\nविवरण: ${_detailsCtrl.text}'
            : 'समाज को गर्व है! नई प्रतिभा ${_nameCtrl.text} ने ${_achievementCtrl.text} में सफलता प्राप्त की है।\nविवरण: ${_detailsCtrl.text}';
        final wantToPost = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            scrollable: true,
            title: Text(label('न्यूज़ फीड में पोस्ट करें?', 'Post to the news feed?')),
            content: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label(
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
                child: Text(label('नहीं', 'Skip')),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(label('हाँ, पोस्ट करें', 'Post')),
              ),
            ],
          ),
        );
        if (wantToPost == true && mounted) {
          final shared = await context.read<NewsProvider>().createPost(
            text: content,
            mediaUrl: _photoUrl,
            postType: _photoUrl != null ? 'image' : 'text',
          );
          if (!mounted) return;
          shareFeedback = shared
              ? label(' पोस्ट शेयर कर दी गई है।', ' Shared to the news feed.')
              : label(' न्यूज़ फीड में पोस्ट शेयर नहीं हो सकी।', ' Could not share to the news feed.');
        }
      }

      if (mounted) {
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
    final scaffold = Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: !_isSubmitting,
        title: Text(_isEditMode 
          ? (widget.isBhamashah ? 'भामाशाह अपडेट करें' : 'प्रतिभा अपडेट करें') 
          : widget.isAdminOrMember 
            ? (widget.isBhamashah ? 'नए भामाशाह जोड़ें' : 'नई प्रतिभा जोड़ें') 
            : (widget.isBhamashah ? 'भामाशाह आवेदन' : 'प्रतिभा आवेदन')),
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
                    setState(() => _currentStep += 1);
                  } else {
                    _submit();
                  }
                },
            onStepCancel: _isSubmitting ? null : () {
              if (_isSubmitting) return;
              if (_currentStep > 0) {
                setState(() => _currentStep -= 1);
              } else {
                Navigator.pop(context);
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
                          child: const Text('पीछे जाएं', style: TextStyle(color: ThemeConfig.textPrimary)),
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
                              ? 'कृपया प्रतीक्षा करें…'
                              : _currentStep == 3
                                  ? (_isEditMode
                                      ? 'बदलाव सहेजें'
                                      : widget.isAdminOrMember ? 'प्रकाशित करें' : 'जमा करें')
                                  : 'आगे बढ़ें',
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
                title: const Text('जानकारी', style: TextStyle(fontSize: 10)),
                content: _buildStep1Info(),
                isActive: _currentStep >= 0,
                state: _currentStep > 0 ? StepState.complete : StepState.indexed,
              ),
              Step(
                title: Text(widget.isBhamashah ? 'योगदान' : 'उपलब्धि', style: const TextStyle(fontSize: 10)),
                content: widget.isBhamashah ? _buildStep2Donation() : _buildStep2Achievement(),
                isActive: _currentStep >= 1,
                state: _currentStep > 1 ? StepState.complete : StepState.indexed,
              ),
              Step(
                title: const Text('फोटो', style: TextStyle(fontSize: 10)),
                content: _buildStep3Photo(),
                isActive: _currentStep >= 2,
                state: _currentStep > 2 ? StepState.complete : StepState.indexed,
              ),
              Step(
                title: const Text('समीक्षा', style: TextStyle(fontSize: 10)),
                content: _buildStep4Review(),
                isActive: _currentStep >= 3,
              ),
            ],
          ),
        ),
    );
    return PopScope(canPop: !_isSubmitting, child: scaffold);
  }

  // PostgreSQL varchar limits count code points in the untrimmed payload.
  String? _validateText(String? value, int limit, {String? requiredError}) {
    final text = value ?? '';
    if (requiredError != null && text.trim().isEmpty) return requiredError;
    if (text.runes.length > limit) return 'अधिकतम $limit अक्षर लिखें';
    return null;
  }

  Widget _buildStep1Info() {
    return Form(
      key: _formKey0,
      child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!widget.isBhamashah) ...[
          Text(_isEditMode ? 'श्रेणी चुनें' : 'किस श्रेणी में आवेदन करना चाहते हैं?', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          const SizedBox(height: 16),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
              childAspectRatio: 0.9,
            ),
            itemCount: _categories.length,
            itemBuilder: (context, index) {
              final cat = _categories[index];
              final isSelected = _selectedCategory == cat['id'];
              return GestureDetector(
                onTap: () => setState(() => _selectedCategory = cat['id']),
                child: Container(
                  decoration: BoxDecoration(
                    color: isSelected ? ThemeConfig.primary.withOpacity(0.1) : Colors.white,
                    border: Border.all(color: isSelected ? ThemeConfig.primary : ThemeConfig.border, width: isSelected ? 2 : 1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(cat['icon'], color: cat['color'], size: 32),
                      const SizedBox(height: 8),
                      Text(cat['label'], textAlign: TextAlign.center, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                    ],
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 24),
        ],
        
        Text(widget.isBhamashah ? 'भामाशाह की जानकारी' : 'व्यक्ति की जानकारी', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        const SizedBox(height: 16),
        TextFormField(
          controller: _nameCtrl,
          decoration: const InputDecoration(labelText: 'पूर्ण नाम *', border: OutlineInputBorder()),
          validator: (v) => _validateText(v, 100, requiredError: 'नाम आवश्यक है'),
        ),
        const SizedBox(height: 16),
        TextFormField(
          controller: _fatherNameCtrl,
          decoration: const InputDecoration(labelText: 'पिता / पति का नाम *', border: OutlineInputBorder()),
          validator: (v) => _validateText(v, 100, requiredError: 'यह जानकारी आवश्यक है'),
        ),
        const SizedBox(height: 16),
        TextFormField(
          controller: _dobCtrl,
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
            if (mounted && date != null) {
              setState(() => _dobCtrl.text = format.format(date));
            }
          },
          decoration: InputDecoration(
            labelText: 'जन्म तिथि (DD/MM/YYYY)',
            border: const OutlineInputBorder(),
            suffixIcon: _dobCtrl.text.isEmpty
                ? const Icon(Icons.calendar_today)
                : IconButton(
                    tooltip: 'जन्म तिथि हटाएँ',
                    icon: const Icon(Icons.clear),
                    onPressed: () => setState(_dobCtrl.clear),
                  ),
          ),
        ),
        const SizedBox(height: 16),
        TextFormField(
          controller: _addressCtrl,
          decoration: const InputDecoration(labelText: 'पता *', border: OutlineInputBorder()),
          maxLines: 2,
          validator: (v) => _validateText(v, 200, requiredError: 'पता आवश्यक है'),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: TextFormField(
                controller: _districtCtrl,
                decoration: const InputDecoration(labelText: 'ज़िला *', border: OutlineInputBorder()),
                validator: (v) => _validateText(v, 100, requiredError: 'ज़िला आवश्यक है'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextFormField(
                controller: _mobileCtrl,
                validator: (v) => _validateText(v, 20),
                decoration: const InputDecoration(labelText: 'मोबाइल नंबर', border: OutlineInputBorder()),
                keyboardType: TextInputType.phone,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        TextFormField(
          controller: _emailCtrl,
          validator: (v) => _validateText(v, 100),
          decoration: const InputDecoration(labelText: 'ईमेल (वैकल्पिक)', border: OutlineInputBorder()),
          keyboardType: TextInputType.emailAddress,
        ),
      ],
    ));
  }

  Widget _buildStep2Achievement() {
    return Form(
      key: _formKey1,
      child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('उपलब्धि विवरण', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        const SizedBox(height: 16),
        TextFormField(
          controller: _achievementCtrl,
          decoration: const InputDecoration(labelText: 'परीक्षा / पद / उपलब्धि का नाम *', hintText: 'जैसे - RAS, REET, राज्य टॉपर आदि', border: OutlineInputBorder()),
          validator: (v) => _validateText(v, 200, requiredError: 'उपलब्धि आवश्यक है'),
        ),
        const SizedBox(height: 16),
        TextFormField(
          controller: _yearCtrl,
          readOnly: true,
          onTap: () {
            final today = DateTime.now();
            final year = int.tryParse(_yearCtrl.text);
            showDialog(
              context: context,
              builder: (context) {
                return AlertDialog(
                  title: const Text('वर्ष चुनें'),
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
          decoration: const InputDecoration(labelText: 'वर्ष *', border: OutlineInputBorder(), suffixIcon: Icon(Icons.calendar_today)),
          validator: (v) => (v?.trim().isEmpty ?? true) ? 'वर्ष आवश्यक है' : null,
        ),
        const SizedBox(height: 16),
        TextFormField(
          controller: _instituteCtrl,
          validator: (v) => _validateText(v, 150),
          decoration: const InputDecoration(labelText: 'संस्थान / विभाग', hintText: 'संस्थान / विभाग का नाम', border: OutlineInputBorder()),
        ),
        const SizedBox(height: 16),
        TextFormField(
          controller: _rankCtrl,
          validator: (v) => _validateText(v, 100),
          decoration: const InputDecoration(labelText: 'प्राप्त स्थान / रैंक (यदि लागू हो)', hintText: 'जैसे - AIR 145, राज्य में प्रथम आदि', border: OutlineInputBorder()),
        ),
        const SizedBox(height: 16),
        TextFormField(
          controller: _locationCtrl,
          validator: (v) => _validateText(v, 100),
          decoration: const InputDecoration(labelText: 'स्थल / ज़िला', hintText: 'चुनें', border: OutlineInputBorder()),
        ),
        const SizedBox(height: 16),
        TextFormField(
          controller: _detailsCtrl,
          decoration: const InputDecoration(labelText: 'विवरण *', hintText: 'संक्षिप्त विवरण लिखें...', border: OutlineInputBorder()),
          maxLines: 4,
          validator: (v) => (v?.trim().isEmpty ?? true) ? 'विवरण आवश्यक है' : null,
        ),
      ],
    ));
  }
  
  Widget _buildStep2Donation() {
    return Form(
      key: _formKey1,
      child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('योगदान विवरण', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        const SizedBox(height: 16),
        TextFormField(
          controller: _donationAmountCtrl,
          decoration: const InputDecoration(labelText: 'योगदान राशि (₹) *', hintText: 'जैसे - 51000', border: OutlineInputBorder()),
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          validator: (value) {
            final text = value?.trim() ?? '';
            if (text.isEmpty) return 'राशि आवश्यक है';
            if (!RegExp(r'^(?:[0-9]+(?:\.[0-9]{0,2})?|\.[0-9]{1,2})$').hasMatch(text)) {
              return 'राशि अंकों में लिखें, दशमलव के बाद अधिकतम दो अंक रखें';
            }
            final amount = double.parse(text);
            if (amount <= 0 || amount > 99999999.99) {
              return '₹0.01 से ₹9,99,99,999.99 तक की राशि दर्ज करें';
            }
            return null;
          },
        ),
        const SizedBox(height: 16),
        TextFormField(
          controller: _detailsCtrl,
          decoration: const InputDecoration(labelText: 'योगदान का उद्देश्य / विवरण *', hintText: 'जैसे - समाज भवन निर्माण हेतु...', border: OutlineInputBorder()),
          maxLines: 4,
          validator: (v) => (v?.trim().isEmpty ?? true) ? 'विवरण आवश्यक है' : null,
        ),
      ],
    ));
  }

  Widget _buildStep3Photo() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('फोटो अपलोड करें', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        const SizedBox(height: 16),
        _buildUploadBox('फोटो *', 'पासपोर्ट साइज़ फोटो'),
        if (_photoReplacementPending && !_isUploading) ...[
          const Text('नई फोटो अपलोड नहीं हुई। फिर कोशिश करें या मौजूदा फोटो रखें।'),
          TextButton(
            onPressed: () => setState(() => _photoReplacementPending = false),
            child: const Text('मौजूदा फोटो रखें'),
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
      child: Row(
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
          TextButton(
            onPressed: _isUploading ? null : _pickImage,
            child: _isUploading
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                : Text(_photoUrl != null ? 'बदलें' : 'अपलोड करें', style: const TextStyle(color: ThemeConfig.primary, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Widget _buildStep4Review() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('समीक्षा करें', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        const SizedBox(height: 16),
        const Text('कृपया सबमिट करने से पहले सभी जानकारी जांच लें।', style: TextStyle(color: ThemeConfig.textSecondary)),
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
                _buildReviewRow('नाम:', _nameCtrl.text),
                _buildReviewRow('पिता / पति का नाम:', _fatherNameCtrl.text),
                _buildReviewRow('जन्म तिथि:', _dobCtrl.text),
                _buildReviewRow('पता:', _addressCtrl.text),
                _buildReviewRow('ज़िला:', _districtCtrl.text),
                _buildReviewRow('मोबाइल:', _mobileCtrl.text),
                _buildReviewRow('ईमेल:', _emailCtrl.text),
                if (widget.isBhamashah)
                  _buildReviewRow('योगदान राशि:', '₹${_donationAmountCtrl.text}')
                else ...[
                  _buildReviewRow('श्रेणी:', _selectedCategory),
                  _buildReviewRow('उपलब्धि:', _achievementCtrl.text),
                  _buildReviewRow('वर्ष:', _yearCtrl.text),
                  _buildReviewRow('संस्थान / विभाग:', _instituteCtrl.text),
                  _buildReviewRow('स्थान / रैंक:', _rankCtrl.text),
                  _buildReviewRow('स्थल / ज़िला:', _locationCtrl.text),
                ],
                _buildReviewRow('विवरण:', _detailsCtrl.text),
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
    return const Icon(
      Icons.broken_image_outlined,
      color: ThemeConfig.textSecondary,
      semanticLabel: 'फोटो का पूर्वावलोकन उपलब्ध नहीं है',
    );
  }
}
