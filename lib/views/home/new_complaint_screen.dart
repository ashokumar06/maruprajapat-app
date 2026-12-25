import 'dart:io';
import 'package:firebase_auth/firebase_auth.dart' show FirebaseAuth;
import '../../providers/auth_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:image_picker/image_picker.dart';
import 'package:dio/dio.dart';
import '../forms/form_validation.dart';
import '../../config/theme_config.dart';
import '../widgets/directory_app_bar.dart';
import '../../providers/complaint_provider.dart';
import '../../services/api_client.dart';
import '../../services/api_error.dart';
import 'photo_url.dart';

enum ComplaintDestination { list, home }

class NewComplaintScreen extends StatelessWidget {
  const NewComplaintScreen({super.key, required this.uid});

  final String uid;

  @override
  Widget build(BuildContext context) {
    final current = context.select((AuthProvider auth) => auth.firebaseUser?.uid);
    if (current != uid) {
      return Scaffold(
        appBar: AppBar(),
        body: Center(child: Text(Localizations.localeOf(context).languageCode == 'en'
            ? 'Account changed. Reopen the complaint form.'
            : 'खाता बदल गया है। शिकायत फ़ॉर्म फिर से खोलें।')),
      );
    }
    return _ComplaintEditor(uid: uid);
  }
}

class _ComplaintEditor extends StatefulWidget {
  const _ComplaintEditor({required this.uid});

  final String uid;

  @override
  State<_ComplaintEditor> createState() => _ComplaintEditorState();
}

class _ComplaintEditorState extends State<_ComplaintEditor> {
  bool get _sameUser =>
      FirebaseAuth.instance.currentUser?.uid == widget.uid;

  static const _maxPhotoSizeMb = 5;

  final _formKey = GlobalKey<FormState>();
  final _titleCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _locationCtrl = TextEditingController();
  String _category = 'other';
  bool _isSubmitting = false;
  bool _isPickingPhoto = false;
  final List<File> _images = [];
  final _picker = ImagePicker();

  String _t(String hi, String en) {
    return Localizations.localeOf(context).languageCode == 'en' ? en : hi;
  }

  final List<Map<String, String>> _categories = [
    {'value': 'road', 'hi': 'सड़क', 'en': 'Road'},
    {'value': 'water', 'hi': 'पानी', 'en': 'Water'},
    {'value': 'electricity', 'hi': 'बिजली', 'en': 'Electricity'},
    {'value': 'sanitation', 'hi': 'स्वच्छता', 'en': 'Sanitation'},
    {'value': 'community_hall', 'hi': 'सामुदायिक भवन', 'en': 'Community Hall'},
    {'value': 'hostel', 'hi': 'छात्रावास', 'en': 'Hostel'},
    {'value': 'other', 'hi': 'अन्य', 'en': 'Other'},
  ];

  bool _hasText = false;

  void _updateDraft() {
    final hasText = [_titleCtrl, _descCtrl, _locationCtrl]
        .any((controller) => controller.text.trim().isNotEmpty);
    if (hasText != _hasText) setState(() => _hasText = hasText);
  }

