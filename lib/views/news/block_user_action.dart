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
  final messenger = ScaffoldMessenger.of(context);
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('उपयोगकर्ता ब्लॉक करें?'),
      content: Text(
        '${userName ?? 'इस उपयोगकर्ता'} की पोस्ट और टिप्पणियाँ आपको नहीं दिखेंगी। '
        'आप इसे सेटिंग्स में "ब्लॉक किए गए उपयोगकर्ता" से हटा सकते हैं।',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('रद्द करें'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text(
            'ब्लॉक करें',
            style: TextStyle(color: ThemeConfig.error),
          ),
        ),
      ],
    ),
  );
  if (confirmed != true) return false;

  try {
    await ApiClient().dio.post('/api/v1/users/$userId/block');
    messenger.showSnackBar(
      const SnackBar(content: Text('उपयोगकर्ता ब्लॉक कर दिया गया।')),
    );
    return true;
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(apiErrorText(e))));
    return false;
  }
}
