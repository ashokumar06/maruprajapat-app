import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

Future<void> openPostLink(BuildContext context, String destination) async {
  final uri = Uri.tryParse(destination);
  try {
    if (uri != null &&
        (uri.scheme == 'http' || uri.scheme == 'https') &&
        uri.host.isNotEmpty &&
        await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      return;
    }
  } on PlatformException {
    // Some platforms throw instead of returning false.
  }

  if (!context.mounted) return;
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
