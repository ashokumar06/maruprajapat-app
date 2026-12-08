import 'package:flutter/material.dart';

import '../../config/theme_config.dart';

class PostImageFallback extends StatelessWidget {
  const PostImageFallback({super.key});

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      width: double.infinity,
      height: 96,
      child: ColoredBox(
        color: ThemeConfig.background,
        child: Center(
          child: Icon(Icons.broken_image, color: ThemeConfig.textSecondary),
        ),
      ),
    );
  }
}
