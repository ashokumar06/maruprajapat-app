import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/post_model.dart';

Future<void> openPostLocation(BuildContext context, PostModel post) async {
  final name = post.locationName?.trim();
  final latitude = post.latitude;
  final longitude = post.longitude;
  final hasCoordinates =
      latitude != null &&
      latitude >= -90 &&
      latitude <= 90 &&
      longitude != null &&
      longitude >= -180 &&
      longitude <= 180;
  final query = hasCoordinates ? '$latitude,$longitude' : name;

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
  ScaffoldMessenger.of(context).showSnackBar(
    const SnackBar(content: Text('मैप नहीं खुल सका।')),
  );
}
