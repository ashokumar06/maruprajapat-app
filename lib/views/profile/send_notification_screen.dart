import 'package:flutter/material.dart';
import '../../config/theme_config.dart';
import '../../services/api_client.dart';
import '../../services/api_error.dart';
import '../forms/form_validation.dart';

class SendNotificationScreen extends StatefulWidget {
  const SendNotificationScreen({super.key});

  @override
  State<SendNotificationScreen> createState() => _SendNotificationScreenState();
}

class _SendNotificationScreenState extends State<SendNotificationScreen> {
  static const _titleLimit = 200;
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _bodyController = TextEditingController();
  bool _isSending = false;

  @override
  void dispose() {
    _titleController.dispose();
    _bodyController.dispose();
    super.dispose();
  }

  Future<void> _onPop(bool didPop, Object? result) async {
    if (didPop || _isSending) return;
    final isEnglish = Localizations.localeOf(context).languageCode == 'en';
    final discard = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(isEnglish ? 'Discard draft?' : 'ड्राफ़्ट छोड़ें?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: Text(isEnglish ? 'Keep editing' : 'संपादन जारी रखें'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(isEnglish ? 'Discard' : 'छोड़ें'),
          ),
        ],
      ),
    );
    if (mounted && discard == true) Navigator.pop(context, result);
  }

  Future<void> _send() async {
    if (_isSending || !validateAndRevealError(_formKey.currentState!)) return;
    final isEnglish = Localizations.localeOf(context).languageCode == 'en';
    final title = _titleController.text.trim();
    final body = _bodyController.text.trim();
    setState(() => _isSending = true);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        void close(bool result) {
          if (ModalRoute.of(dialogContext)?.isCurrent == true) {
            Navigator.pop(dialogContext, result);
          }
        }

        return AlertDialog(
          scrollable: true,
          title: Text(
            isEnglish
                ? 'Send notification to all users?'
                : 'सभी उपयोगकर्ताओं को सूचना भेजें?',
          ),
          content: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(dialogContext).textTheme.titleMedium),
              const SizedBox(height: 8),
              Text(body),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => close(false),
              child: Text(isEnglish ? 'Go back' : 'वापस जाएँ'),
            ),
            FilledButton(
              onPressed: () => close(true),
              child: Text(isEnglish ? 'Send to all' : 'सभी को भेजें'),
            ),
          ],
        );
      },
    );
    if (!mounted) return;
    if (confirmed != true) {
      setState(() => _isSending = false);
      return;
    }

    final messenger = ScaffoldMessenger.of(context);
    try {
      await ApiClient().dio.post(
        '/api/v1/notifications/send',
        data: {'title': title, 'body': body, 'topic': 'all_users'},
      );
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(isEnglish ? 'Notification sent' : 'सूचना भेज दी गई'),
        ),
      );
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text(apiErrorMessage(context, e))),
      );
      setState(() => _isSending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEnglish = Localizations.localeOf(context).languageCode == 'en';
    final scaffold = Scaffold(
      backgroundColor: ThemeConfig.background,
      appBar: AppBar(
        automaticallyImplyLeading: !_isSending,
        title: Text(
          isEnglish ? 'Send notification' : 'सूचना भेजें',
          style: const TextStyle(color: ThemeConfig.textPrimary),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: Form(
        key: _formKey,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                controller: _titleController,
                enabled: !_isSending,
                decoration: InputDecoration(
                  labelText: isEnglish ? 'Title' : 'शीर्षक',
                ),
                buildCounter:
                    (
                      context, {
                      required currentLength,
                      required isFocused,
                      maxLength,
                    }) {
                      final length = _titleController.text.trim().runes.length;
                      return Text('$length/$_titleLimit');
                    },
                validator: (value) {
                  final title = value?.trim() ?? '';
                  if (title.isEmpty) {
                    return isEnglish ? 'Title is required' : 'शीर्षक आवश्यक है';
                  }
                  if (title.runes.length > _titleLimit) {
                    return isEnglish
                        ? 'Title cannot exceed $_titleLimit characters'
                        : 'शीर्षक अधिकतम $_titleLimit अक्षरों का हो सकता है';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _bodyController,
                enabled: !_isSending,
                minLines: 3,
                maxLines: 6,
                decoration: InputDecoration(
                  labelText: isEnglish ? 'Message' : 'संदेश',
                ),
                validator: (v) => (v == null || v.trim().isEmpty)
                    ? isEnglish
                          ? 'Message is required'
                          : 'संदेश आवश्यक है'
                    : null,
              ),
              const SizedBox(height: 24),
              ElevatedButton(
                onPressed: _isSending ? null : _send,
                child: _isSending
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(
                        isEnglish
                            ? 'Review notification'
                            : 'सूचना की समीक्षा करें',
                      ),
              ),
            ],
          ),
        ),
      ),
    );
    return ListenableBuilder(
      listenable: Listenable.merge([_titleController, _bodyController]),
      child: scaffold,
      builder: (context, child) => PopScope<Object?>(
        canPop: !_isSending &&
            _titleController.text.trim().isEmpty &&
            _bodyController.text.trim().isEmpty,
        onPopInvokedWithResult: _onPop,
        child: child!,
      ),
    );
  }
}
