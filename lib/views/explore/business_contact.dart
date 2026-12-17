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

Uri? businessWebsiteUri(String url, {bool allowBareHost = false}) {
  final value = url.trim();
  // Older listings may omit the scheme. New submissions require HTTP(S).
  final addScheme = allowBareHost &&
      !RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*://').hasMatch(value);
  final uri = Uri.tryParse(addScheme ? 'https://$value' : value);
  if (uri == null ||
      (uri.scheme != 'http' && uri.scheme != 'https') ||
      uri.host.isEmpty ||
      uri.host.contains('%20')) {
    return null;
  }
  return uri;
}
