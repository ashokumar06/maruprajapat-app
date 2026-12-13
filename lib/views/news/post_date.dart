import 'package:flutter/material.dart';

import '../../config/theme_config.dart';

class PostDate extends StatelessWidget {
  const PostDate(this.createdAt, {super.key, this.draftLabel});

  final DateTime? createdAt;
  final String? draftLabel;

  @override
  Widget build(BuildContext context) {
    final date = createdAt?.toLocal();
    final label = draftLabel;
    if (label == null && date == null) return const SizedBox.shrink();

    return Text(
      label ?? '${date!.day}/${date.month}/${date.year}',
      style: const TextStyle(color: ThemeConfig.textHint, fontSize: 11),
    );
  }
}
