import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'link_failure_dialog.dart';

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

  if (context.mounted) await showLinkFailureDialog(context, destination);
}
