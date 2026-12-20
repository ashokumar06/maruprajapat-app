// Match inline tokens one line at a time in both editor and preview.
const _link = r'\[[^\]]+\]\([^)]+\)';

final postLinkPattern = RegExp(_link);

final postInlinePattern = RegExp(
  '$_link|'
  // Consume complete links before treating stars in labels or URLs as markup.
  r'\*\*'
  '(?:$_link|(?!$_link)[^*])+'
  r'\*\*|'
  // Allow plain brackets in italics, but leave complete links tappable.
  r'(?<!\*)\*(?!\s)'
  '(?:(?!$_link)[^*])+'
  r'(?<!\s)\*(?!\*)',
);
