String? validatedPhotoUrl(String? raw) {
  final value = raw?.trim() ?? '';
  final uri = Uri.tryParse(value);
  if (uri == null ||
      (uri.scheme != 'http' && uri.scheme != 'https') ||
      uri.host.isEmpty ||
      RegExp(r'\s|%(?:20|09|0a|0d)', caseSensitive: false).hasMatch(uri.host)) {
    return null;
  }
  return value;
}
