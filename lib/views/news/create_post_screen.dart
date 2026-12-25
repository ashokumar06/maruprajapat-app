import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';
import '../../config/theme_config.dart';
import '../../providers/home_provider.dart';
import '../../providers/news_provider.dart';
import '../../providers/auth_provider.dart';
import '../../models/user_model.dart';
import '../../models/post_model.dart';
import 'poll_validation.dart';
import '../../services/api_client.dart';
import '../../services/api_error.dart';
import '../home/photo_url.dart';
import '../widgets/inline_youtube_player.dart';
import '../widgets/post_author_avatar.dart';
import '../widgets/post_content_view.dart';
import '../widgets/editor_format.dart';
import '../widgets/post_link.dart';
import '../widgets/post_location_link.dart';

class CreatePostScreen extends StatefulWidget {
  final PostModel? postToEdit;
  final int? communityId;
  const CreatePostScreen({super.key, this.postToEdit, this.communityId});

  @override
  State<CreatePostScreen> createState() => _CreatePostScreenState();
}

class _CreatePostScreenState extends State<CreatePostScreen> {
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
        body: Center(child: Text(Localizations.localeOf(context).languageCode == 'en'
            ? 'Account changed. Reopen the post editor.'
            : 'खाता बदल गया है। पोस्ट एडिटर फिर से खोलें।')),
      );
    }
    return _PostEditor(uid, widget.postToEdit, widget.communityId);
  }
}

double _editorToolbarHeight(BuildContext context) {
  final height = MediaQuery.textScalerOf(context).scale(22) * 1.5 + 24;
  return height < kToolbarHeight ? kToolbarHeight : height;
}

Widget _editorTitle(String label, {TextStyle? style}) => Tooltip(
  message: label,
  excludeFromSemantics: true,
  child: Text(label, style: style, maxLines: 1, overflow: TextOverflow.ellipsis),
);

class _PostEditor extends StatefulWidget {
  const _PostEditor(this.uid, this.postToEdit, this.communityId);

  final String uid;
  final PostModel? postToEdit;
  final int? communityId;

  @override
  State<_PostEditor> createState() => _PostEditorState();
}

class _PostEditorState extends State<_PostEditor> {
  bool get _sameAccount =>
      context.read<AuthProvider>().firebaseUser?.uid == widget.uid;

  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _contentFocus = FocusNode();
  final _contentController = TextEditingController();
  final _youtubeController = TextEditingController();
  final _locationController = TextEditingController();

  // Secondary screen controllers
  final _photoDescController = TextEditingController();
  final _ytTitleController = TextEditingController();
  final _ytDescController = TextEditingController();
  final _pollQuestionController = TextEditingController();

  File? _selectedImage;
  bool _isPickingImage = false;
  bool _isUploadingImage = false;
  bool _isSubmitting = false;

  // Screen state machine: 0 = Main Form, 1 = Photo Config, 2 = YouTube Config, 3 = Poll Config, 4 = Preview
  int _currentStep = 0;

  // Selected Type
  String _selectedPostType = 'text'; // 'text', 'poll', 'achievement', 'event'

  // Pinned toggle (Admins only)
  bool _isPinned = false;

  bool _canPin(UserModel? user) =>
      user?.role == 'admin' || user?.role == 'superadmin';
  String _legacyDraftVisibility = 'public';

  // Coordinates
  double? _latitude;
  double? _longitude;

