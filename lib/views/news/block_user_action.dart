import 'package:flutter/material.dart';
import '../../config/theme_config.dart';
import '../../services/api_client.dart';
import '../../services/api_error.dart';

/// Asks for confirmation, then blocks [userId]. Returns true when blocked.
Future<bool> confirmAndBlockUser(
  BuildContext context, {
  required int userId,
  String? userName,
}) async {
  final en = Localizations.localeOf(context).languageCode == 'en';
  final messenger = ScaffoldMessenger.of(context);
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(en ? 'Block user?' : 'उपयोगकर्ता ब्लॉक करें?'),
      content: Text(
        en
            ? "You will no longer see posts or comments from ${userName ?? 'this user'}. "
                  "You can unblock them under Blocked Users in Settings."
            : '${userName ?? 'इस उपयोगकर्ता'} की पोस्ट और टिप्पणियाँ आपको नहीं दिखेंगी। '
                  'आप इसे सेटिंग्स में "ब्लॉक किए गए उपयोगकर्ता" से हटा सकते हैं।',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: Text(en ? 'Cancel' : 'रद्द करें'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: Text(
            en ? 'Block' : 'ब्लॉक करें',
            style: const TextStyle(color: ThemeConfig.error),
          ),
        ),
      ],
    ),
  );
  if (confirmed != true) return false;

  try {
    await ApiClient().dio.post('/api/v1/users/$userId/block');
    messenger.showSnackBar(
      SnackBar(
        content: Text(en ? 'User blocked.' : 'उपयोगकर्ता ब्लॉक कर दिया गया।'),
      ),
    );
    return true;
  } catch (e) {
    messenger.showSnackBar(
      SnackBar(content: Text(apiErrorText(e, isEnglish: en))),
    );
    return false;
  }
}
