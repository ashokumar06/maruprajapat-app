Uri? parseSchemeLink(String value) {
  final text = value.trim();
  if (RegExp(r'\s').hasMatch(text)) return null;
  final uri = Uri.tryParse(text);
  if (uri == null ||
      (uri.scheme != 'http' && uri.scheme != 'https') ||
      uri.host.isEmpty ||
      uri.host.contains('%20')) {
    return null;
  }
  return uri;
}
