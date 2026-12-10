import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import '../../config/theme_config.dart';
import '../../services/api_client.dart';
import '../../services/api_error.dart';

const _reportReasons = <String, String>{
  'spam': 'स्पैम (Spam)',
  'abuse': 'अपमानजनक / उत्पीड़न (Abuse)',
  'nudity': 'अश्लील सामग्री (Nudity)',
  'hate': 'नफरत फैलाने वाली (Hate)',
  'other': 'अन्य (Other)',
};

/// Shows a reason picker and reports a post, or a comment when [commentId]
/// is given. Shows a snackbar with the outcome.
Future<void> showReportContentSheet(
  BuildContext context, {
  required int postId,
  int? commentId,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final reason = await showModalBottomSheet<String>(
    context: context,
    builder: (sheetContext) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              'रिपोर्ट करने का कारण चुनें',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
          ),
          for (final entry in _reportReasons.entries)
            ListTile(
              leading: const Icon(
                Icons.flag_outlined,
                color: ThemeConfig.error,
              ),
              title: Text(entry.value),
              onTap: () => Navigator.pop(sheetContext, entry.key),
            ),
        ],
      ),
    ),
  );
  if (reason == null) return;

  final path = commentId == null
      ? '/api/v1/posts/$postId/report'
      : '/api/v1/posts/$postId/comments/$commentId/report';
  String message;
  try {
    await ApiClient().dio.post(path, data: {'reason': reason});
    message = 'रिपोर्ट भेज दी गई। हमारी टीम इसकी समीक्षा करेगी।';
  } on DioException catch (e) {
    message = e.response?.statusCode == 409
        ? 'आप पहले ही इसकी रिपोर्ट कर चुके हैं।'
        : apiErrorText(e);
  } catch (e) {
    message = apiErrorText(e);
  }
  messenger.showSnackBar(SnackBar(content: Text(message)));
}
