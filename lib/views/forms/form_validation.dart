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

bool hasPhoneFormat(String text) => memberDialNumber(text) != null;

/// Keep member contact entry consistent with directory calls.
String? memberDialNumber(String raw) {
  final number = normalizeDevanagariDigits(raw.trim()).replaceAll(RegExp(r'[ ().\u00a0\u202f-]'), '');
  final international = RegExp(r'^(?:\+|00)([1-9]\d{7,14})$').firstMatch(number)?.group(1);
  return international != null
      ? '+$international'
      : RegExp(r'^0?[1-9]\d{6,14}$').hasMatch(number) ? number : null;
}

/// Avoid dialing multiple local numbers joined by spaces.
String? templeDialNumber(String raw) {
  final number = memberDialNumber(raw);
  if (number == null || number.startsWith('+')) return number;
  return RegExp(r'^(?:0?[1-9]\d{6,9}|91[1-9]\d{9})$').hasMatch(number)
      ? number
      : null;
}

final _emailPattern = RegExp(r'^[^\s@]+@[^\s@.]+(?:\.[^\s@.]+)+$');

bool isValidEmail(String? value) => _emailPattern.hasMatch(value?.trim() ?? '');
