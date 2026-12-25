import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import '../widgets/photo_button.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../forms/form_validation.dart';
import '../../config/theme_config.dart';
import '../../services/api_client.dart';
import '../../services/api_error.dart';
import '../../providers/auth_provider.dart';
import '../../providers/news_provider.dart';
import 'dart:io';
import 'package:image_picker/image_picker.dart';
import 'package:dio/dio.dart';
import '../widgets/editor_format.dart';
import '../../models/event_model.dart';
import 'photo_url.dart';


class CreateEventScreen extends StatefulWidget {
  final int? communityId;
  final EventModel? existingEvent;

  const CreateEventScreen({
    super.key,
    this.communityId,
    this.existingEvent,
  });

  @override
  State<CreateEventScreen> createState() => _CreateEventScreenState();
}

class _CreateEventScreenState extends State<CreateEventScreen> {
  late final String? _uid;

  @override
  void initState() {
    super.initState();
    _uid = context.read<AuthProvider>().firebaseUser?.uid;
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final uid = _uid;
    if (uid == null || auth.firebaseUser?.uid != uid ||
        auth.currentUserModel?.uid != uid) {
      return Scaffold(
        appBar: AppBar(),
        body: Center(
          child: Text(Localizations.localeOf(context).languageCode == 'en'
              ? 'Account changed. Reopen the event editor.'
              : 'खाता बदल गया है। कार्यक्रम संपादक फिर से खोलें।'),
        ),
      );
    }
    return _EventEditor(uid, widget.communityId, widget.existingEvent);
  }
}

class _EventEditor extends StatefulWidget {
  const _EventEditor(this.uid, this.communityId, this.existingEvent);

  final String uid;
  final int? communityId;
  final EventModel? existingEvent;

  @override
  State<_EventEditor> createState() => _EventEditorState();
}

class _EventEditorState extends State<_EventEditor> {
  bool get _sameAccount =>
      context.read<AuthProvider>().firebaseUser?.uid == widget.uid;

  static const _maxCoverSizeMb = 5;

  bool get _isEnglish => Localizations.localeOf(context).languageCode == 'en';

  String _t(String hi, String en) =>
      _isEnglish ? en : hi;

  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _descFocus = FocusNode();
  final _descController = TextEditingController();

  void _insertHtmlTag(String startTag, String endTag) {
    insertEditorFormat(_descController, _descFocus, startTag, endTag);
  }

