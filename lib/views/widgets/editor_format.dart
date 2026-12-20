import 'package:flutter/widgets.dart';

import 'post_inline.dart';

bool _insideStyle(String text, int offset) {
  final start = offset == 0 ? 0 : text.lastIndexOf('\n', offset - 1) + 1;
  final newline = text.indexOf('\n', offset);
  final line = text.substring(start, newline < 0 ? text.length : newline);
  final position = offset - start;
  return postInlinePattern
      .allMatches(line)
      .any(
        (match) =>
            match.start < position &&
            position < match.end &&
            line[match.start] == '*',
      );
}

bool selectionSplitsStyle(TextEditingValue value) {
  final selection = value.selection;
  if (!selection.isValid) return false;
  return _insideStyle(value.text, selection.start) ||
      (!selection.isCollapsed && _insideStyle(value.text, selection.end));
}

// Match PostContentView's link syntax within a single line.
final _inlineLink = RegExp(r'\[[^\]\n]+\]\([^)\n]+\)');

bool selectionSplitsLink(TextEditingValue value) {
  final selection = value.selection;
  if (!selection.isValid) return false;
  for (final link in _inlineLink.allMatches(value.text)) {
    if (link.start >= selection.end) break;
    if ((link.start < selection.start && selection.start < link.end) ||
        selection.end < link.end) {
      return true;
    }
  }
  return false;
}

final _bullet = RegExp(r'^[^\S\n]*[-•*] ', multiLine: true);

// Link replacement consumes the entire selection, including any list markers.
bool linkWouldBreakBullet(TextEditingValue value) {
  final selection = value.selection;
  if (!selection.isValid) return false;
  // Ending at the marker also removes the newline that anchors it.
  return _bullet.allMatches(value.text).any(
    (marker) => selection.start < marker.end && selection.end >= marker.start,
  );
}

bool _splitsBullet(String text, int start, int end) {
  for (final marker in _bullet.allMatches(text)) {
    if (marker.start > end) break;
    // A caret before the marker would put content ahead of the list item.
    if (start == end && start == marker.start) return true;
    if ((marker.start < start && start < marker.end) ||
        (marker.start < end && end < marker.end)) {
      return true;
    }
  }
  return false;
}

void insertEditorFormat(
  TextEditingController controller,
  FocusNode focus,
  String prefix,
  String suffix,
) {
  final text = controller.text;
  final selection = controller.selection;
  final start = selection.isValid ? selection.start : text.length;
  final end = selection.isValid ? selection.end : text.length;
  final inlineStyle = prefix == suffix && (prefix == '*' || prefix == '**');
  // Adjacent delimiters (e.g. *one**two*) break italic parsing.
  final touchesLeft = start > 0 && text[start - 1] == '*';
  final touchesRight = end < text.length && text[end] == '*';
  if ((inlineStyle && start == end && (touchesLeft || touchesRight)) ||
      (inlineStyle && _splitsBullet(text, start, end)) ||
      selectionSplitsLink(controller.value) ||
      (inlineStyle && selectionSplitsStyle(controller.value))) {
    focus.requestFocus();
    return;
  }
  final selected = text.substring(start, end);
  var wrapped = '$prefix$selected$suffix';
  if (start != end && inlineStyle) {
    // PostContentView parses inline styles separately after stripping bullets.
    final lines = selected.split('\n');
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      final atLineStart = i > 0 || start == 0 || text[start - 1] == '\n';
      final from = atLineStart ? _bullet.firstMatch(line)?.end ?? 0 : 0;
      final body = line.substring(from).trim();
      // Preview treats complete links as atomic, including stars inside them.
      final outsideLinks = body.replaceAll(postLinkPattern, ' ');
      if (body.isEmpty ||
          outsideLinks.contains('](') ||
          outsideLinks.contains('*')) {
        continue;
      }
      final index = line.indexOf(body, from);
      if ((i == 0 && index == 0 && touchesLeft) ||
          (i == lines.length - 1 && line.endsWith(body) && touchesRight)) {
        continue;
      }
      lines[i] = line.replaceRange(
        index,
        index + body.length,
        '$prefix$body$suffix',
      );
    }
    wrapped = lines.join('\n');
  }
  // Leave room to type inside an empty pair. Skip past wrapped selections.
  final offset = start + (start == end ? prefix.length : wrapped.length);
  controller.value = TextEditingValue(
    text: text.replaceRange(start, end, wrapped),
    selection: TextSelection.collapsed(offset: offset),
  );
  focus.requestFocus();
}

void insertEditorBullets(TextEditingController controller, FocusNode focus) {
  final text = controller.text;
  final selection = controller.selection;
  final start = selection.isValid ? selection.start : text.length;
  if (!selection.isValid || selection.isCollapsed) {
    // Keep indentation and the existing marker intact, even on an empty item.
    final lineStart = start == 0 ? 0 : text.lastIndexOf('\n', start - 1) + 1;
    final newline = text.indexOf('\n', start);
    final line = text.substring(lineStart, newline < 0 ? text.length : newline);
    final prefix = _bullet.firstMatch(line);
    if (prefix != null && start <= lineStart + prefix.end) {
      focus.requestFocus();
      return;
    }

    // A newline would split a style across separately rendered lines.
    if (_insideStyle(text, start)) {
      focus.requestFocus();
      return;
    }
    // Splitting before an existing list item only needs a line break.
    final hasMarker = _bullet.hasMatch(line.substring(start - lineStart));
    final marker = hasMarker ? '' : '- ';
    final insertion = start == lineStart ? marker : '\n$marker';
    insertEditorFormat(controller, focus, insertion, '');
    return;
  }

  // Include the first line's prefix even when selection starts mid-word.
  final lineStart = start == 0 ? 0 : text.lastIndexOf('\n', start - 1) + 1;
  final newline = text.indexOf('\n', selection.end - 1);
  final end = newline < 0 ? text.length : newline;
  final lines = text.substring(lineStart, end).split('\n');
  final formatted = lines
      .map((line) {
        final content = line.trimLeft();
        if (content.isEmpty || _bullet.hasMatch(line)) return line;
        return '- $line';
      })
      .join('\n');
  controller.value = TextEditingValue(
    text: text.replaceRange(lineStart, end, formatted),
    selection: TextSelection.collapsed(
      offset: selection.end + formatted.length - (end - lineStart),
    ),
  );
  focus.requestFocus();
}
