// Match inline tokens one line at a time in both editor and preview.
const _link = r'\[[^\]]+\]\([^)]+\)';

final postInlinePattern = RegExp(
  '$_link|'
  r'\*\*[^*]+\*\*|'
  // Allow plain brackets in italics, but leave complete links tappable.
  r'(?<!\*)\*(?!\s)'
  '(?:(?!$_link)[^*])+'
  r'(?<!\s)\*(?!\*)',
);
