import 'package:flutter/material.dart';

Future<void> showLinkFailureDialog(BuildContext context, String destination) async {
  final isEnglish = Localizations.localeOf(context).languageCode == 'en';
  await showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(isEnglish ? 'Could not open link' : 'लिंक नहीं खुल सका'),
      scrollable: true,
      content: SelectableText(destination),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: Text(isEnglish ? 'Close' : 'बंद करें'),
        ),
      ],
    ),
  );
}