  Future<void> _onPop(bool didPop, ComplaintDestination? result) async {
    if (didPop || _isSubmitting || _isPickingPhoto) return;
    final discard = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Text(_t('यह शिकायत छोड़ें?', 'Discard this complaint?')),
        content: Text(_t('आपके बदलाव सहेजे नहीं जाएंगे।', 'Your changes will be lost.')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(_t('लिखना जारी रखें', 'Keep editing')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(_t('छोड़ें', 'Discard')),
          ),
        ],
      ),
    );
    if (mounted && discard == true) Navigator.pop(context, result);
  }

  Future<void> _pickImages() async {
    if (!_sameUser || _isPickingPhoto || _isSubmitting) return;
    setState(() => _isPickingPhoto = true);
    try {
      final picked = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 30,
        maxWidth: 600,
      );
      if (!mounted || !_sameUser || picked == null) return;
      final file = File(picked.path);
      final size = await file.length();
      if (!mounted || !_sameUser) return;
      if (size > _maxPhotoSizeMb * 1024 * 1024) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(_t(
            'फ़ोटो $_maxPhotoSizeMb MB से बड़ी है। कृपया छोटी फ़ोटो चुनें।',
            'Photo exceeds $_maxPhotoSizeMb MB. Choose a smaller photo.',
          )),
          backgroundColor: ThemeConfig.error,
        ));
        return;
      }
      var readable = true;
      await precacheImage(
        FileImage(file),
        context,
        onError: (error, stackTrace) => readable = false,
      );
      if (!mounted || !_sameUser) return;
      if (!readable) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(_t(
            'फ़ोटो खुल नहीं सकी। दूसरी फ़ोटो चुनें।',
            'Could not open this photo. Choose another photo.',
          )),
          backgroundColor: ThemeConfig.error,
        ));
        return;
      }
      setState(() {
        _images.clear();
        _images.add(file);
      });
    } catch (_) {
      if (!mounted || !_sameUser) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(_t(
          'फ़ोटो नहीं चुनी जा सकी। फिर से कोशिश करें।',
          'Could not select the photo. Try again.',
        )),
        backgroundColor: ThemeConfig.error,
      ));
    } finally {
      if (mounted) setState(() => _isPickingPhoto = false);
    }
  }

  Future<List<String>> _uploadImages() async {
    if (_images.isEmpty) return [];
    final dio = ApiClient().dio;
    List<String> urls = [];
    for (final img in _images) {
      if (!mounted || !_sameUser) throw StateError("Complaint editor closed");
      final formData = FormData.fromMap({
        'file': await MultipartFile.fromFile(img.path, filename: img.path.split('/').last),
        'folder': 'complaints',
      });
      if (!mounted || !_sameUser) throw StateError("Complaint editor closed");
      final r = await dio.post('/api/v1/upload/image', options: ApiClient.forUser(widget.uid), data: formData);
      final data = r.data;
      final rawUrl = data is Map ? data['url'] : null;
      final url = validatedPhotoUrl(rawUrl is String ? rawUrl : null);
      if (r.statusCode != 200 || url == null) {
        throw const FormatException('Invalid complaint photo URL');
      }
      urls.add(url);
    }
    return urls;
  }

  Future<void> _submit() async {
    if (!mounted || !_sameUser ||
        _isSubmitting ||
        _isPickingPhoto ||
        !validateAndRevealError(_formKey.currentState!)) {
      return;
    }
    setState(() => _isSubmitting = true);
    try {
      final List<String> imageUrls;
      try {
        imageUrls = await _uploadImages();
      } catch (error) {
        if (!mounted || !_sameUser) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(apiFailureText(context, error) ?? _t(
            'फ़ोटो अपलोड नहीं हुई। फिर से कोशिश करें।',
            'Could not upload the photo. Try again.',
          )),
          backgroundColor: ThemeConfig.error,
        ));
        return;
      }
      if (!mounted || !_sameUser) return;
      final provider = context.read<ComplaintProvider>();
      // ComplaintCreate stores only the description for free-form details.
      final description = _descCtrl.text.trim();
      final location = _locationCtrl.text.trim();
      final result = await provider.submitComplaint(
        uid: widget.uid,
        title: _titleCtrl.text.trim(),
        description: location.isEmpty
            ? description
            : "$description\n\n${_t('स्थान', 'Location')}: $location",
        category: _category,
        imageUrls: imageUrls.isEmpty ? null : imageUrls,
      );
      if (!mounted || !_sameUser) return;
      if (result != null) {
        final destination = await _showSuccessDialog(
          result.complaintNumber ?? '#${result.id}',
        );
        if (mounted && _sameUser) {
          Navigator.pop(context, destination ?? ComplaintDestination.list);
        }
      }
    } on DioException catch (e) {
      if (!mounted || !_sameUser) return;
      String msg = _t('शिकायत दर्ज करने में विफल', 'Failed to submit complaint');
      if (e.response?.statusCode == 429) {
        msg = _t('आप 7 दिनों में केवल 1 शिकायत दर्ज कर सकते हैं', 'You can only submit 1 complaint per 7 days');
      }
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg), backgroundColor: ThemeConfig.error));
    } catch (e) {
      if (!mounted || !_sameUser) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_t('शिकायत दर्ज करने में विफल', 'Failed to submit complaint')), backgroundColor: ThemeConfig.error));
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<ComplaintDestination?> _showSuccessDialog(String number) {
    return showDialog<ComplaintDestination>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: ThemeConfig.success.withValues(alpha: 0.1), shape: BoxShape.circle),
              child: const Icon(Icons.check_circle, color: ThemeConfig.success, size: 48),
            ),
            const SizedBox(height: 20),
            Text(_t('शिकायत दर्ज हो गई!', 'Complaint Submitted!'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
            const SizedBox(height: 8),
            Text(_t('आपकी शिकायत सफलतापूर्वक दर्ज कर ली गई है।\nहम जल्द से जल्द इस पर कार्यवाही करेंगे।', 'Your complaint has been submitted.\nWe will take action soon.'), textAlign: TextAlign.center, style: const TextStyle(color: ThemeConfig.textSecondary, fontSize: 13)),
            const SizedBox(height: 16),
            Text(_t('शिकायत संख्या', 'Complaint Number'), style: const TextStyle(color: ThemeConfig.textHint, fontSize: 12)),
            const SizedBox(height: 4),
            Text(number, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 20, color: ThemeConfig.primary)),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () => Navigator.pop(ctx, ComplaintDestination.list),
                style: ElevatedButton.styleFrom(backgroundColor: ThemeConfig.primary, padding: const EdgeInsets.symmetric(vertical: 14), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                child: Text(_t('मेरी शिकायतें देखें', 'View My Complaints'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              ),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => Navigator.pop(ctx, ComplaintDestination.home),
              child: Text(_t('होम पर जाएं', 'Go Home'), style: const TextStyle(color: ThemeConfig.textSecondary)),
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    _locationCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isEn = Localizations.localeOf(context).languageCode == 'en';
    final scaffold = Scaffold(
      backgroundColor: ThemeConfig.background,
      appBar: directoryAppBar(
        context,
        _t('नई शिकायत दर्ज करें', 'New Complaint'),
        backgroundColor: Colors.transparent,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          onChanged: _updateDraft,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Category Dropdown
              Text(_t('शिकायत श्रेणी *', 'Category *'), style: const TextStyle(fontWeight: FontWeight.w600, color: ThemeConfig.textPrimary)),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                isExpanded: true,
                isDense: false,
                itemHeight: null,
                initialValue: _category,
                decoration: InputDecoration(
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: ThemeConfig.border)),
                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: ThemeConfig.border)),
                ),
                items: _categories.map((cat) {
                  return DropdownMenuItem(value: cat['value'], child: Text(isEn ? cat['en']! : cat['hi']!));
                }).toList(),
                onChanged: _isSubmitting
                    ? null
                    : (v) => setState(() => _category = v ?? 'other'),
              ),
              const SizedBox(height: 20),

              // Title
              Text(_t('शिकायत का विषय *', 'Subject *'), style: const TextStyle(fontWeight: FontWeight.w600, color: ThemeConfig.textPrimary)),
              const SizedBox(height: 8),
              TextFormField(
                controller: _titleCtrl,
                minLines: 1,
                maxLines: 6,
                keyboardType: TextInputType.text,
                textInputAction: TextInputAction.done,
                inputFormatters: [FilteringTextInputFormatter.singleLineFormatter],
                autovalidateMode: AutovalidateMode.onUserInteractionIfError,
                enabled: !_isSubmitting,
                decoration: InputDecoration(
                  errorMaxLines: 12,
                  hintMaxLines: 6,
                  hintText: _t('मुख्य सड़क / पानी की समस्या...', 'Main road / water issue...'),
                  filled: true,
                  fillColor: Colors.white,
                ),
                maxLength: 200,
                maxLengthEnforcement: MaxLengthEnforcement.none,
                validator: (v) {
                  if (v == null || v.trim().isEmpty) {
                    return _t('कृपया विषय लिखें', 'Please enter subject');
                  }
                  if (v.characters.length > 200) {
                    return _t('अधिकतम 200 अक्षर लिखें', 'Use at most 200 characters');
                  }
                  // PostgreSQL stores at most 500 code points in the subject.
                  if (v.trim().runes.length > 500) {
                    return _t('विषय छोटा करें। कुछ अक्षर कई भागों से बने हैं।',
                        'Shorten the subject. Some characters count as multiple parts.');
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),

              // Description
              Text(_t('विवरण *', 'Description *'), style: const TextStyle(fontWeight: FontWeight.w600, color: ThemeConfig.textPrimary)),
              const SizedBox(height: 8),
              TextFormField(
                controller: _descCtrl,
                autovalidateMode: AutovalidateMode.onUserInteractionIfError,
                enabled: !_isSubmitting,
                decoration: InputDecoration(
                  errorMaxLines: 12,
                  hintText: _t('अपनी शिकायत का विस्तृत विवरण लिखें...', 'Describe your complaint in detail...'),
                  filled: true,
                  fillColor: Colors.white,
                ),
                maxLines: 5,
                maxLength: 500,
                maxLengthEnforcement: MaxLengthEnforcement.none,
                validator: (v) {
                  if (v == null || v.trim().isEmpty) {
                    return _t('कृपया विवरण लिखें', 'Please enter description');
                  }
                  if (v.characters.length > 500) {
                    return _t('अधिकतम 500 अक्षर लिखें', 'Use at most 500 characters');
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),

              // Location
              Text(_t('स्थान (ऐच्छिक)', 'Location (Optional)'), style: const TextStyle(fontWeight: FontWeight.w600, color: ThemeConfig.textPrimary)),
              const SizedBox(height: 8),
              TextFormField(
                controller: _locationCtrl,
                minLines: 1,
                maxLines: 6,
                keyboardType: TextInputType.text,
                textInputAction: TextInputAction.done,
                inputFormatters: [FilteringTextInputFormatter.singleLineFormatter],
                enabled: !_isSubmitting,
                decoration: InputDecoration(
                  hintMaxLines: 6,
                  hintText: _t('मुहल्ला, वार्ड नं., शहर...', 'Locality, ward no., city...'),
                  filled: true,
                  fillColor: Colors.white,
                  prefixIcon: const Icon(Icons.location_on_outlined, color: ThemeConfig.textHint),
                ),
              ),
              const SizedBox(height: 20),

              // Photos
              Text(_t('फ़ोटो सबूत (ऐच्छिक)', 'Photo Evidence (Optional)'), style: const TextStyle(fontWeight: FontWeight.w600, color: ThemeConfig.textPrimary)),
              const SizedBox(height: 4),
              Text(
                _t(
                  'JPG, PNG (केवल 1 फ़ोटो, अधिकतम $_maxPhotoSizeMb MB)',
                  'JPG, PNG (only 1 photo, max $_maxPhotoSizeMb MB)',
                ),
                style: const TextStyle(color: ThemeConfig.textHint, fontSize: 12),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ..._images.asMap().entries.map((entry) {
                    return Stack(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: SizedBox.square(
                            dimension: 80,
                            child: Image.file(
                              entry.value,
                              fit: BoxFit.cover,
                              errorBuilder: (context, error, stackTrace) => Icon(
                                Icons.broken_image_outlined,
                                color: ThemeConfig.error,
                                semanticLabel: _t('फ़ोटो उपलब्ध नहीं है', 'Photo unavailable'),
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          top: 0,
                          right: 0,
                          child: SizedBox.square(
                            dimension: 48,
                            child: IconButton(
                              tooltip: _t('फ़ोटो हटाएँ', 'Remove photo'),
                              onPressed: _isSubmitting
                                  ? null
                                  : () => setState(() => _images.removeAt(entry.key)),
                              icon: const CircleAvatar(
                                radius: 14,
                                backgroundColor: Colors.black54,
                                child: Icon(Icons.close, color: Colors.white, size: 18),
                              ),
                            ),
                          ),
                        ),
                      ],
                    );
                  }),
                  if (_images.isEmpty)
                    OutlinedButton.icon(
                      onPressed: _isSubmitting || _isPickingPhoto ? null : _pickImages,
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(80, 48),
                      ),
                      icon: const Icon(Icons.cloud_upload_outlined),
                      label: Text(_t('फ़ोटो चुनें', 'Choose photo')),
                    ),
                ],
              ),
              const SizedBox(height: 32),

              // Submit Button
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 50),
                child: ElevatedButton(
                  onPressed: _isSubmitting || _isPickingPhoto ? null : _submit,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: ThemeConfig.primary,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    disabledBackgroundColor: ThemeConfig.primary.withValues(alpha: 0.5),
                  ),
                  child: _isSubmitting
                      ? const SizedBox(height: 22, width: 22, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5))
                      : Text(_t('शिकायत दर्ज करें', 'Submit Complaint'), textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
                ),
              ),
              const SizedBox(height: 40),
            ],
          ),
        ),
      ),
    );
    final hasDraft = _hasText || _category != 'other' || _images.isNotEmpty;
    return PopScope<ComplaintDestination>(
      canPop: !_isSubmitting && !_isPickingPhoto && !hasDraft,
      onPopInvokedWithResult: _onPop,
      child: scaffold,
    );
  }
}
