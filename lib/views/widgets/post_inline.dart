// Match inline tokens one line at a time in both editor and preview.
const _link = r'\[[^\]]+\]\([^)]+\)';

final postLinkPattern = RegExp(_link);

// Consume links atomically so stars in labels and URLs stay literal.
const _styledBody = '(?:$_link|(?!$_link)[^*])+';

final postInlinePattern = RegExp(
  '$_link|'
  r'\*\*'
  '$_styledBody'
  r'\*\*|'
  r'(?<!\*)\*(?!\s)'
  '$_styledBody'
  r'(?<!\s)\*(?!\*)',
);
