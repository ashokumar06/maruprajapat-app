import 'package:flutter/material.dart';

import '../../config/theme_config.dart';
import '../../services/api_client.dart';
import '../../services/api_error.dart';

Future<bool> togglePostPin(
  BuildContext context, {
  required int postId,
  required bool wasPinned,
  required String uid,
  required bool Function() isCurrent,
}) async {
  Object? failure;
  bool success;
  try {
    final response = await ApiClient().dio.put(
      '/api/v1/posts/$postId',
      options: ApiClient.forUser(uid),
      data: {'is_pinned': !wasPinned},
    );
    success = response.statusCode == 200;
  } catch (error) {
    failure = error;
    success = false;
  }
  if (!context.mounted || !isCurrent()) return false;
  final english = Localizations.localeOf(context).languageCode == 'en';
  final message =
      (failure == null ? null : apiFailureText(context, failure)) ??
      switch ((success, wasPinned)) {
        (true, true) =>
          english ? 'Post unpinned.' : 'पोस्ट को अनपिन कर दिया गया है।',
        (true, false) =>
          english ? 'Post pinned.' : 'पोस्ट को पिन कर दिया गया है।',
        (false, true) =>
          english ? 'Could not unpin post.' : 'पोस्ट अनपिन नहीं हो सकी।',
        (false, false) =>
          english ? 'Could not pin post.' : 'पोस्ट पिन नहीं हो सकी।',
      };
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(message),
      backgroundColor: success ? ThemeConfig.success : ThemeConfig.error,
    ),
  );
  return success;
}