  // Poll options
  final List<TextEditingController> _pollOptionControllers = [];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.postToEdit == null && _pollOptionControllers.isEmpty) {
      _pollOptionControllers.addAll([
        TextEditingController(text: _t(context, 'पूर्ण समर्थन', 'Full support')),
        TextEditingController(text: _t(context, 'आर्थिक सहयोग', 'Financial support')),
      ]);
    }
  }

  // Emoji/Feeling
  String? _selectedFeeling;

  String? _existingImageUrl;
  String? _draftPrefix;
  int _draftRevision = 0;
  Future<void>? _pendingDraft;
  bool _exitPending = false;
  bool _draftSaveFailed = false;
  bool _changedWithoutAutosave = false;

  bool get _needsExitConfirmation =>
      _draftSaveFailed || _changedWithoutAutosave || _selectedImage != null;
  bool _loadingDraft = false;
  bool _draftLoadFailed = false;

  @override
  void initState() {
    super.initState();
    if (widget.postToEdit != null) {
      final post = widget.postToEdit!;
      final parts = post.contentParts;
      _titleController.text = parts.title ?? '';
      _contentController.text = parts.body;
      _selectedPostType = post.postType;
      // PostUpdate preserves type and choices. Keep vote indices intact.
      if (post.postType == 'poll') {
        for (final option in post.pollOptions ?? const <String>[]) {
          _pollOptionControllers.add(TextEditingController(text: option));
        }
      }
      _locationController.text = post.locationName ?? '';
      _latitude = post.latitude;
      _longitude = post.longitude;
      _youtubeController.text = post.youtubeUrl ?? '';
      _isPinned = post.isPinned;
      final imageUrl = post.mediaUrl?.trim();
      _existingImageUrl = imageUrl == null || imageUrl.isEmpty ? null : imageUrl;
    } else {
      // Legacy keys have no owner or destination. Never auto-restore them.
      final userId = context.read<AuthProvider>().currentUserModel?.id;
      if (userId != null && userId > 0) {
        _draftPrefix = 'draft_post_${userId}_${widget.communityId ?? 'feed'}_';
        _loadingDraft = true;
        _loadLocalDraft();
      }
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _contentFocus.dispose();
    _contentController.dispose();
    _youtubeController.dispose();
    _locationController.dispose();
    _photoDescController.dispose();
    _ytTitleController.dispose();
    _ytDescController.dispose();
    _pollQuestionController.dispose();
    for (var c in _pollOptionControllers) {
      c.dispose();
    }
    super.dispose();
  }

  // Text fields can still reference removed controllers until the rebuild.
  void _disposeAfterFrame(TextEditingController controller) {
    WidgetsBinding.instance.addPostFrameCallback((_) => controller.dispose());
  }

  // --- Local Persistence (Auto-Save) ---
  void _retryDraftLoad() {
    if (_loadingDraft) return;
    setState(() {
      _draftLoadFailed = false;
      _loadingDraft = true;
    });
    _loadLocalDraft();
  }

  Future<void> _loadLocalDraft() async {
    try {
      await _restoreDraftFields();
    } catch (_) {
      // Keep the saved draft intact if any field could not be read.
      _draftLoadFailed = true;
    } finally {
      if (mounted) setState(() => _loadingDraft = false);
    }
  }

  Future<void> _restoreDraftFields() async {
    final prefix = _draftPrefix;
    if (prefix == null) return;
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _titleController.text = prefs.getString('${prefix}title') ?? '';
      _contentController.text = prefs.getString('${prefix}content') ?? '';
      _selectedPostType = prefs.getString('${prefix}type') ?? 'text';
      _locationController.text = prefs.getString('${prefix}location') ?? '';
      _latitude = prefs.getDouble('${prefix}lat');
      _longitude = prefs.getDouble('${prefix}lng');
      _youtubeController.text = prefs.getString('${prefix}youtube') ?? '';
      _selectedFeeling = prefs.getString('${prefix}feeling');
      _legacyDraftVisibility = prefs.getString('${prefix}visibility') ?? 'public';

      // Secondary fields
      _photoDescController.text =
          prefs.getString('${prefix}photo_desc') ?? '';
      _ytTitleController.text = prefs.getString('${prefix}yt_title') ?? '';
      _ytDescController.text = prefs.getString('${prefix}yt_desc') ?? '';
      _pollQuestionController.text = prefs.getString('${prefix}poll_q') ?? '';
      _isPinned = prefs.getBool('${prefix}pinned') ?? false;

      // Load poll options if saved
      final savedOptions = prefs.getStringList('${prefix}poll_options');
      if (savedOptions != null && savedOptions.isNotEmpty) {
        for (var c in _pollOptionControllers) {
          _disposeAfterFrame(c);
        }
        _pollOptionControllers.clear();
        for (var opt in savedOptions) {
          _pollOptionControllers.add(TextEditingController(text: opt));
        }
      }
    });
  }

  Future<void> _saveLocalDraft() {
    final prefix = _draftPrefix;
    if (prefix == null) {
      if (!_changedWithoutAutosave && mounted) {
        setState(() => _changedWithoutAutosave = true);
      }
      return Future<void>.value();
    }
    final save = _persistDraft(prefix);
    if (_pendingDraft == null && mounted) {
      setState(() => _pendingDraft = save);
    } else {
      _pendingDraft = save;
    }
    return save;
  }

  Future<void> _persistDraft(String prefix) async {
    final revision = ++_draftRevision;
    var saved = false;
    try {
      saved = await _writeLocalDraft(prefix);
    } catch (_) {
      // Storage failures must not interrupt editing.
    }
    if (revision != _draftRevision) return;
    _pendingDraft = null;
    if (mounted) {
      setState(() => _draftSaveFailed = !saved);
    }
  }

  Future<bool> _writeLocalDraft(String prefix) async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return false;
    final results = await Future.wait([
      prefs.setString('${prefix}title', _titleController.text),
      prefs.setString('${prefix}content', _contentController.text),
      prefs.setString('${prefix}type', _selectedPostType),
      prefs.setString('${prefix}location', _locationController.text),
      if (_latitude != null)
        prefs.setDouble('${prefix}lat', _latitude!)
      else
        prefs.remove('${prefix}lat'),
      if (_longitude != null)
        prefs.setDouble('${prefix}lng', _longitude!)
      else
        prefs.remove('${prefix}lng'),
      prefs.setString('${prefix}youtube', _youtubeController.text),
      prefs.setString('${prefix}visibility', _legacyDraftVisibility),
      if (_selectedFeeling != null)
        prefs.setString('${prefix}feeling', _selectedFeeling!)
      else
        prefs.remove('${prefix}feeling'),
      prefs.setString('${prefix}photo_desc', _photoDescController.text),
      prefs.setString('${prefix}yt_title', _ytTitleController.text),
      prefs.setString('${prefix}yt_desc', _ytDescController.text),
      prefs.setString('${prefix}poll_q', _pollQuestionController.text),
      prefs.setBool('${prefix}pinned', _isPinned),
      prefs.setStringList('${prefix}poll_options', _pollOptionControllers.map((c) => c.text).toList()),
    ]);
    return results.every((written) => written);
  }

  Future<void> _exitEditor() async {
    if (_exitPending) return;
    _exitPending = true;
    try {
      final pending = _pendingDraft;
      if (pending != null) {
        final revision = _draftRevision;
        await pending;
        // Editing or navigating while storage was busy cancels this exit.
        if (!mounted ||
            revision != _draftRevision ||
            _currentStep != 0 ||
            _isSubmitting ||
            _isUploadingImage ||
            ModalRoute.of(context)?.isCurrent != true) {
          return;
        }
      }
      if (mounted) await _confirmExitIfNeeded();
    } finally {
      _exitPending = false;
    }
  }

  Future<void> _confirmExitIfNeeded() async {
    if (_needsExitConfirmation) {
      final leave = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          scrollable: true,
          title: Text(_t(ctx, 'बिना सहेजे बाहर जाएँ?', 'Leave without saving?')),
          content: Text(
            _draftSaveFailed || _changedWithoutAutosave
                ? _t(ctx, 'बाहर जाने पर बिना सहेजे बदलाव खो जाएँगे।',
                    'You’ll lose unsaved changes if you leave.')
                : _t(ctx, 'ड्राफ़्ट में फ़ोटो सेव नहीं होती। फिर से फ़ोटो चुननी होगी।',
                    'Drafts don’t save photos. You’ll need to select the photo again.'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(_t(ctx, 'लिखते रहें', 'Keep editing')),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(_t(ctx, 'बाहर जाएँ', 'Leave')),
            ),
          ],
        ),
      );
      if (!mounted || leave != true) return;
    }
    Navigator.pop(context);
  }

  Future<bool> _clearLocalDraft() async {
    final prefix = _draftPrefix;
    if (prefix == null) return true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final keys = prefs.getKeys().where((key) => key.startsWith(prefix));
      final results = await Future.wait(keys.map(prefs.remove));
      return results.every((removed) => removed);
    } catch (_) {
      // The server already saved the post. Retrying could create a duplicate.
      return false;
    }
  }

  bool get _hasImage => _selectedImage != null || _existingImageUrl != null;
  List<String> get _pollOptions => _pollOptionControllers
      .map((c) => c.text.trim())
      .where((t) => t.isNotEmpty)
      .toList();

  bool _checkPollOptions({bool isDraft = false}) {
    if (_selectedPostType != 'poll') return true;
    final existing = widget.postToEdit;
    if (existing == null) return !hasInvalidPollOptions(context, _pollOptions);
    if (!existing.isDraft || isDraft) return true;
    return !hasInvalidPollOptions(context, existing.pollOptions);
  }

  bool get _hasYoutube => _youtubeController.text.trim().isNotEmpty;

  // The API stores captions in text_content alongside the main post body.
  String get _feelingLabel {
    final feeling = _selectedFeeling;
    if (feeling == null) return '';
    return _t(
      context,
      'महसूस कर रहे हैं $feeling',
      'Feeling ${_feelings[feeling] ?? feeling}',
    );
  }

  bool get _hasDetachedCaption =>
      !_hasImage && _photoDescController.text.trim().isNotEmpty;

  String get _captionReminder => _t(
    context,
    'कैप्शन के लिए फोटो चुनें या कैप्शन हटाएँ।',
    'Select a photo for this caption or discard the caption.',
  );

  bool _checkPhotoCaption() {
    if (!_hasDetachedCaption) return true;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(_captionReminder)),
    );
    return false;
  }

  String get _postBody => [
    _contentController.text,
    if (_hasImage) _photoDescController.text,
    if (_hasYoutube) ...[_ytTitleController.text, _ytDescController.text],
    _feelingLabel,
  ].map((text) => text.trim()).where((text) => text.isNotEmpty).join('\n\n');

  String? get _youtubeLinkError {
    final url = _youtubeController.text.trim();
    if (url.isEmpty || YoutubePlayerController.convertUrlToId(url) != null) {
      return null;
    }
    return _t(context, 'मान्य YouTube लिंक डालें।', 'Please enter a valid YouTube link.');
  }

  bool _checkVideo({bool isDraft = false}) {
    final linkError = isDraft ? null : _youtubeLinkError;
    if (linkError != null) {
      _openYoutubeComposer();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(linkError),
          backgroundColor: ThemeConfig.error,
        ),
      );
      return false;
    }
    if (_hasYoutube ||
        (_ytTitleController.text.trim().isEmpty &&
            _ytDescController.text.trim().isEmpty)) {
      return true;
    }
    _openYoutubeComposer();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(_t(
          context,
          'YouTube लिंक जोड़ें या वीडियो का शीर्षक और विवरण हटाएँ।',
          'Add a YouTube link or clear the video title and description.',
        )),
      ),
    );
    return false;
  }

  void _onYoutubeChanged(String _) {
    setState(() {});
    _saveLocalDraft();
  }

  bool _isMemberOrAdmin(UserModel? user) {
    final role = user?.role;
    return role == 'member' || role == 'admin' || role == 'superadmin';
  }

  static const int _dailyPostLimit = 100;

  String _t(BuildContext context, String hi, String en) {
    return Localizations.localeOf(context).languageCode == 'en' ? en : hi;
  }

  int _countTodayPostsForUser(List<PostModel> posts, int userId) {
    final today = DateTime.now();
    return posts.where((post) {
      return post.authorId == userId &&
          !post.isDraft &&
          DateUtils.isSameDay(post.createdAt?.toLocal(), today);
    }).length;
  }

  Future<bool> _confirmPublicDraft() async {
    return await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(_t(context, 'सार्वजनिक पोस्ट', 'Public post')),
        content: Text(_t(
          context,
          'इस ड्राफ्ट के लिए चुनी गई दर्शक सीमा उपलब्ध नहीं है। प्रकाशित होने पर पोस्ट सार्वजनिक होगी।',
          'The audience restriction saved with this draft is unavailable. Anyone can see the post once published.',
        )),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(_t(context, 'रद्द करें', 'Cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(_t(context, 'सार्वजनिक रखें', 'Allow public access')),
          ),
        ],
      ),
    ) ?? false;
  }

  bool get _canAcceptPhoto =>
      !_exitPending &&
      !_isSubmitting &&
      _currentStep == 0 &&
      ModalRoute.of(context)?.isCurrent == true &&
      _sameAccount &&
      context.read<AuthProvider>().currentUserModel?.uid == widget.uid;

  Future<void> _pickImage() async {
    if (!mounted || _isPickingImage || !_canAcceptPhoto) return;

    if (_hasImage) {
      setState(() => _currentStep = 1);
      return;
    }

    if (_hasYoutube) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _t(context, 'यूट्यूब वीडियो लिंक होने पर फोटो अपलोड नहीं की जा सकती।', 'Remove the YouTube link before adding a photo.'),
          ),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    if (!_checkVideo()) return;
    setState(() => _isPickingImage = true);
    try {
      final pickedFile = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 400,
        maxHeight: 400,
        imageQuality: 60,
      );

      if (!mounted || pickedFile == null || !_canAcceptPhoto || _hasYoutube) {
        return;
      }

      final file = File(pickedFile.path);
      final bytes = await file.length();
      if (!mounted || !_canAcceptPhoto || _hasYoutube) return;
      if (bytes > 5 * 1024 * 1024) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_t(
              context,
              '5 MB या उससे छोटी फ़ोटो चुनें।',
              'Choose a photo of 5 MB or less.',
            )),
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
      if (!mounted || !_canAcceptPhoto || _hasYoutube) return;
      if (!readable) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_t(
              context,
              'यह फ़ोटो खुल नहीं रही है। दूसरी फ़ोटो चुनें।',
              'Could not open this photo. Choose another photo.',
            )),
            backgroundColor: ThemeConfig.error,
          ),
        );
        return;
      }

      setState(() {
        _selectedImage = file;
        _currentStep = 1;
      });
      _saveLocalDraft();
    } catch (e) {
      if (mounted && _canAcceptPhoto && !_hasYoutube) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_t(context, 'फोटो चुनने में त्रुटि', 'Could not select photo.')),
            backgroundColor: ThemeConfig.error,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isPickingImage = false);
    }
  }

  Future<void> _discardCaption() async {
    final caption = _photoDescController.text;
    final confirmed = await _confirmRemoval(
      _t(context, 'कैप्शन हटाएँ?', 'Discard caption?'),
      caption,
    );
    if (!mounted || !confirmed || _hasImage || _photoDescController.text != caption) {
      return;
    }
    setState(_photoDescController.clear);
    _saveLocalDraft();
  }

  Future<void> _removeImage() async {
    final confirmed = await _confirmRemoval(
      _t(context, 'फ़ोटो हटाएँ?', 'Remove photo?'),
      _t(
        context,
        'इस पोस्ट से फ़ोटो हट जाएगी। कैप्शन दूसरी फ़ोटो के लिए रहेगा।',
        'This will remove the photo from this post. You can reuse the caption with another photo.',
      ),
    );
    if (!mounted || !confirmed || !_hasImage) return;

    setState(() {
      _selectedImage = null;
      _existingImageUrl = null;
      _currentStep = 0;
    });
    _saveLocalDraft();
  }

  Future<String?> _uploadImage(File file) async {
    setState(() => _isUploadingImage = true);
    try {
      final dio = ApiClient().dio;
      final fileName = file.path.split('/').last;
      final formData = FormData.fromMap({
        'file': await MultipartFile.fromFile(file.path, filename: fileName),
      });

      final response = await dio.post('/api/v1/upload/image', options: ApiClient.forUser(widget.uid), data: formData);
      final data = response.data;
      if (response.statusCode == 200 && data is Map && data['success'] == true) {
        final url = data['url'];
        if (url is String && url.trim().isNotEmpty) {
          return url.trim();
        }
      }
    } finally {
      if (mounted) {
        setState(() => _isUploadingImage = false);
      }
    }
    return null;
  }

  static const _contentLimit = 2000;

  String get _contentLimitMessage => _t(
    context,
    'फ़ॉर्मैट और लिंक सहित अधिकतम $_contentLimit अक्षर लिखें।',
    'Keep the post within $_contentLimit characters including formatting and links.',
  );

  void _applyFormat(void Function(TextEditingController, FocusNode) edit) {
    final draft = TextEditingController.fromValue(_contentController.value);
    edit(draft, _contentFocus);
    final result = draft.value;
    draft.dispose();
    if (result.text.characters.length > _contentLimit) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_contentLimitMessage)),
      );
      return;
    }
    _contentController.value = result;
    _saveLocalDraft();
  }

  void _insertFormat(String formatStart, [String formatEnd = '']) {
    _applyFormat(
      (draft, focus) => insertEditorFormat(draft, focus, formatStart, formatEnd),
    );
  }

  Future<void> _insertLink() async {
    final draft = _contentController.value;
    final selection = draft.selection;
    final selected = selection.isValid ? selection.textInside(draft.text) : '';
    final selectedText = selected.trim();
    // Preserve word and paragraph separators. For whitespace alone, insert after it.
    final end = selection.isValid ? selection.end : draft.text.length;
    final start = end - selected.trimLeft().length;
    final value = draft.copyWith(
      selection: TextSelection(
        baseOffset: start,
        extentOffset: start + selectedText.length,
      ),
    );
    if (linkWouldBreakBullet(value)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _t(
              context,
              'बुलेट के बाद टैप करें या सिर्फ़ उसका टेक्स्ट चुनें।',
              'Tap after the bullet or select only the item text.',
            ),
          ),
        ),
      );
      return;
    }
    final splitsLink = selectionSplitsLink(value);
    if (splitsLink || selectionSplitsStyle(value)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _t(
              context,
              splitsLink
                  ? 'पहले मौजूदा लिंक से बाहर टैप करें।'
                  : 'पहले बोल्ड या इटैलिक टेक्स्ट से बाहर टैप करें।',
              splitsLink
                  ? 'Tap outside the existing link first.'
                  : 'Tap outside bold or italic text first.',
            ),
          ),
        ),
      );
      return;
    }
    final formKey = GlobalKey<FormState>();
    var label = selectedText;
    var url = '';

    String linkedText() =>
        value.text.replaceRange(start, value.selection.end, '[$label]($url)');

    final shouldInsert = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          scrollable: true,
          title: Text(_t(context, 'लिंक जोड़ें', 'Add link')),
          content: Form(
            key: formKey,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  initialValue: selectedText,
                  minLines: 1,
                  maxLines: 6,
                  keyboardType: TextInputType.text,
                  textInputAction: TextInputAction.done,
                  inputFormatters: [FilteringTextInputFormatter.singleLineFormatter],
                  onChanged: (value) => label = value.trim(),
                  validator: (_) {
                    if (label.isEmpty) {
                      return _t(context, 'लिंक टेक्स्ट लिखें', 'Enter link text');
                    }
                    if (RegExp(r'[\]\r\n]').hasMatch(label)) {
                      return _t(
                        context,
                        'लिंक टेक्स्ट एक लाइन में लिखें और ] हटाएँ',
                        'Keep link text on one line and remove ]',
                      );
                    }
                    return null;
                  },
                  decoration: InputDecoration(
                    errorMaxLines: 12,
                    labelText: _t(context, 'लिंक टेक्स्ट', 'Link text'),
                    hintMaxLines: 6,
                    hintText: _t(context, 'उदा. समाज वेबसाइट', 'e.g. Community website'),
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  minLines: 1,
                  maxLines: 6,
                  textInputAction: TextInputAction.done,
                  inputFormatters: [FilteringTextInputFormatter.singleLineFormatter],
                  onChanged: (value) => url = value.trim(),
                  validator: (_) {
                    if (url.isEmpty) {
                      return _t(context, 'URL लिखें', 'Enter a URL');
                    }
                    if (RegExp(r'[)\s]').hasMatch(url)) {
                      return _t(
                        context,
                        'URL में स्पेस की जगह %20 और ) की जगह %29 लिखें',
                        'Use %20 for spaces and %29 for ) in the URL',
                      );
                    }
                    if (parsePostLink(url) == null) {
                      return _t(
                        context,
                        'मान्य HTTP या HTTPS लिंक डालें',
                        'Enter a valid HTTP or HTTPS link',
                      );
                    }
                    if (linkedText().characters.length > _contentLimit) {
                      return _contentLimitMessage;
                    }
                    return null;
                  },
                  keyboardType: TextInputType.url,
                  autocorrect: false,
                  smartQuotesType: SmartQuotesType.disabled,
                  smartDashesType: SmartDashesType.disabled,
                  decoration: const InputDecoration(
                    errorMaxLines: 12,
                    labelText: 'URL',
                    hintMaxLines: 6,
                    hintText: 'https://example.com',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(_t(context, 'रद्द करें', 'Cancel')),
            ),
            ElevatedButton(
              onPressed: () {
                if (formKey.currentState!.validate()) {
                  Navigator.pop(dialogContext, true);
                }
              },
              child: Text(_t(context, 'जोड़ें', 'Add')),
            ),
          ],
        );
      },
    );

    if (!mounted || shouldInsert != true) return;

    if (_contentController.text != draft.text) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _t(
              context,
              'पोस्ट बदल गई है। लिंक दोबारा जोड़ें।',
              'The post changed. Please add the link again.',
            ),
          ),
        ),
      );
      return;
    }

    _contentController.value = TextEditingValue(
      text: linkedText(),
      selection: TextSelection.collapsed(offset: start + '[$label]($url)'.length),
    );
    _saveLocalDraft();
    setState(() {});
  }

  Future<void> _showLocationDialog() async {
    final originalName = _locationController.text;
    var pendingName = originalName;
    final savedName = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return _scrollableSheet(
          context,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                originalName.trim().isEmpty
                    ? _t(context, 'स्थान जोड़ें', 'Add location')
                    : _t(context, 'स्थान बदलें', 'Edit location'),
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              TextFormField(
                initialValue: pendingName,
                onChanged: (value) => pendingName = value,
                decoration: InputDecoration(
                  labelText: _t(context, 'स्थान का नाम', 'Location name'),
                  helperText: _t(context, 'उदा. Ramnagar, Barmer', 'e.g. Ramnagar, Barmer'),
                  helperMaxLines: 4,
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              ElevatedButton.icon(
                onPressed: () => openLocation(
                  context,
                  name: pendingName,
                  latitude: pendingName == _locationController.text ? _latitude : null,
                  longitude: pendingName == _locationController.text ? _longitude : null,
                ),
                icon: const Icon(Icons.map),
                label: Text(_t(context, 'मैप पर देखें', 'View on map')),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () {
                  Navigator.pop(context, pendingName);
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: ThemeConfig.primary,
                ),
                child: Text(
                  _t(context, 'सहेजें (Save)', 'Save'),
                  style: TextStyle(color: Colors.white),
                ),
              ),
            ],
          ),
        );
      },
    );
    if (!mounted || savedName == null || _locationController.text != originalName) return;
    if (savedName.trim().isEmpty && originalName.trim().isNotEmpty) {
      final confirmed = await _confirmRemoval(
        _t(context, 'स्थान हटाएँ?', 'Remove location?'),
        originalName,
      );
      if (!mounted || !confirmed || _locationController.text != originalName) return;
    }
    setState(() {
      if (savedName.trim() != _locationController.text.trim()) {
        _latitude = null;
        _longitude = null;
      }
      _locationController.text = savedName.trim();
    });
    await _saveLocalDraft();
  }

  void _openYoutubeComposer() {
    if (_hasImage && !_hasYoutube) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_t(context, 'पहले फोटो हटाएँ।', 'Remove the photo before adding a YouTube link.')),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }
    setState(() => _currentStep = 2);
  }

  static const _feelings = {
    '😊 खुश': '😊 Happy',
    '😇 धन्य': '😇 Blessed',
    '🎉 उत्साहित': '🎉 Excited',
    '🤝 गर्व': '🤝 Proud',
    '🙏 आभारी': '🙏 Grateful',
    '💔 दुखी': '💔 Sad',
  };

  Widget _scrollableSheet(BuildContext context, {required Widget child}) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: child,
        ),
      ),
    );
  }

  void _showFeelingsDialog() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return _scrollableSheet(
          context,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _t(context, 'अपनी भावना चुनें', 'Choose a feeling'),
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: _feelings.keys.map((f) {
                  return ChoiceChip(
                    label: Text(_t(context, f, _feelings[f]!)),
                    selected: _selectedFeeling == f,
                    onSelected: (selected) {
                      setState(() {
                        _selectedFeeling = selected ? f : null;
                      });
                      _saveLocalDraft();
                      Navigator.pop(context);
                    },
                  );
                }).toList(),
              ),
            ],
          ),
        );
      },
    );
  }

  String _moveToDraftsLabel(BuildContext context) =>
      _t(context, 'ड्राफ्ट में ले जाएँ', 'Move to drafts');

  Future<void> _saveDraft() async {
    if (widget.postToEdit?.isDraft == false) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          scrollable: true,
          title: Text(_t(context, 'पोस्ट को ड्राफ्ट में ले जाएँ?', 'Move post to drafts?')),
          content: Text(_t(
            context,
            'आपके बदलाव सहेजे जाएँगे और दोबारा प्रकाशित करने तक पोस्ट फ़ीड में नहीं दिखेगी।',
            'Your changes will be saved. This post will leave the feed until you publish it again.',
          )),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(_t(context, 'रद्द करें', 'Cancel')),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(_moveToDraftsLabel(context)),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }
    await _submitPost(isDraft: true);
  }

  String _pollText(String title, String question, String body) =>
      [title, question, body].where((part) => part.isNotEmpty).join('\n\n');

  String get _effectiveText {
    final content = _postBody;
    final title = _titleController.text.trim();
    final pollQuestion = _pollQuestionController.text.trim();
    return _selectedPostType == 'poll'
        ? _pollText(title, pollQuestion, content)
        : title.isNotEmpty
            ? '$title\n\n$content'
            : content;
  }

  bool _checkPublishContent(String text) {
    if (text.isNotEmpty || _hasImage || _hasYoutube) return true;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          _selectedPostType == 'poll'
              ? _t(context, 'पोल में सवाल, शीर्षक, विवरण, फोटो या वीडियो जोड़ें।', 'Add a poll question, title, description, photo, or video.')
              : _t(context, 'कम से कम एक शीर्षक, विवरण, फोटो या वीडियो जोड़ें।', 'Add at least a title, description, photo, or video.'),
        ),
        backgroundColor: ThemeConfig.error,
      ),
    );
    return false;
  }

  Future<void> _submitPost({required bool isDraft}) async {
    if (!mounted || !_sameAccount) return;
    if (_isPickingImage || _isSubmitting) return;

    if (!_checkPhotoCaption() || !_checkVideo(isDraft: isDraft)) return;
    final ytUrl = _youtubeController.text.trim();
    final locationName = _locationController.text.trim();
    final homeProvider = context.read<HomeProvider>();
    final editedPostId = widget.postToEdit?.id;
    final newsProvider = Provider.of<NewsProvider>(context, listen: false);
    final authUser = Provider.of<AuthProvider>(context, listen: false).currentUserModel;

    final pollOptions = widget.postToEdit == null && _selectedPostType == 'poll'
        ? _pollOptions
        : null;

    final existing = widget.postToEdit;
    if (!_checkPollOptions(isDraft: isDraft)) return;

    final effectiveText = _effectiveText;

    if (!isDraft) {
      if (!_isMemberOrAdmin(authUser)) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _t(context, 'पोस्ट करने के लिए सदस्य या एडमिन होना जरूरी है।', 'Only members or admins can create posts.'),
            ),
            backgroundColor: ThemeConfig.error,
          ),
        );
        return;
      }

      if (!_checkPublishContent(effectiveText)) return;
    }

    setState(() => _isSubmitting = true);
    try {
      if (!isDraft && existing?.isDraft != false && authUser != null) {
        if (newsProvider.trendingPosts.isEmpty) {
          await newsProvider.fetchNewsFeed();
          if (!mounted || !_sameAccount) return;
        }
        final todayCount = _countTodayPostsForUser(newsProvider.trendingPosts, authUser.id);
        if (todayCount >= _dailyPostLimit) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                _t(
                  context,
                  'एक दिन में अधिकतम 100 पोस्ट ही कर सकते हैं।',
                  'You can publish up to 100 posts per day.',
                ),
              ),
              backgroundColor: ThemeConfig.error,
            ),
          );
          return;
        }
      }

      // Server drafts also lose the old local audience setting.
      if (_legacyDraftVisibility != 'public') {
        if (!await _confirmPublicDraft() || !mounted || !_sameAccount) return;
      }

      String? uploadedUrl = _existingImageUrl;
      if (_selectedImage != null) {
        Object? uploadError;
        try {
          uploadedUrl = validatedPhotoUrl(await _uploadImage(_selectedImage!));
        } catch (error) {
          uploadedUrl = null;
          uploadError = error;
        }
        if (uploadedUrl == null) {
          if (mounted && _sameAccount) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  (uploadError == null ? null : apiFailureText(context, uploadError)) ??
                      _t(context, 'फोटो अपलोड नहीं हो सका। कृपया फिर से कोशिश करें।', 'Photo upload failed. Please try again.'),
                ),
                backgroundColor: ThemeConfig.error,
              ),
            );
          }
          return;
        }
      }

      String finalPostType = _selectedPostType;
      if (_selectedPostType == 'text') {
        if (_hasImage) {
          finalPostType = 'image';
        } else if (ytUrl.isNotEmpty) {
          finalPostType = 'video';
        }
      }
 
      final resolvedMediaUrl = (uploadedUrl != null && uploadedUrl.isNotEmpty) ? uploadedUrl : null;
      final resolvedYoutubeUrl = ytUrl.isNotEmpty ? ytUrl : null;

      if (mounted && _sameAccount) {
        Object? submitError;
        final success = widget.postToEdit != null
            ? await newsProvider.updatePost(
                widget.postToEdit!.id,
                expectedUid: widget.uid,
                onError: (error) => submitError = error,
                text: effectiveText,
                // PUT ignores null. Clear only attachments present before editing.
                mediaUrl: resolvedMediaUrl ?? (widget.postToEdit!.mediaUrl != null ? '' : null),
                isDraft: isDraft,
                youtubeUrl: resolvedYoutubeUrl ?? (widget.postToEdit!.youtubeUrl != null ? '' : null),
                // Null preserves any pin changes since the editor opened.
                isPinned: _canPin(authUser) && _isPinned != widget.postToEdit!.isPinned
                    ? _isPinned
                    : null,
                locationName: locationName == (widget.postToEdit!.locationName ?? '').trim()
                    ? null
                    : locationName,
                latitude: _latitude,
                longitude: _longitude,
              )
            : await newsProvider.createPost(
                expectedUid: widget.uid,
                onError: (error) => submitError = error,
                text: effectiveText,
                mediaUrl: resolvedMediaUrl,
                isDraft: isDraft,
                youtubeUrl: resolvedYoutubeUrl,
                postType: finalPostType,
                isPinned: _canPin(authUser) && _isPinned,
                locationName: locationName.isNotEmpty ? locationName : null,
                latitude: _latitude,
                longitude: _longitude,
                pollOptions: pollOptions,
                communityId: widget.communityId,
              );

        if (!mounted || !_sameAccount) return;
        if (success && editedPostId != null) {
          unawaited(homeProvider.refreshAfterEdit(editedPostId));
        }
        if (success) {
          final cleared = widget.postToEdit != null || await _clearLocalDraft();
          if (!mounted || !_sameAccount) return;

          final message = isDraft
              ? _t(context, 'ड्राफ्ट सहेज लिया गया है।', 'Draft saved.')
              : existing?.isDraft == false
                  ? _t(context, 'बदलाव सहेज लिए गए हैं।', 'Changes saved.')
                  : _t(context, 'पोस्ट सफलतापूर्वक प्रकाशित हो गई है।', 'Post published.');
          final warning = cleared
              ? ''
              : _t(context, ' इस डिवाइस पर ड्राफ्ट की कॉपी रह सकती है।',
                  ' A draft copy may remain on this device.');
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('$message$warning'),
              backgroundColor: cleared ? ThemeConfig.success : Colors.orange.shade900,
            ),
          );
          Navigator.pop(context, !isDraft);
        } else {
          if (mounted && _sameAccount) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  (submitError == null ? null : apiFailureText(context, submitError!)) ??
                      _t(context, 'पोस्ट सहेजने/प्रकाशित करने में विफल।', 'Could not save or publish post.'),
                ),
                backgroundColor: ThemeConfig.error,
              ),
            );
          }
        }
      }
    } catch (e) {
      if (mounted && _sameAccount) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_t(context, 'कोई त्रुटि आई।', 'Something went wrong.')),
            backgroundColor: ThemeConfig.error,
          ),
        );
      }
    } finally {
      if (mounted && _sameAccount) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  // --- Step Screen Layouts ---

  // STEP 0: Main Compose Screen
  String _authorName(UserModel? user) {
    final name = user?.fullName.trim() ?? '';
    return name.isEmpty ? _t(context, 'आप', 'You') : name;
  }

  String _authorRole(UserModel? user) => user?.role == 'admin'
      ? _t(context, 'एडमिन', 'Admin')
      : _t(context, 'सदस्य', 'Member');

  Widget _buildMainFormScreen(UserModel? user, bool isAdmin) {
    final locationName = _locationController.text.trim();
    return Scaffold(
      backgroundColor: ThemeConfig.background,
      appBar: AppBar(
        toolbarHeight: _editorToolbarHeight(context),
        title: _editorTitle(
          widget.postToEdit == null
              ? _t(context, 'पोस्ट बनाएं', 'Create Post')
              : _t(context, 'पोस्ट संपादित करें', 'Edit Post'),
          style: const TextStyle(
            color: ThemeConfig.textPrimary,
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          tooltip: _t(context, 'वापस', 'Back'),
          icon: const Icon(Icons.arrow_back, color: ThemeConfig.textPrimary),
          onPressed: _exitEditor,
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: ElevatedButton(
              onPressed: () {
                if (!_checkPhotoCaption() || !_checkVideo()) return;
                if (!_checkPollOptions()) return;
                if (!_checkPublishContent(_effectiveText)) return;
                setState(() => _currentStep = 4); // Go to Preview Screen!
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: ThemeConfig.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 16),
              ),
              child: Text(
                _t(context, 'अगला (Preview)', 'Preview'),
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
              ),
            ),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Profile row
              Row(
                children: [
                  PostAuthorAvatar(user?.profilePhotoUrl),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          _authorName(user),
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.orange.shade100,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            _authorRole(user),
                            style: TextStyle(
                              fontSize: 10,
                              color: Colors.orange.shade800,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.public, size: 14),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(_t(context, 'सार्वजनिक', 'Public')),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              const Divider(height: 1, color: ThemeConfig.divider),
              const SizedBox(height: 14),

              Text(
                _t(context, 'आप क्या साझा करना चाहते हैं?', 'What would you like to share?'),
                style: const TextStyle(
                  fontSize: 13,
                  color: Colors.grey,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),

              if (widget.postToEdit == null) ...[
                // Dynamic Tab Selector Row
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _buildTypeTab('text', Icons.article_outlined, _t(context, 'समाचार', 'News')),
                      _buildTypeTab(
                        'achievement',
                        Icons.campaign_outlined,
                        _t(context, 'घोषणा', 'Announcement'),
                      ),
                      _buildTypeTab(
                        'event',
                        Icons.calendar_month_outlined,
                        _t(context, 'कार्यक्रम', 'Event'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
              ],
              // Title Field
              Container(
                decoration: BoxDecoration(
                  color: Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.grey.shade200),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 4,
                ),
                child: TextField(
                  controller: _titleController,
                  minLines: 1,
                  maxLines: 6,
                  keyboardType: TextInputType.text,
                  textInputAction: TextInputAction.done,
                  inputFormatters: [FilteringTextInputFormatter.singleLineFormatter],
                  maxLength: PostModel.titleLimit,
                  onChanged: (val) => _saveLocalDraft(),
                  decoration: InputDecoration(
                    hintMaxLines: 6,
                    hintText: _t(context, 'शीर्षक (वैकल्पिक)', 'Title (optional)'),
                    hintStyle: TextStyle(color: ThemeConfig.textHint),
                    border: InputBorder.none,
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Description Field
              Container(
                decoration: BoxDecoration(
                  color: Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.grey.shade200),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextFormField(
                      focusNode: _contentFocus,
                      controller: _contentController,
                      minLines: 5,
                      maxLines: 10,
                      maxLength: _contentLimit,
                      onChanged: (val) => _saveLocalDraft(),
                      decoration: InputDecoration(
                        hintText: _t(context, 'विवरण लिखें... (bold, list, link support)', 'Write a description... (bold, lists, links)'),
                        border: InputBorder.none,
                        hintStyle: TextStyle(color: ThemeConfig.textHint),
                      ),
                    ),
                    const Divider(height: 1),
                    // Formatting Toolbar
                    Padding(
                      padding: const EdgeInsets.only(top: 8.0),
                      child: Wrap(
                        children: [
                          IconButton(
                            tooltip: _t(context, 'बोल्ड', 'Bold'),
                            icon: const Icon(
                              Icons.format_bold,
                              size: 20,
                              color: ThemeConfig.textSecondary,
                            ),
                            onPressed: () => _insertFormat('**', '**'),
                          ),
                          IconButton(
                            tooltip: _t(context, 'इटैलिक', 'Italic'),
                            icon: const Icon(
                              Icons.format_italic,
                              size: 20,
                              color: ThemeConfig.textSecondary,
                            ),
                            onPressed: () => _insertFormat('*', '*'),
                          ),
                          IconButton(
                            tooltip: _t(context, 'बुलेट सूची', 'Bulleted list'),
                            icon: const Icon(
                              Icons.format_list_bulleted,
                              size: 20,
                              color: ThemeConfig.textSecondary,
                            ),
                            onPressed: () => _applyFormat(insertEditorBullets),
                          ),
                          IconButton(
                            tooltip: _t(context, 'लिंक जोड़ें', 'Insert link'),
                            icon: const Icon(
                              Icons.link,
                              size: 20,
                              color: ThemeConfig.textSecondary,
                            ),
                            onPressed: _insertLink,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Media Picker Section Title
              Text(
                _t(context, 'मीडिया (एक चुनें)', 'Media (choose one)'),
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                  color: ThemeConfig.textSecondary,
                ),
              ),
              const SizedBox(height: 8),

              if (_hasDetachedCaption) ...[
                Text(_captionReminder),
                SelectableText(_photoDescController.text),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: _isPickingImage ? null : _discardCaption,
                    child: Text(_t(context, 'कैप्शन हटाएँ', 'Discard caption')),
                  ),
                ),
              ],

              // Media Row Boxes
              Row(
                children: [
                  _buildMediaBox(
                    _t(context, 'फोटो', 'Photo'),
                    Icons.photo_outlined,
                    Colors.orange,
                    _pickImage,
                    _hasImage,
                  ),
                  const SizedBox(width: 12),
                  _buildMediaBox(
                    'YouTube',
                    Icons.play_circle_fill_outlined,
                    Colors.red,
                    _openYoutubeComposer,
                    _hasYoutube,
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Other Options Pills
              Text(
                _t(context, 'अन्य विकल्प', 'More options'),
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                  color: ThemeConfig.textSecondary,
                ),
              ),
              const SizedBox(height: 8),

              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _buildOtherOptionButton(
                    locationName.isEmpty
                        ? _t(context, 'स्थान जोड़ें', 'Add location')
                        : _t(context, 'स्थान बदलें', 'Edit location'),
                    Icons.location_on_outlined,
                    Colors.blue,
                    _showLocationDialog,
                  ),
                  if (widget.postToEdit == null)
                    _buildOtherOptionButton(
                      _selectedPostType == 'poll'
                          ? _editPollLabel(context)
                          : _t(context, 'पोल जोड़ें', 'Add poll'),
                      Icons.poll_outlined,
                      Colors.orange,
                      () {
                        setState(() {
                          _selectedPostType = 'poll';
                          _currentStep = 3;
                        });
                        _saveLocalDraft();
                      },
                    ),
                  _buildOtherOptionButton(
                    _selectedFeeling == null
                        ? _t(context, 'भावना', 'Feeling')
                        : _t(context, _selectedFeeling!, _feelings[_selectedFeeling] ?? _selectedFeeling!),
                    Icons.sentiment_satisfied_alt,
                    Colors.green,
                    _showFeelingsDialog,
                  ),
                ],
              ),

              if (locationName.isNotEmpty)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.location_on_outlined, color: Colors.blue),
                  title: Text(locationName),
                  onTap: _showLocationDialog,
                ),
              // Render Poll Preview if selected type is poll
              if (_selectedPostType == 'poll') ...[
                const SizedBox(height: 16),
                Text(
                  _t(context, 'पोल पूर्वावलोकन (Poll Preview)', 'Poll preview'),
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                    color: ThemeConfig.textSecondary,
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.grey.shade200),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (widget.postToEdit != null)
                        Text(_t(context, 'पोल के विकल्प बदले नहीं जा सकते।', 'Poll options cannot be changed.'))
                      else if (_pollQuestionController.text.trim().isNotEmpty)
                        Text(
                          _pollQuestionController.text.trim(),
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                            color: ThemeConfig.textPrimary,
                          ),
                        ),
                      const SizedBox(height: 12),
                      ..._pollOptions.map((option) {
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8.0),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            decoration: BoxDecoration(
                              color: Colors.grey.shade50,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: Colors.grey.shade200),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.radio_button_unchecked, size: 16, color: Colors.grey),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    option,
                                    style: const TextStyle(fontSize: 13, color: ThemeConfig.textPrimary),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }).toList(),
                      const SizedBox(height: 4),
                      if (widget.postToEdit == null) ...[
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton.icon(
                            onPressed: () {
                              setState(() => _currentStep = 3);
                            },
                            icon: const Icon(Icons.edit, size: 14),
                            label: Text(_editPollLabel(context), style: const TextStyle(fontSize: 12)),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],

              const SizedBox(height: 16),

              // Pin toggle if Admin
              if (isAdmin) ...[
                Container(
                  decoration: BoxDecoration(
                    color: Colors.transparent,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.grey.shade200),
                  ),
                  child: SwitchListTile(
                    title: Text(
                      _t(context, 'पोस्ट पिन करें (Pin Post)', 'Pin post'),
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                    subtitle: Text(
                      _t(context, 'यह पोस्ट हमेशा सबसे ऊपर रहेगी', 'Keep this post at the top'),
                      style: const TextStyle(fontSize: 12),
                    ),
                    value: _isPinned,
                    onChanged: (val) {
                      setState(() {
                        _isPinned = val;
                      });
                      _saveLocalDraft();
                    },
                    activeColor: ThemeConfig.primary,
                  ),
                ),
                const SizedBox(height: 16),
              ],

              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _isPickingImage || _isSubmitting ? null : _saveDraft,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: ThemeConfig.primary,
                        side: const BorderSide(color: ThemeConfig.primary),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: Text(widget.postToEdit?.isDraft == false
                          ? _moveToDraftsLabel(context)
                          : _t(context, 'ड्राफ्ट सहेजें (Save Draft)', 'Save draft')),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _postPhoto({double? height, bool thumbnail = false}) {
    Widget unavailable() {
      final label = _t(context, 'फ़ोटो नहीं दिख सकी', 'Photo unavailable');
      return Container(
        alignment: Alignment.center,
        width: double.infinity,
        height: thumbnail ? null : height ?? 120,
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        child: thumbnail
            ? Icon(Icons.broken_image_outlined, semanticLabel: label)
            : Text(label, textAlign: TextAlign.center),
      );
    }

    final url = validatedPhotoUrl(_existingImageUrl);
    final ImageProvider? photo = _selectedImage != null
        ? FileImage(_selectedImage!)
        : url == null
            ? null
            : NetworkImage(url);
    return ClipRRect(
      borderRadius: BorderRadius.circular(thumbnail ? 6 : 12),
      child: photo == null
          ? unavailable()
          : Image(
              image: photo,
              width: double.infinity,
              height: height,
              fit: thumbnail ? BoxFit.cover : BoxFit.contain,
              errorBuilder: (_, error, stackTrace) => unavailable(),
            ),
    );
  }

  // STEP 1: Photo config screen
  Widget _buildPhotoConfigScreen() {
    return Scaffold(
      backgroundColor: ThemeConfig.background,
      appBar: AppBar(
        toolbarHeight: _editorToolbarHeight(context),
        title: _editorTitle(
          _t(context, 'फ़ोटो का विवरण', 'Photo details'),
          style: TextStyle(
            color: ThemeConfig.textPrimary,
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          tooltip: _t(context, 'वापस', 'Back'),
          icon: const Icon(Icons.arrow_back, color: ThemeConfig.textPrimary),
          onPressed: () => setState(() => _currentStep = 0),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: ElevatedButton(
              onPressed: () => setState(() => _currentStep = 0),
              style: ElevatedButton.styleFrom(
                backgroundColor: ThemeConfig.primary,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
              ),
              child: Text(
                _t(context, 'हो गया', 'Done'),
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_hasImage)
              Stack(
                children: [
                  _postPhoto(height: 260),
                  Positioned(
                    top: 12,
                    right: 12,
                    child: CircleAvatar(
                      backgroundColor: Colors.black.withOpacity(0.6),
                      child: IconButton(
                        tooltip: _t(context, 'फ़ोटो हटाएँ', 'Remove photo'),
                        icon: const Icon(Icons.close, color: Colors.white),
                        onPressed: _removeImage,
                      ),
                    ),
                  ),
                ],
              ),
            const SizedBox(height: 12),

            if (_hasImage) ...[
              Text(_t(
                context,
                'पूरी फोटो अपलोड होगी। काटने के लिए पहले गैलरी में फोटो एडिट करें।',
                'The full photo will be uploaded. To crop it, edit it in your gallery first.',
              )),
              const SizedBox(height: 12),
            ],

            // Mock thumbnails
            Row(
              children: [
                if (_hasImage)
                  Container(
                    width: 60,
                    height: 60,
                    decoration: BoxDecoration(
                      border: Border.all(color: ThemeConfig.primary, width: 2),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: _postPhoto(thumbnail: true),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              _t(context, 'केवल एक फोटो या वीडियो चुन सकते हैं   1/1', 'Choose only one photo or video   1/1'),
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
            const SizedBox(height: 12),

            // Photo description field
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.grey.shade200),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: TextField(
                controller: _photoDescController,
                minLines: 1,
                maxLines: 6,
                keyboardType: TextInputType.text,
                textInputAction: TextInputAction.done,
                inputFormatters: [FilteringTextInputFormatter.singleLineFormatter],
                maxLength: 200,
                onChanged: (val) => _saveLocalDraft(),
                decoration: InputDecoration(
                  hintMaxLines: 6,
                  hintText: _t(context, 'फोटो विवरण (वैकल्पिक)', 'Photo description (optional)'),
                  border: InputBorder.none,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // STEP 2: YouTube configure screen
  Widget _buildYoutubeConfigScreen() {
    final linkError = _youtubeLinkError;
    return Scaffold(
      backgroundColor: ThemeConfig.background,
      appBar: AppBar(
        toolbarHeight: _editorToolbarHeight(context),
        title: _editorTitle(
          _hasYoutube
              ? _t(context, 'YouTube लिंक बदलें', 'Edit YouTube link')
              : _t(context, 'YouTube लिंक जोड़ें', 'Add YouTube link'),
          style: TextStyle(
            color: ThemeConfig.textPrimary,
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          tooltip: _t(context, 'वापस', 'Back'),
          icon: const Icon(Icons.arrow_back, color: ThemeConfig.textPrimary),
          onPressed: () => setState(() => _currentStep = 0),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: ElevatedButton(
              onPressed: () {
                if (_checkVideo()) setState(() => _currentStep = 0);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: ThemeConfig.primary,
              ),
              child: Text(
                _t(context, 'हो गया', 'Done'),
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'YouTube URL',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _youtubeController,
              minLines: 1,
              maxLines: 6,
              textInputAction: TextInputAction.done,
              inputFormatters: [FilteringTextInputFormatter.singleLineFormatter],
              keyboardType: TextInputType.url,
              autocorrect: false,
              smartQuotesType: SmartQuotesType.disabled,
              smartDashesType: SmartDashesType.disabled,
              onChanged: _onYoutubeChanged,
              decoration: InputDecoration(
                errorText: linkError,
                errorMaxLines: 12,
                hintMaxLines: 6,
                hintText: 'https://youtu.be/9abcXYZ1234',
                border: const OutlineInputBorder(),
                suffixIcon: _youtubeController.text.isNotEmpty
                    ? IconButton(
                        tooltip: _t(context, 'YouTube लिंक साफ़ करें', 'Clear YouTube link'),
                        icon: const Icon(Icons.clear),
                        onPressed: _clearYoutubeLink,
                      )
                    : null,
              ),
            ),
            const SizedBox(height: 16),

            if (_hasYoutube && linkError == null) ...[
              InlineYoutubePlayer(
                videoUrl: _youtubeController.text.trim(),
                borderRadius: BorderRadius.circular(12),
              ),
              const SizedBox(height: 12),
            ],

            TextField(
              controller: _ytTitleController,
              minLines: 1,
              maxLines: 6,
              keyboardType: TextInputType.text,
              textInputAction: TextInputAction.done,
              inputFormatters: [FilteringTextInputFormatter.singleLineFormatter],
              onChanged: (val) => _saveLocalDraft(),
              decoration: InputDecoration(
                labelText: _t(context, 'वीडियो शीर्षक', 'Video title'),
                helperText: _t(context, 'वैकल्पिक', 'Optional'),
                helperMaxLines: 4,
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _ytDescController,
              maxLines: 3,
              maxLength: 500,
              onChanged: (val) => _saveLocalDraft(),
              decoration: InputDecoration(
                labelText: _t(context, 'वीडियो विवरण', 'Video description'),
                helperText: _t(context, 'वैकल्पिक', 'Optional'),
                helperMaxLines: 4,
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<bool> _confirmRemoval(String title, String value) async {
    return await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(title),
        content: Text(value),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(_t(context, 'रद्द करें', 'Cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(_t(context, 'हटाएँ', 'Remove')),
          ),
        ],
      ),
    ) ?? false;
  }

  Future<void> _clearYoutubeLink() async {
    final link = _youtubeController.text;
    if (link.trim().isNotEmpty) {
      final confirmed = await _confirmRemoval(
        _t(context, 'YouTube लिंक हटाएँ?', 'Remove YouTube link?'),
        link,
      );
      if (!mounted || !confirmed || _youtubeController.text != link) return;
    }
    _youtubeController.clear();
    _onYoutubeChanged('');
  }

  // STEP 3: Poll Configure Screen
  Future<void> _removePollOption(TextEditingController option) async {
    if (option.text.trim().isNotEmpty) {
      final confirmed = await _confirmRemoval(
        _t(context, 'यह विकल्प हटाएँ?', 'Remove this option?'),
        option.text,
      );
      if (!mounted || !confirmed) return;
    }

    if (_pollOptionControllers.length <= 2) return;
    if (!_pollOptionControllers.contains(option)) return;
    setState(() {
      _pollOptionControllers.remove(option);
    });
    _disposeAfterFrame(option);
    _saveLocalDraft();
  }

  String _editPollLabel(BuildContext context) =>
      _t(context, 'पोल बदलें', 'Edit poll');

  Widget _buildPollConfigScreen() {
    return Scaffold(
      backgroundColor: ThemeConfig.background,
      appBar: AppBar(
        toolbarHeight: _editorToolbarHeight(context),
        title: _editorTitle(
          _t(context, 'पोल का विवरण', 'Poll details'),
          style: TextStyle(
            color: ThemeConfig.textPrimary,
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          tooltip: _t(context, 'वापस', 'Back'),
          icon: const Icon(Icons.arrow_back, color: ThemeConfig.textPrimary),
          onPressed: () => setState(() => _currentStep = 0),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: ElevatedButton(
              onPressed: () {
                if (_checkPollOptions()) setState(() => _currentStep = 0);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: ThemeConfig.primary,
              ),
              child: Text(
                _t(context, 'हो गया', 'Done'),
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _t(context, 'पोल प्रश्न', 'Poll question'),
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _pollQuestionController,
              minLines: 1,
              maxLines: 6,
              keyboardType: TextInputType.text,
              textInputAction: TextInputAction.done,
              inputFormatters: [FilteringTextInputFormatter.singleLineFormatter],
              maxLength: 200,
              onChanged: (val) => _saveLocalDraft(),
              decoration: InputDecoration(
                hintMaxLines: 6,
                hintText: _t(context, 'आप समाज भवन निर्माण के लिए क्या समर्थन देंगे?', 'How would you support building a community hall?'),
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),

            Text(
              _t(context, 'पोल विकल्प (अधिकतम 6)', 'Poll options (up to 6)'),
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            ...List.generate(_pollOptionControllers.length, (idx) {
              return Padding(
                key: ObjectKey(_pollOptionControllers[idx]),
                padding: const EdgeInsets.only(bottom: 8.0),
                child: Row(
                  children: [
                    const Icon(
                      Icons.radio_button_unchecked,
                      color: Colors.grey,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _pollOptionControllers[idx],
                        minLines: 1,
                        maxLines: 6,
                        keyboardType: TextInputType.text,
                        textInputAction: TextInputAction.done,
                        inputFormatters: [FilteringTextInputFormatter.singleLineFormatter],
                        onChanged: (val) => _saveLocalDraft(),
                        decoration: InputDecoration(
                          hintMaxLines: 6,
                          hintText: _t(context, 'विकल्प ${idx + 1}', 'Option ${idx + 1}'),
                          border: const OutlineInputBorder(),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                        ),
                      ),
                    ),
                    if (_pollOptionControllers.length > 2)
                      IconButton(
                        tooltip: _t(context, 'विकल्प ${idx + 1} हटाएँ', 'Remove option ${idx + 1}'),
                        icon: const Icon(
                          Icons.remove_circle,
                          color: Colors.red,
                        ),
                        onPressed: () => _removePollOption(_pollOptionControllers[idx]),
                      ),
                  ],
                ),
              );
            }),
            if (_pollOptionControllers.length < 6)
              TextButton.icon(
                onPressed: () => setState(() {
                  _pollOptionControllers.add(TextEditingController());
                  _saveLocalDraft();
                }),
                icon: const Icon(Icons.add),
                label: Text(_t(context, 'विकल्प जोड़ें', 'Add option')),
              ),
            const SizedBox(height: 12),

            Text(
              _t(
                context,
                'हर व्यक्ति एक विकल्प चुन सकता है। पोल अपने आप बंद नहीं होता।',
                'Each voter can select one option. The poll stays open indefinitely.',
              ),
            ),
          ],
        ),
      ),
    );
  }

  // STEP 4: Post Preview Screen
  Widget _buildPreviewScreen(UserModel? user) {
    final title = _titleController.text.trim();
    final content = _postBody;
    final locationName = _locationController.text.trim();
    final isPoll = _selectedPostType == 'poll';
    final previewBody = isPoll
        ? _pollText(title, _pollQuestionController.text.trim(), content)
        : content;
    final pollOptions = _pollOptions;
    final previewPinned = _canPin(user)
        ? _isPinned
        : widget.postToEdit?.isPinned ?? false;
    final isEnglish = Localizations.localeOf(context).languageCode == 'en';

    return Scaffold(
      backgroundColor: ThemeConfig.background,
      appBar: AppBar(
        toolbarHeight: _editorToolbarHeight(context),
        title: _editorTitle(
          isEnglish ? 'Post preview' : 'पोस्ट का पूर्वावलोकन',
          style: TextStyle(
            color: ThemeConfig.textPrimary,
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          tooltip: _t(context, 'वापस', 'Back'),
          icon: const Icon(Icons.arrow_back, color: ThemeConfig.textPrimary),
          onPressed: () => setState(() => _currentStep = 0),
        ),
        actions: [
          TextButton(
            onPressed: () => setState(() => _currentStep = 0),
            child: Text(
              isEnglish ? 'Edit' : 'संपादित करें',
              style: const TextStyle(
                color: Colors.orange,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Card(
              color: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: Colors.grey.shade200),
              ),
              elevation: 0,
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (previewPinned) ...[
                      Row(
                        children: [
                          const Icon(Icons.push_pin, size: 16, color: ThemeConfig.primary),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(_t(context, 'पिन की गई पोस्ट', 'Pinned post')),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                    ],
                    // Profile info
                    Row(
                      children: [
                        PostAuthorAvatar(user?.profilePhotoUrl),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Wrap(
                                spacing: 8,
                                runSpacing: 4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(
                                    _authorName(user),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.orange.shade50,
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      _authorRole(user),
                                      style: TextStyle(
                                        fontSize: 10,
                                        color: Colors.orange.shade800,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              Text(
                                '${_t(context, 'सार्वजनिक', 'Public')} • ${isEnglish ? 'just now' : 'अभी कुछ सेकंड पहले'}',
                                style: const TextStyle(
                                  color: Colors.grey,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    if (!isPoll && title.isNotEmpty) ...[
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],

                    if (previewBody.isNotEmpty) ...[
                      PostContentView(
                        text: previewBody,
                        style: const TextStyle(
                          fontSize: 14,
                          color: ThemeConfig.textPrimary,
                          height: 1.45,
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],

                    // Media photo
                    if (_hasImage) ...[
                      _postPhoto(),
                      const SizedBox(height: 12),
                    ],

                    if (_youtubeController.text.trim().isNotEmpty) ...[
                      InlineYoutubePlayer(
                        videoUrl: _youtubeController.text.trim(),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      const SizedBox(height: 12),
                    ],

                    // Poll choices layout
                    if (isPoll) ...[
                      const Divider(height: 24, color: ThemeConfig.divider),
                      Text(
                        _t(context, 'आपकी क्या राय है?', 'What do you think?'),
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 8),
                      ...pollOptions.map(
                        (option) => Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.grey.shade50,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: Colors.grey.shade200),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.radio_button_unchecked,
                                size: 16,
                                color: ThemeConfig.primary,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  option,
                                  style: const TextStyle(fontSize: 13),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                    ],

                    if (locationName.isNotEmpty) ...[
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.location_on,
                            color: Colors.orange.shade700,
                            size: 16,
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  locationName,
                                  style: TextStyle(
                                    color: Colors.orange.shade700,
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                    ],

                    const Divider(),

                    // Action buttons
                    SizedBox(
                      width: double.infinity,
                      child: Wrap(
                        alignment: WrapAlignment.spaceEvenly,
                        children: [
                          TextButton.icon(
                            onPressed: null,
                            icon: const Icon(Icons.thumb_up_outlined),
                            label: Text(_t(context, 'लाइक', 'Like')),
                          ),
                          TextButton.icon(
                            onPressed: null,
                            icon: const Icon(Icons.chat_bubble_outline),
                            label: Text(_t(context, 'टिप्पणी', 'Comment')),
                          ),
                          TextButton.icon(
                            onPressed: null,
                            icon: const Icon(Icons.share_outlined),
                            label: Text(_t(context, 'शेयर', 'Share')),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: _isSubmitting || _isPickingImage
                  ? null
                  : () => _submitPost(isDraft: false),
              style: ElevatedButton.styleFrom(
                backgroundColor: ThemeConfig.primary,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: Text(
                widget.postToEdit?.isDraft == false
                    ? _t(context, 'बदलाव सहेजें', 'Save changes')
                    : _t(context, 'प्रकाशित करें (Publish)', 'Publish'),
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMediaBox(
    String label,
    IconData icon,
    Color iconColor,
    VoidCallback onTap,
    bool isActive,
  ) {
    return Expanded(
      child: OutlinedButton(
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(vertical: 16),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          side: BorderSide(
            color: isActive ? ThemeConfig.primary : Colors.grey.shade200,
            width: isActive ? 1.5 : 1,
          ),
        ),
        child: Column(
          children: [
            Icon(icon, color: iconColor, size: 28),
            const SizedBox(height: 8),
            Text(
              label,
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 12,
                color: ThemeConfig.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOtherOptionButton(
    String label,
    IconData icon,
    Color iconColor,
    VoidCallback onTap,
  ) {
    return OutlinedButton.icon(
      onPressed: onTap,
      icon: Icon(icon, color: iconColor, size: 18),
      label: Text(
        label,
        style: const TextStyle(color: ThemeConfig.textPrimary, fontSize: 12),
      ),
      style: OutlinedButton.styleFrom(
        backgroundColor: Colors.transparent,
        side: BorderSide(color: Colors.grey.shade300),
        padding: const EdgeInsets.all(12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    );
  }

  Future<void> _selectPostType(String type) async {
    if (_selectedPostType == 'poll' && type != 'poll') {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          scrollable: true,
          title: Text(_t(ctx, 'पोस्ट से पोल हटाएँ?', 'Remove poll from post?')),
          content: Text(_t(
            ctx,
            'ड्राफ्ट सहेजने या पोस्ट प्रकाशित करने पर पोल का सवाल और विकल्प शामिल नहीं होंगे। इससे पहले आप “पोल जोड़ें” से पोल वापस ला सकते हैं।',
            'Saving a draft or publishing will leave out the poll question and options. Before then, you can restore them with “Add poll”.',
          )),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(_t(ctx, 'पोल रखें', 'Keep poll')),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(_t(ctx, 'पोल हटाएँ', 'Remove poll')),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }
    setState(() {
      _selectedPostType = type;
      if (type == 'poll') _currentStep = 3;
    });
    await _saveLocalDraft();
  }

  Widget _buildTypeTab(String type, IconData icon, String label) {
    final isSelected = _selectedPostType == type;
    final color = isSelected ? Colors.white : Colors.grey.shade700;
    final bg = isSelected ? ThemeConfig.primary : Colors.transparent;
    final border = isSelected ? ThemeConfig.primary : Colors.grey.shade300;

    return Semantics(
      selected: isSelected,
      child: Padding(
        padding: const EdgeInsets.only(right: 8),
        child: OutlinedButton(
          onPressed: () => _selectPostType(type),
          style: OutlinedButton.styleFrom(
            foregroundColor: color,
            backgroundColor: bg,
            minimumSize: const Size(48, 48),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            side: BorderSide(color: border),
          ),
          child: Row(
            children: [
              Icon(icon, size: 16, color: color),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  color: color,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = Provider.of<AuthProvider>(context);
    final user = authProvider.currentUserModel;
    final isAdmin = _canPin(user);
    final canCreate = _isMemberOrAdmin(user);

    if (!canCreate && widget.postToEdit == null) {
      return Scaffold(
        backgroundColor: ThemeConfig.background,
        appBar: AppBar(
          toolbarHeight: _editorToolbarHeight(context),
          title: _editorTitle(
            _t(context, 'पोस्ट बनाएं', 'Create Post'),
            style: const TextStyle(
              color: ThemeConfig.textPrimary,
              fontWeight: FontWeight.bold,
            ),
          ),
          backgroundColor: Colors.transparent,
          elevation: 0,
        ),
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.lock_outline, size: 48, color: ThemeConfig.primary),
                const SizedBox(height: 16),
                Text(
                  _t(
                    context,
                    'पोस्ट बनाने के लिए सदस्य या एडमिन होना जरूरी है।',
                    'Only members or admins can create posts.',
                  ),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 16, color: ThemeConfig.textPrimary),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (_loadingDraft) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_draftLoadFailed) {
      return Scaffold(
        appBar: AppBar(
          toolbarHeight: _editorToolbarHeight(context),
          title: _editorTitle(_t(context, 'पोस्ट बनाएं', 'Create Post')),
        ),
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(_t(context, 'ड्राफ़्ट नहीं खुला।', 'Could not load draft.')),
                const SizedBox(height: 12),
                ElevatedButton.icon(
                  onPressed: _retryDraftLoad,
                  icon: const Icon(Icons.refresh),
                  label: Text(_t(context, 'फिर से कोशिश करें', 'Retry')),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (_isSubmitting || _isUploadingImage) {
      return PopScope(
        canPop: false,
        child: Scaffold(
          body: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const CircularProgressIndicator(color: ThemeConfig.primary),
                  const SizedBox(height: 16),
                  Text(
                    _isUploadingImage
                        ? _t(context, 'फोटो अपलोड हो रही है...', 'Uploading photo...')
                        : _t(context, 'सहेजा जा रहा है, कृपया प्रतीक्षा करें...', 'Saving, please wait...'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: ThemeConfig.textSecondary),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return PopScope<Object?>(
      canPop: _currentStep == 0 && _pendingDraft == null && !_needsExitConfirmation,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        if (_currentStep == 0) {
          _exitEditor();
        } else {
          setState(() => _currentStep = 0);
        }
      },
      child: Column(
        children: [
          Expanded(child: _buildBody(user, isAdmin)),
          if (_draftSaveFailed)
            Material(
              color: Theme.of(context).colorScheme.errorContainer,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * 0.4,
                ),
                child: SingleChildScrollView(
                  child: SafeArea(
                    top: false,
                    minimum: const EdgeInsets.all(12),
                    child: OverflowBar(
                      spacing: 12,
                      overflowAlignment: OverflowBarAlignment.end,
                      children: [
                        Text(
                          _t(context, 'ड्राफ़्ट सेव नहीं हुआ। बाहर जाने से पहले अपना टेक्स्ट कॉपी करें।',
                              'Draft not saved. Copy your text before leaving.'),
                          style: TextStyle(color: Theme.of(context).colorScheme.onErrorContainer),
                        ),
                        TextButton(
                          onPressed: _pendingDraft != null
                              ? null
                              : () {
                                  if (_pendingDraft == null) _saveLocalDraft();
                                },
                          child: Text(_t(context, 'पुनः प्रयास', 'Retry')),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildBody(UserModel? user, bool isAdmin) {
    switch (_currentStep) {
      case 1:
        return _buildPhotoConfigScreen();
      case 2:
        return _buildYoutubeConfigScreen();
      case 3:
        return _buildPollConfigScreen();
      case 4:
        return _buildPreviewScreen(user);
      default:
        return _buildMainFormScreen(user, isAdmin);
    }
  }
}
