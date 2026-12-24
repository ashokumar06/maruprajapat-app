import 'package:flutter/material.dart';

import '../../config/theme_config.dart';

AppBar directoryAppBar(
  BuildContext context,
  String title, {
  Color backgroundColor = Colors.white,
  bool automaticallyImplyLeading = true,
  bool? centerTitle,
  List<Widget>? actions,
  PreferredSizeWidget? bottom,
}) {
  const fontSize = 22.0;
  final height = MediaQuery.textScalerOf(context).scale(fontSize) * 1.5 + 24;
  return AppBar(
    automaticallyImplyLeading: automaticallyImplyLeading,
    centerTitle: centerTitle,
    toolbarHeight: height < kToolbarHeight ? kToolbarHeight : height,
    title: Tooltip(
      message: title,
      excludeFromSemantics: true,
      child: Text(
        title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          color: ThemeConfig.textPrimary,
          fontWeight: FontWeight.bold,
          fontSize: fontSize,
        ),
      ),
    ),
    backgroundColor: backgroundColor,
    actions: actions,
    bottom: bottom,
    elevation: 0,
    iconTheme: const IconThemeData(color: ThemeConfig.textPrimary),
  );
}
