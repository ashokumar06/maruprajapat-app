import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/post_model.dart';

Future<void> openPostLocation(BuildContext context, PostModel post) {
  return openLocation(
    context,
    name: post.locationName,
    latitude: post.latitude,
    longitude: post.longitude,
  );
}

Future<void> openLocation(
  BuildContext context, {
  String? name,
  double? latitude,
  double? longitude,
}) async {
  final hasCoordinates =
      latitude != null &&
      latitude >= -90 &&
      latitude <= 90 &&
      longitude != null &&
      longitude >= -180 &&
      longitude <= 180;
  final query = hasCoordinates ? '$latitude,$longitude' : name?.trim();

  if (query != null && query.isNotEmpty) {
    final url = Uri.https('www.google.com', '/maps/search/', {
      'api': '1',
      'query': query,
    });

    try {
      if (await launchUrl(url, mode: LaunchMode.externalApplication)) return;
    } on Exception {
      // Platform launch errors use the same feedback as an unavailable handler.
    }
  }

  if (!context.mounted) return;
  final isEnglish = Localizations.localeOf(context).languageCode == 'en';
  final message = isEnglish ? 'Could not open map.' : 'मैप नहीं खुल सका।';
  if (query == null || query.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    return;
  }
  await showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(message),
      scrollable: true,
      content: SelectableText(query),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: Text(isEnglish ? 'Close' : 'बंद करें'),
        ),
      ],
    ),
  );
}
