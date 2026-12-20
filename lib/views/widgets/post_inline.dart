// Match inline tokens one line at a time in both editor and preview.
final postInlinePattern = RegExp(
  r'\[[^\]]+\]\([^)]+\)|\*\*[^*]+\*\*|'
  r'(?<!\*)\*(?!\s)[^*\[]+(?<!\s)\*(?!\*)',
);
