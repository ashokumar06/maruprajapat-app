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