  Future<void> _insertLink() async {
    final draft = _descController.value;
    final form = GlobalKey<FormState>();
    var destination = '';
    final url = await showDialog<String>(
      context: context,
      builder: (ctx) {
        void submit() {
          if (form.currentState!.validate()) {
            Navigator.pop(ctx, destination);
          }
        }

        return AlertDialog(
          scrollable: true,
          title: Text(_t('लिंक जोड़ें', 'Add link')),
          content: Form(
            key: form,
            child: TextFormField(
              autofocus: true,
              keyboardType: TextInputType.url,
              autocorrect: false,
              smartQuotesType: SmartQuotesType.disabled,
              smartDashesType: SmartDashesType.disabled,
              decoration: const InputDecoration(errorMaxLines: 12, hintText: 'https://example.com'),
              onChanged: (value) => destination = value.trim(),
              onFieldSubmitted: (_) => submit(),
              autovalidateMode: AutovalidateMode.onUserInteractionIfError,
              validator: (value) {
                final text = value?.trim() ?? '';
                final uri = Uri.tryParse(text);
                if (uri == null ||
                    (uri.scheme != 'https' && uri.scheme != 'http') ||
                    uri.host.isEmpty ||
                    RegExp(r'\s').hasMatch(text)) {
                  return _t('सही http:// या https:// लिंक लिखें', 'Enter a valid http:// or https:// link');
                }
                return null;
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(_t('रद्द करें', 'Cancel')),
            ),
            TextButton(onPressed: submit, child: Text(_t('जोड़ें', 'Add'))),
          ],
        );
      },
    );
    if (!mounted || url == null) return;

    final selection = draft.selection;
    final start = selection.isValid ? selection.start : draft.text.length;
    final end = selection.isValid ? selection.end : start;
    final escaped = const HtmlEscape(HtmlEscapeMode.element).convert(url);
    final href = const HtmlEscape(HtmlEscapeMode.attribute).convert(url);
    final label = start == end ? escaped : draft.text.substring(start, end);
    final link = '<a href="$href">$label</a>';
    _descController.value = TextEditingValue(
      text: draft.text.replaceRange(start, end, link),
      selection: TextSelection.collapsed(offset: start + link.length),
    );
    _descFocus.requestFocus();
  }

  File? _selectedImage;
  final ImagePicker _picker = ImagePicker();
  
  static final _lineBreak = RegExp(r'<br\s*/?>', caseSensitive: false);

  final _locController = TextEditingController();
  
  String _eventType = 'meeting';
  DateTime? _selectedDate;
  TimeOfDay? _selectedTime;
  bool _isLoading = false;
  bool _isPickingImage = false;

  final List<Map<String, String>> _types = [
    {'value': 'meeting', 'label': 'बैठक (Meeting)', 'en': 'Meeting'},
    {'value': 'ceremony', 'label': 'समारोह (Ceremony)', 'en': 'Ceremony'},
    {'value': 'conference', 'label': 'सम्मेलन (Conference)', 'en': 'Conference'},
    {'value': 'sports', 'label': 'खेलकूद (Sports)', 'en': 'Sports'},
    {'value': 'festival', 'label': 'उत्सव (Festival)', 'en': 'Festival'},
    {'value': 'general', 'label': 'सामान्य (General)', 'en': 'General'},
  ];


  @override
  void initState() {
    super.initState();
    if (widget.existingEvent != null) {
      final ev = widget.existingEvent!;
      _titleController.text = ev.title;
      _descController.text = ev.description?.replaceAll(_lineBreak, '\n') ?? '';
      _locController.text = ev.location ?? '';
      _eventType = ev.eventType;
      if (!_types.any((type) => type['value'] == ev.eventType)) {
        final label = ev.eventType.trim();
        _types.add({
          'value': ev.eventType,
          'label': label.isEmpty ? 'अनिर्दिष्ट' : label,
          'en': label.isEmpty ? 'Unspecified' : label,
        });
      }
      _selectedDate = ev.startDate;
      _selectedTime = TimeOfDay.fromDateTime(ev.startDate);
      // For cover image, we can't easily auto-fill a File, but we could handle the URL if we wanted to
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descFocus.dispose();
    _descController.dispose();
    _locController.dispose();
    super.dispose();
  }


  Future<void> _pickImage() async {
    if (!_sameAccount || _isPickingImage || _isLoading) return;

    setState(() => _isPickingImage = true);
    try {
      final pickedFile = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 85,
      );
      if (!mounted || !_sameAccount || pickedFile == null) return;

      final file = File(pickedFile.path);
      final sizeInBytes = await file.length();
      if (!mounted || !_sameAccount) return;

      if (sizeInBytes > _maxCoverSizeMb * 1024 * 1024) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_t('फ़ोटो $_maxCoverSizeMb MB से बड़ी है। कृपया छोटी फ़ोटो चुनें।', 'Photo exceeds $_maxCoverSizeMb MB. Choose a smaller photo.')),
            backgroundColor: ThemeConfig.error,
          ),
        );
        return;
      }

      var readable = true;
      await precacheImage(
        FileImage(file),
        context,
        onError: (error, stackTrace) => readable = false,
      );
      if (!mounted || !_sameAccount) return;
      if (!readable) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_t('फ़ोटो खुल नहीं सकी। दूसरी फ़ोटो चुनें।', 'Could not open photo. Choose another photo.')),
            backgroundColor: ThemeConfig.error,
          ),
        );
        return;
      }

      setState(() => _selectedImage = file);
    } catch (_) {
      if (!mounted || !_sameAccount) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_t('फ़ोटो चुनने में समस्या हुई। कृपया फिर से कोशिश करें।', 'Could not select photo. Try again.')),
          backgroundColor: ThemeConfig.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _isPickingImage = false);
    }
  }

  Future<void> _pickDate() async {
    final today = DateUtils.dateOnly(DateTime.now());
    final lastDate = DateTime(today.year, today.month, today.day + 365);
    final selectedDate = _selectedDate;
    final firstDate = widget.existingEvent != null &&
            selectedDate != null &&
            selectedDate.isBefore(today)
        ? selectedDate
        : today;
    final initialDate = selectedDate ?? DateTime(today.year, today.month, today.day + 1);
    final picked = await showDatePicker(
      context: context,
      initialDate: initialDate.isBefore(firstDate) ? firstDate : initialDate,
      firstDate: firstDate,
      lastDate: selectedDate != null && selectedDate.isAfter(lastDate)
          ? selectedDate
          : lastDate,
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: ThemeConfig.primary,
              onPrimary: Colors.white,
              onSurface: ThemeConfig.textPrimary,
            ),
          ),
          child: child!,
        );
      },
    );
    if (mounted && picked != null) {
      setState(() {
        _selectedDate = picked;
      });
    }
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _selectedTime ?? TimeOfDay.now(),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: ThemeConfig.primary,
              onPrimary: Colors.white,
              onSurface: ThemeConfig.textPrimary,
            ),
          ),
          child: child!,
        );
      },
    );
    if (mounted && picked != null) {
      setState(() {
        _selectedTime = picked;
      });
    }
  }

  String? _validateEventField(String? value, String label) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return _t('कृपया कार्यक्रम का $label लिखें', 'Enter the event $label');
    if (text.runes.length > 500) {
      return _t('कार्यक्रम का $label 500 अक्षरों तक लिखें', 'Limit the event $label to 500 characters');
    }
    return null;
  }

  bool _dateExpired(DateTime date) {
    if (widget.existingEvent != null ||
        !date.isBefore(DateUtils.dateOnly(DateTime.now()))) {
      return false;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(_t(
        'आज या उसके बाद की तिथि चुनें',
        'Choose today or a later date',
      ))),
    );
    return true;
  }

  Future<void> _submit() async {
    if (!_sameAccount || _isLoading || _isPickingImage || !validateAndRevealError(_formKey.currentState!)) {
      return;
    }
    if (_selectedDate == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_t('कृपया कार्यक्रम की तिथि चुनें', 'Select the event date'))),
      );
      return;
    }
    if (_dateExpired(_selectedDate!)) return;
    if (_selectedTime == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_t('कृपया कार्यक्रम का समय चुनें', 'Select the event time'))),
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      final existingEvent = widget.existingEvent;
      final selectedDate = _selectedDate!;
      final selectedTime = _selectedTime!;
      final scheduleUnchanged = existingEvent != null &&
          DateUtils.isSameDay(selectedDate, existingEvent.startDate) &&
          selectedTime == TimeOfDay.fromDateTime(existingEvent.startDate);
      final combinedStart = scheduleUnchanged
          ? existingEvent.startDate
          : DateTime(
              selectedDate.year,
              selectedDate.month,
              selectedDate.day,
              selectedTime.hour,
              selectedTime.minute,
            );

      DateTime? endDate;
      if (existingEvent == null) {
        endDate = combinedStart.add(const Duration(hours: 3));
      } else {
        final existingEndDate = existingEvent.endDate;
        if (existingEndDate != null) {
          endDate = scheduleUnchanged
              ? existingEndDate
              : combinedStart.add(
                  existingEndDate.difference(existingEvent.startDate),
                );
        }
      }

      final dio = ApiClient().dio;
      String? coverImageUrl;
      
      final selectedImage = _selectedImage;
      if (selectedImage != null) {
        try {
          final file = await MultipartFile.fromFile(selectedImage.path);
          if (!mounted || !_sameAccount) return;
          final uploadRes = await dio.post<Map<String, dynamic>>(
            '/api/v1/upload/image',
            options: ApiClient.forUser(widget.uid),
            data: FormData.fromMap({'file': file}),
          );
          final data = uploadRes.data;
          final url = data?['url'];
          coverImageUrl = url is String ? validatedPhotoUrl(url) : null;
          if (data?['success'] != true || coverImageUrl == null) {
            throw const FormatException('Invalid cover upload response');
          }
        } catch (error) {
          if (mounted && _sameAccount) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  apiFailureReason(error, _isEnglish) ??
                      _t('कवर फ़ोटो अपलोड नहीं हो सकी। फिर कोशिश करें।', 'Could not upload cover photo. Try again.'),
                ),
                backgroundColor: ThemeConfig.error,
              ),
            );
          }
          return;
        }
        if (!mounted || !_sameAccount || _dateExpired(selectedDate)) return;
      }

      final description = _descController.text.trim();
      final payload = {
        'title': _titleController.text.trim(),
        'description': description.replaceAll('\n', '<br>'),
        'event_type': _eventType,
        'location': _locController.text.trim(),
        'start_date': combinedStart.toUtc().toIso8601String(),
        'end_date': endDate?.toUtc().toIso8601String(),
        'cover_image_url': coverImageUrl,
        if (widget.existingEvent == null) 'registration_open': false,
        'community_id': widget.communityId,
      };

      
      Response response;
      if (widget.existingEvent != null) {
        response = await dio.put('/api/v1/events/${widget.existingEvent!.id}',
            options: ApiClient.forUser(widget.uid), data: payload);
      } else {
        response = await dio.post('/api/v1/events/',
            options: ApiClient.forUser(widget.uid), data: payload);
      }


      if ((response.statusCode == 200 || response.statusCode == 201) && mounted && _sameAccount) {
        await _showPostPrompt(
          title: _titleController.text.trim(),
          startDate: combinedStart,
          endDate: endDate,
          location: _locController.text.trim(),
          description: _announcementText(description),
        );
      }
    } catch (error) {
      if (mounted && _sameAccount) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(apiErrorText(error, isEnglish: _isEnglish)),
            backgroundColor: ThemeConfig.error,
          ),
        );
      }
    } finally {
      if (mounted && _sameAccount) {
        setState(() => _isLoading = false);
      }
    }
  }

  // PostContentView supports Markdown links and bold, but no italics.
  String _announcementText(String html) {
    final text = html
        .replaceAll(_lineBreak, '\n')
        .replaceAll(RegExp(r'</?i>'), '')
        .replaceAll(RegExp(r'</?b>'), '**');
    return text.replaceAllMapped(
      RegExp(r'<a href="([^"]+)">(.*?)</a>', dotAll: true),
      (match) {
        final url = match[1]!
            .replaceAll('&quot;', '"')
            .replaceAll('&amp;', '&');
        final label = match[2]!
            .replaceAll('&lt;', '<')
            .replaceAll('&gt;', '>')
            .replaceAll('&amp;', '&');
        if (label.trim().isEmpty) return url;
        if (label.contains(']') || label.contains('\n')) {
          return '$label ($url)';
        }
        final destination = url.replaceAll(')', '%29');
        return '[$label]($destination)';
      },
    );
  }

  Future<void> _showPostPrompt({
    required String title,
    required DateTime startDate,
    required DateTime? endDate,
    required String location,
    required String description,
  }) async {
    final communityId = widget.existingEvent?.communityId ?? widget.communityId;
    final english = Localizations.localeOf(context).languageCode == 'en';
    final destination = communityId == null
        ? (english ? 'the main feed (Home)' : 'समाज के मुख्य फीड (होम पेज)')
        : (english ? 'this community’s feed' : 'इस समुदाय के फीड');
    final shouldPublish = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return AlertDialog(
          scrollable: true,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Text(
            english ? 'Share event?' : 'पोस्ट साझा करें?',
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          content: Text(
            english
                ? 'Also share this event as a post on $destination?'
                : 'क्या आप इस कार्यक्रम को $destination पर एक पोस्ट के रूप में भी साझा करना चाहते हैं?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(english ? 'No' : 'नहीं', style: const TextStyle(color: ThemeConfig.textSecondary)),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(context, true),
              style: ElevatedButton.styleFrom(
                backgroundColor: ThemeConfig.primary,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: Text(english ? 'Yes, post' : 'हाँ, पोस्ट करें', style: const TextStyle(color: Colors.white)),
            ),
          ],
        );
      },
    );
    if (!mounted || !_sameAccount) return;
    if (shouldPublish == true) {
      final dateFormat = DateFormat('dd MMMM yyyy', english ? 'en' : 'hi');
      final startTime = TimeOfDay.fromDateTime(startDate).format(context);
      var schedule = startTime;
      if (endDate != null) {
        final endTime = TimeOfDay.fromDateTime(endDate).format(context);
        final endLabel = DateUtils.isSameDay(startDate, endDate)
            ? endTime
            : '${dateFormat.format(endDate)}, $endTime';
        schedule = english ? '$startTime to $endLabel' : '$startTime से $endLabel तक';
      }
      final heading = widget.existingEvent == null
          ? (english ? 'New event' : 'नवीन कार्यक्रम घोषणा')
          : (english ? 'Event update' : 'कार्यक्रम में बदलाव');
      final postText = [
        '📢 $heading: $title',
        '📅 ${english ? "Date" : "तिथि"}: ${dateFormat.format(startDate)}',
        '⏰ ${english ? "Time" : "समय"}: $schedule',
        '📍 ${english ? "Location" : "स्थान"}: $location',
        if (description.isNotEmpty)
          '\n${english ? "Description" : "विवरण"}: $description',
      ].join('\n');

      final published = await context.read<NewsProvider>().createPost(
        expectedUid: widget.uid,
        text: postText,
        postType: 'text',
        communityId: communityId,
      );
      if (!mounted || !_sameAccount) return;
      if (!published) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(english
                ? 'Event saved, but the announcement could not be posted.'
                : 'कार्यक्रम सहेजा गया, लेकिन घोषणा पोस्ट नहीं हो सकी।'),
            backgroundColor: ThemeConfig.error,
          ),
        );
      }
    }
    Navigator.pop(context, true);
  }

  bool get _hasDraft {
    final event = widget.existingEvent;
    final description = event?.description?.replaceAll(_lineBreak, '\n') ?? '';
    return _titleController.text.trim() != (event?.title ?? '').trim() ||
        _descController.text.trim() != description.trim() ||
        _locController.text.trim() != (event?.location ?? '').trim() ||
        _eventType != (event?.eventType ?? 'meeting') ||
        !DateUtils.isSameDay(_selectedDate, event?.startDate) ||
        _selectedTime !=
            (event == null ? null : TimeOfDay.fromDateTime(event.startDate)) ||
        _selectedImage != null;
  }

  Future<void> _onPop(bool didPop, Object? result) async {
    if (didPop || _isLoading || _isPickingImage) return;
    final english = Localizations.localeOf(context).languageCode == 'en';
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
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        _titleController,
        _descController,
        _locController,
      ]),
      builder: (context, child) => PopScope(
        canPop: !_isLoading && !_isPickingImage && !_hasDraft,
        onPopInvokedWithResult: _onPop,
        child: child!,
      ),
      child: _buildScaffold(context),
    );
  }

  Widget _buildCoverPreview() {
    final pickerPrompt = Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Icon(Icons.add_photo_alternate_outlined,
            color: ThemeConfig.textHint, size: 36),
        const SizedBox(height: 8),
        Text(
          _t('फ़ोटो चुनें', 'Choose photo'),
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.bold,
            color: ThemeConfig.textSecondary,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          _t('अधिकतम $_maxCoverSizeMb MB', 'Up to $_maxCoverSizeMb MB'),
          style: const TextStyle(fontSize: 11, color: ThemeConfig.textHint),
        ),
      ],
    );

    final selectedImage = _selectedImage;
    final savedCoverUrl = validatedPhotoUrl(widget.existingEvent?.coverImageUrl);
    if (selectedImage == null && savedCoverUrl == null) {
      return pickerPrompt;
    }

    final previewError = Center(
      child: Text(
        selectedImage != null
            ? _t('चुनी हुई फ़ोटो दिख नहीं रही है।\nबदलने के लिए टैप करें।', 'Selected photo unavailable.\nTap to replace.')
            : _t('मौजूदा फ़ोटो दिख नहीं रही है।\nबदलने के लिए टैप करें।', 'Current photo unavailable.\nTap to replace.'),
        textAlign: TextAlign.center,
      ),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(15),
      child: selectedImage != null
          ? Image.file(
              selectedImage,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stackTrace) => previewError,
            )
          : Image.network(
              savedCoverUrl!,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stackTrace) => previewError,
            ),
    );
  }

  Widget _buildScaffold(BuildContext context) {
    final dateText = _selectedDate == null
        ? 'dd/mm/yyyy'
        : DateFormat('dd/MM/yyyy').format(_selectedDate!);
    final timeText = _selectedTime == null ? '--:-- --' : _selectedTime!.format(context);

    final toolbarTitle = widget.existingEvent != null
        ? _t('कार्यक्रम अपडेट करें', 'Update event')
        : _t('नया कार्यक्रम जोड़ें', 'Add new event');
    final headerHeight = MediaQuery.textScalerOf(context).scale(22) * 1.5 + 24;
    return Scaffold(
      backgroundColor: ThemeConfig.background,
      appBar: AppBar(
        automaticallyImplyLeading: !_isLoading,
        toolbarHeight: headerHeight < kToolbarHeight ? kToolbarHeight : headerHeight,
        title: Tooltip(
          message: toolbarTitle,
          excludeFromSemantics: true,
          child: Text(
            toolbarTitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: ThemeConfig.textPrimary, fontWeight: FontWeight.bold),
          ),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        iconTheme: const IconThemeData(color: ThemeConfig.textPrimary),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: ThemeConfig.primary))
          : Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Image Upload Area
                          PhotoButton(
                            label: _t('कवर फ़ोटो चुनें', 'Choose cover photo'),
                            radius: 16,
                            onPressed: _isPickingImage ? null : _pickImage,
                            child: Container(
                              height: 120,
                              width: double.infinity,
                              decoration: BoxDecoration(
                                color: ThemeConfig.surface,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: ThemeConfig.border,
                                  style: BorderStyle.solid,
                                  width: 1.5,
                                ),
                              ),
                              child: _buildCoverPreview(),
                            ),
                          ),
                          if (_selectedImage != null)
                            TextButton.icon(
                              onPressed: _isPickingImage
                                  ? null
                                  : () => setState(() => _selectedImage = null),
                              icon: const Icon(Icons.undo),
                              label: Text(_t('नई फ़ोटो का चयन हटाएँ', 'Remove selected photo')),
                            ),
                          const SizedBox(height: 20),

                          // Input Fields
                          Text(
                            _t('कार्यक्रम का नाम *', 'Event name *'),
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: ThemeConfig.textSecondary),
                          ),
                          const SizedBox(height: 6),
                          TextFormField(
                            controller: _titleController,
                            minLines: 1,
                            maxLines: 6,
                            keyboardType: TextInputType.text,
                            textInputAction: TextInputAction.done,
                            inputFormatters: [FilteringTextInputFormatter.singleLineFormatter],
                            autovalidateMode: AutovalidateMode.onUserInteractionIfError,
                            validator: (v) => _validateEventField(v, _t('नाम', 'name')),
                            decoration: InputDecoration(
                              errorMaxLines: 12,
                              hintText: _t('कार्यक्रम का नाम लिखें', 'Enter event name'),
                              hintStyle: const TextStyle(color: ThemeConfig.textHint, fontSize: 13),
                              filled: true,
                              fillColor: ThemeConfig.surface,
                              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: ThemeConfig.border)),
                              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: ThemeConfig.border)),
                            ),
                          ),
                          const SizedBox(height: 16),

                          Text(
                            _t('कार्यक्रम का प्रकार *', 'Event type *'),
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: ThemeConfig.textSecondary),
                          ),
                          const SizedBox(height: 6),
                          DropdownButtonFormField<String>(
                            isExpanded: true,
                            isDense: false,
                            itemHeight: null,
                            value: _eventType,
                            items: _types.map((type) {
                              return DropdownMenuItem<String>(
                                value: type['value'],
                                child: Text(_t(type['label']!, type['en']!)),
                              );
                            }).toList(),
                            onChanged: (val) {
                              if (val != null) {
                                setState(() {
                                  _eventType = val;
                                });
                              }
                            },
                            decoration: InputDecoration(
                              filled: true,
                              fillColor: ThemeConfig.surface,
                              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: ThemeConfig.border)),
                              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: ThemeConfig.border)),
                            ),
                          ),
                          const SizedBox(height: 16),

                          // Date & Time pickers
                          LayoutBuilder(
                            builder: (context, constraints) {
                              final halfWidth = (constraints.maxWidth - 16) / 2;
                              final fontSize = MediaQuery.textScalerOf(context).scale(13);
                              final fieldWidth = halfWidth >= 56 + 7 * fontSize
                                  ? halfWidth
                                  : constraints.maxWidth;
                              return Wrap(
                                spacing: 16,
                                runSpacing: 16,
                                children: [
                                  SizedBox(
                                    width: fieldWidth,
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          _t('तिथि *', 'Date *'),
                                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: ThemeConfig.textSecondary),
                                        ),
                                        const SizedBox(height: 6),
                                        InkWell(
                                          onTap: _pickDate,
                                          borderRadius: BorderRadius.circular(12),
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                                            decoration: BoxDecoration(
                                              color: ThemeConfig.surface,
                                              borderRadius: BorderRadius.circular(12),
                                              border: Border.all(color: ThemeConfig.border),
                                            ),
                                            child: Row(
                                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                              children: [
                                                Expanded(
                                                  child: Text(
                                                    dateText,
                                                    style: TextStyle(
                                                      fontSize: 13,
                                                      color: _selectedDate == null ? ThemeConfig.textHint : ThemeConfig.textPrimary,
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(width: 6),
                                                const Icon(Icons.calendar_today, size: 16, color: ThemeConfig.textSecondary),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  SizedBox(
                                    width: fieldWidth,
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          _t('समय *', 'Time *'),
                                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: ThemeConfig.textSecondary),
                                        ),
                                        const SizedBox(height: 6),
                                        InkWell(
                                          onTap: _pickTime,
                                          borderRadius: BorderRadius.circular(12),
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                                            decoration: BoxDecoration(
                                              color: ThemeConfig.surface,
                                              borderRadius: BorderRadius.circular(12),
                                              border: Border.all(color: ThemeConfig.border),
                                            ),
                                            child: Row(
                                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                              children: [
                                                Expanded(
                                                  child: Text(
                                                    timeText,
                                                    style: TextStyle(
                                                      fontSize: 13,
                                                      color: _selectedTime == null ? ThemeConfig.textHint : ThemeConfig.textPrimary,
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(width: 6),
                                                const Icon(Icons.access_time, size: 16, color: ThemeConfig.textSecondary),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                          const SizedBox(height: 16),

                          Text(
                            _t('स्थान *', 'Location *'),
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: ThemeConfig.textSecondary),
                          ),
                          const SizedBox(height: 6),
                          TextFormField(
                            controller: _locController,
                            minLines: 1,
                            maxLines: 6,
                            keyboardType: TextInputType.text,
                            textInputAction: TextInputAction.done,
                            inputFormatters: [FilteringTextInputFormatter.singleLineFormatter],
                            autovalidateMode: AutovalidateMode.onUserInteractionIfError,
                            validator: (v) => _validateEventField(v, _t('स्थान', 'location')),
                            decoration: InputDecoration(
                              errorMaxLines: 12,
                              hintText: _t('स्थान लिखें', 'Enter location'),
                              hintStyle: const TextStyle(color: ThemeConfig.textHint, fontSize: 13),
                              filled: true,
                              fillColor: ThemeConfig.surface,
                              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: ThemeConfig.border)),
                              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: ThemeConfig.border)),
                            ),
                          ),
                          const SizedBox(height: 16),

                          Text(
                            _t('विवरण *', 'Description *'),
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: ThemeConfig.textSecondary),
                          ),
                          const SizedBox(height: 6),
                          Container(
                            decoration: BoxDecoration(
                              color: ThemeConfig.surface,
                              border: Border.all(color: ThemeConfig.border),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Column(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 0),
                                  decoration: const BoxDecoration(
                                    border: Border(bottom: BorderSide(color: ThemeConfig.border)),
                                  ),
                                  child: Row(
                                    children: [
                                      IconButton(
                                        icon: const Icon(Icons.format_bold),
                                        onPressed: () => _insertHtmlTag('<b>', '</b>'),
                                        tooltip: 'Bold',
                                        iconSize: 20,
                                        splashRadius: 20,
                                      ),
                                      IconButton(
                                        icon: const Icon(Icons.format_italic),
                                        onPressed: () => _insertHtmlTag('<i>', '</i>'),
                                        tooltip: 'Italic',
                                        iconSize: 20,
                                        splashRadius: 20,
                                      ),
                                      IconButton(
                                        icon: const Icon(Icons.link),
                                        onPressed: _insertLink,
                                        tooltip: 'Link',
                                        iconSize: 20,
                                        splashRadius: 20,
                                      ),
                                      IconButton(
                                        icon: const Icon(Icons.location_on_outlined),
                                        onPressed: () => _insertHtmlTag('📍 ', ''),
                                        tooltip: 'Location',
                                        iconSize: 20,
                                        splashRadius: 20,
                                      ),
                                    ],
                                  ),
                                ),
                                TextFormField(
                                  focusNode: _descFocus,
                                  controller: _descController,
                                  autovalidateMode: AutovalidateMode.onUserInteractionIfError,
                                  validator: (v) => v == null || v.trim().isEmpty ? _t('कृपया कार्यक्रम का विवरण लिखें', 'Enter the event description') : null,
                                  maxLines: 5,
                                  decoration: InputDecoration(
                                    errorMaxLines: 12,
                                    hintText: _t('कार्यक्रम का विवरण यहाँ लिखें... (Text select करके बोल्ड/इटैलिक बटन दबाएं)', 'Enter event details. Select text to apply bold or italic.'),
                                    hintStyle: const TextStyle(color: ThemeConfig.textHint, fontSize: 13),
                                    filled: true,
                                    fillColor: Colors.white,
                                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                                    border: InputBorder.none,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  // Fixed Bottom Orange Submission Button
                  SafeArea(
                    top: false,
                    minimum: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 48),
                      child: ElevatedButton(
                        onPressed: _isPickingImage ? null : _submit,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: ThemeConfig.primary,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          elevation: 2,
                        ),
                        child: Text(
                          widget.existingEvent == null ? _t('कार्यक्रम जोड़ें', 'Add event') : _t('कार्यक्रम अपडेट करें', 'Update event'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}
