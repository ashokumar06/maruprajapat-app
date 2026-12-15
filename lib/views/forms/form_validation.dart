import 'package:flutter/widgets.dart';

bool validateAndRevealError(FormState form) {
  final errors = form.validateGranularly();
  if (errors.isEmpty) return true;

  // Wait for inline error messages to take up space before scrolling.
  WidgetsBinding.instance.addPostFrameCallback((_) {
    final field = errors.first;
    if (!field.mounted || !field.hasError) return;
    Scrollable.ensureVisible(
      field.context,
      alignment: 0.25,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
  });
  return false;
}

String normalizeDevanagariDigits(String text) {
  const digits = '०१२३४५६७८९';
  return text.replaceAllMapped(
    RegExp('[०-९]'),
    (match) => digits.indexOf(match[0]!).toString(),
  );
}

bool hasPhoneFormat(String text) {
  final phone = normalizeDevanagariDigits(text).replaceAll(RegExp(r'[\s().-]'), '');
  return RegExp(r'^\+?[0-9]+$').hasMatch(phone);
}
