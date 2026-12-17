import 'package:flutter/material.dart';

bool hasInvalidPollOptions(BuildContext context, List<String>? options) {
  final labels = (options ?? const <String>[])
      .map((option) => option.trim())
      .where((label) => label.isNotEmpty)
      .toList();
  final english = Localizations.localeOf(context).languageCode == 'en';
  final String message;
  if (labels.length < 2) {
    message = english
        ? 'Polls need at least 2 options.'
        : 'पोल के लिए कम से कम 2 विकल्प जरूरी हैं।';
  } else if (labels.toSet().length != labels.length) {
    message = english
        ? 'Each poll option must be different.'
        : 'पोल के सभी विकल्प अलग-अलग होने चाहिए।';
  } else {
    return false;
  }

  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  return true;
}
