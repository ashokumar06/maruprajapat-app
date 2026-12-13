import 'package:flutter/material.dart';

bool hasDuplicatePollOptions(BuildContext context, List<String>? options) {
  if (options == null) return false;

  final seen = <String>{};
  for (final option in options) {
    final label = option.trim();
    if (label.isEmpty || seen.add(label)) continue;

    final english = Localizations.localeOf(context).languageCode == 'en';
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          english
              ? 'Each poll option must be different.'
              : 'पोल के सभी विकल्प अलग-अलग होने चाहिए।',
        ),
      ),
    );
    return true;
  }
  return false;
}
