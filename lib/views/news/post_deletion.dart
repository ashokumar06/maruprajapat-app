import 'package:flutter/material.dart';

import '../../config/theme_config.dart';

Future<bool> confirmPostDeletion(
  BuildContext context, {
  required bool isDraft,
}) async {
  final english = Localizations.localeOf(context).languageCode == 'en';
  final title = isDraft
      ? (english ? 'Delete draft?' : 'ड्राफ्ट हटाएँ?')
      : (english ? 'Delete post?' : 'पोस्ट हटाएँ?');
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      scrollable: true,
      title: Text(title),
      content: Text(
        english ? 'This cannot be undone.' : 'इसे वापस नहीं लाया जा सकेगा।',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: Text(english ? 'Cancel' : 'रद्द करें'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: Text(
            english ? 'Delete' : 'हटाएँ',
            style: const TextStyle(color: ThemeConfig.error),
          ),
        ),
      ],
    ),
  );
  return confirmed == true;
}

Future<bool> confirmDraftPublication(BuildContext context) async {
  final english = Localizations.localeOf(context).languageCode == 'en';
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      scrollable: true,
      title: Text(english ? 'Publish draft?' : 'ड्राफ्ट प्रकाशित करें?'),
      content: Text(
        english
            ? 'This will make your post visible to everyone.'
            : 'यह आपकी पोस्ट को सभी के लिए दृश्यमान बना देगा।',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: Text(english ? 'Cancel' : 'रद्द करें'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: Text(
            english ? 'Publish' : 'प्रकाशित करें',
            style: const TextStyle(color: ThemeConfig.primary),
          ),
        ),
      ],
    ),
  );
  return confirmed == true;
}

String postDeletionMessage(
  BuildContext context, {
  required bool isDraft,
  required bool success,
}) {
  if (Localizations.localeOf(context).languageCode == 'en') {
    final item = isDraft ? 'Draft' : 'Post';
    return success
        ? '$item deleted.'
        : 'Could not delete ${item.toLowerCase()}. Try again.';
  }
  if (isDraft) {
    return success
        ? 'ड्राफ्ट हटा दिया गया है।'
        : 'ड्राफ्ट हटाया नहीं जा सका। फिर से कोशिश करें।';
  }
  return success
      ? 'पोस्ट हटा दी गई है।'
      : 'पोस्ट हटाई नहीं जा सकी। फिर से कोशिश करें।';
}

String draftPublicationMessage(BuildContext context, {required bool success}) {
  if (Localizations.localeOf(context).languageCode == 'en') {
    return success ? 'Post published.' : 'Could not publish post. Try again.';
  }
  return success
      ? 'पोस्ट सफलतापूर्वक प्रकाशित हो गई है।'
      : 'पोस्ट प्रकाशित नहीं हो सकी। फिर से कोशिश करें।';
}
