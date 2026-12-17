import '../forms/form_validation.dart' show normalizeDevanagariDigits;

String? businessContactNumber(String? raw) {
  if (raw == null) return null;
  // Strip display formatting only. Extensions must never become dial digits.
  final number = normalizeDevanagariDigits(raw.trim())
      .replaceAll(RegExp(r'[ ().\u00a0\u202f-]'), '');
  if (RegExp(r'^(?:\+|00)[1-9][0-9]{7,14}$').hasMatch(number)) {
    return number.startsWith('00') ? '+${number.substring(2)}' : number;
  }
  return RegExp(r'^(?:0[1-9][0-9]{9}|[1-9][0-9]{9,12})$').hasMatch(number)
      ? number
      : null;
}
