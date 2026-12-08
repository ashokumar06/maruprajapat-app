/// Returns a readable auth error message without the `Exception:` prefix.
String authErrorText(Object error) {
  final text = error.toString().replaceFirst(RegExp(r'^\w*Exception:\s*'), '').trim();
  return text.isEmpty ? 'कुछ गलत हो गया, कृपया पुनः प्रयास करें।' : text;
}
