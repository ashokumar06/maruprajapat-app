import 'package:flutter/widgets.dart';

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
  final wrapped = '$prefix${text.substring(start, end)}$suffix';
  // Leave room to type inside an empty pair. Skip past wrapped selections.
  final offset = end + prefix.length + (start == end ? 0 : suffix.length);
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
    final atLineStart = start == 0 || text[start - 1] == '\n';
    insertEditorFormat(controller, focus, atLineStart ? '- ' : '\n- ', '');
    return;
  }

  // Include the first line's prefix even when selection starts mid-word.
  final lineStart = start == 0 ? 0 : text.lastIndexOf('\n', start - 1) + 1;
  final newline = text.indexOf('\n', selection.end - 1);
  final end = newline < 0 ? text.length : newline;
  final marker = RegExp(r'^[-•*] ');
  final lines = text.substring(lineStart, end).split('\n');
  final formatted = lines
      .map((line) {
        final content = line.trimLeft();
        if (content.isEmpty || marker.hasMatch(content)) return line;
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
