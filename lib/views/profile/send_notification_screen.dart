import 'package:flutter/material.dart';
import '../../config/theme_config.dart';
import '../../services/api_client.dart';
import '../../services/api_error.dart';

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

  Future<void> _send() async {
    if (_isSending || !_formKey.currentState!.validate()) return;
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
          title: const Text('सभी उपयोगकर्ताओं को सूचना भेजें?'),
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
              child: const Text('वापस जाएँ'),
            ),
            FilledButton(
              onPressed: () => close(true),
              child: const Text('सभी को भेजें'),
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
      await ApiClient().dio.post('/api/v1/notifications/send', data: {
        'title': title,
        'body': body,
        'topic': 'all_users',
      });
      if (!mounted) return;
      messenger.showSnackBar(const SnackBar(content: Text('सूचना भेज दी गई')));
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(content: Text(apiErrorMessage(context, e))));
      setState(() => _isSending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scaffold = Scaffold(
      backgroundColor: ThemeConfig.background,
      appBar: AppBar(
        automaticallyImplyLeading: !_isSending,
        title: const Text('सूचना भेजें', style: TextStyle(color: ThemeConfig.textPrimary)),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              controller: _titleController,
              enabled: !_isSending,
              decoration: const InputDecoration(labelText: 'शीर्षक'),
              buildCounter: (context, {required currentLength, required isFocused, maxLength}) {
                final length = _titleController.text.trim().runes.length;
                return Text('$length/$_titleLimit');
              },
              validator: (value) {
                final title = value?.trim() ?? '';
                if (title.isEmpty) return 'शीर्षक आवश्यक है';
                if (title.runes.length > _titleLimit) {
                  return 'शीर्षक अधिकतम $_titleLimit अक्षरों का हो सकता है';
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
              decoration: const InputDecoration(labelText: 'संदेश'),
              validator: (v) => (v == null || v.trim().isEmpty) ? 'संदेश आवश्यक है' : null,
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: _isSending ? null : _send,
              child: _isSending
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('सूचना की समीक्षा करें'),
            ),
          ],
        ),
      ),
    );
    return PopScope(canPop: !_isSending, child: scaffold);
  }
}
