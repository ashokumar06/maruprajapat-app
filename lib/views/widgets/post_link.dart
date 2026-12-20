import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'link_failure_dialog.dart';

Uri? parsePostLink(String input, {bool allowBareHost = true}) {
  final value = input.trim();
  if (value.isEmpty || RegExp(r'\s').hasMatch(value)) return null;

  final hasScheme = RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*:').hasMatch(value);
  final hasPort = RegExp(
    r'^(?:localhost|[a-z0-9.-]+\.[a-z0-9-]+):\d+(?:[/?#]|$)',
    caseSensitive: false,
  ).hasMatch(value);
  final uri = Uri.tryParse(
    !allowBareHost || (hasScheme && !hasPort) ? value : 'https://$value',
  );
  if (uri == null ||
      (uri.scheme != 'http' && uri.scheme != 'https') ||
      uri.host.isEmpty) {
    return null;
  }
  return uri;
}

Future<void> openPostLink(
  BuildContext context,
  String destination, {
  bool allowBareHost = false,
}) async {
  final uri = parsePostLink(destination, allowBareHost: allowBareHost);
  try {
    if (uri != null &&
        await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      return;
    }
  } on PlatformException {
    // Some platforms throw instead of returning false.
  }

  if (context.mounted) await showLinkFailureDialog(context, destination);
}
