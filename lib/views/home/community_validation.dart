// Match CommunityCreate and CommunityUpdate code point limits.
String? validateCommunityName(String? value, bool isEnglish) {
  final length = value?.trim().runes.length ?? 0;
  if (length >= 2 && length <= 100) return null;
  return isEnglish
      ? 'Enter a name with 2–100 characters.'
      : 'नाम 2 से 100 वर्णों का होना चाहिए।';
}

String? validateCommunityDescription(String? value, bool isEnglish) {
  final length = value?.trim().runes.length ?? 0;
  if (length >= 10 && length <= 300) return null;
  return isEnglish
      ? 'Enter a description with 10–300 characters.'
      : 'विवरण 10 से 300 वर्णों का होना चाहिए।';
}
