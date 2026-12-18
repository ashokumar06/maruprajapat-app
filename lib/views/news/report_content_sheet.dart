import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart' show FirebaseAuth;
import 'package:flutter/material.dart';
import '../../config/theme_config.dart';
import '../../services/api_client.dart';
import '../../services/api_error.dart';

const _reportReasons = <String, (String, String)>{
  'spam': ('Spam', 'स्पैम (Spam)'),
  'abuse': ('Abuse or harassment', 'अपमानजनक / उत्पीड़न (Abuse)'),
  'nudity': ('Nudity', 'अश्लील सामग्री (Nudity)'),
  'hate': ('Hate speech', 'नफरत फैलाने वाली (Hate)'),
  'other': ('Other', 'अन्य (Other)'),
};

/// Shows a reason picker and reports a post, or a comment when [commentId]
/// is given. Shows a snackbar with the outcome.
Future<void> showReportContentSheet(
  BuildContext context, {
  required int postId,
  int? commentId,
}) async {
  final uid = FirebaseAuth.instance.currentUser?.uid;
  if (uid == null) return;
  final en = Localizations.localeOf(context).languageCode == 'en';
  final messenger = ScaffoldMessenger.of(context);
  final reason = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (sheetContext) => SafeArea(
      child: ListView(
        shrinkWrap: true,
        padding: EdgeInsets.zero,
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              en
                  ? 'Choose a reason for reporting'
                  : 'रिपोर्ट करने का कारण चुनें',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
          ),
          for (final entry in _reportReasons.entries)
            ListTile(
              leading: const Icon(
                Icons.flag_outlined,
                color: ThemeConfig.error,
              ),
              title: Text(en ? entry.value.$1 : entry.value.$2),
              onTap: () => Navigator.pop(sheetContext, entry.key),
            ),
        ],
      ),
    ),
  );
  if (reason == null || FirebaseAuth.instance.currentUser?.uid != uid) return;

  final path = commentId == null
      ? '/api/v1/posts/$postId/report'
      : '/api/v1/posts/$postId/comments/$commentId/report';
  String message;
  try {
    await ApiClient().dio.post(
      path,
      data: {'reason': reason},
      options: ApiClient.forUser(uid),
    );
    message = en
        ? 'Report sent. Our team will review it.'
        : 'रिपोर्ट भेज दी गई। हमारी टीम इसकी समीक्षा करेगी।';
  } on DioException catch (e) {
    message = e.response?.statusCode == 409
        ? (en
              ? 'You already reported this.'
              : 'आप पहले ही इसकी रिपोर्ट कर चुके हैं।')
        : apiErrorText(e, isEnglish: en);
  } catch (e) {
    message = apiErrorText(e, isEnglish: en);
  }
  if (!messenger.mounted || FirebaseAuth.instance.currentUser?.uid != uid) {
    return;
  }
  messenger.showSnackBar(SnackBar(content: Text(message)));
}
