import 'package:flutter/material.dart';

import '../../config/theme_config.dart';
import '../home/photo_url.dart';

class PostImage extends StatelessWidget {
  const PostImage(this.mediaUrl, {super.key, this.width = double.infinity});

  final String? mediaUrl;
  final double? width;

  @override
  Widget build(BuildContext context) {
    final url = validatedPhotoUrl(mediaUrl);
    if (url == null) return const PostImageFallback();
    return Image.network(
      url,
      fit: BoxFit.cover,
      width: width,
      errorBuilder: (_, _, _) => const PostImageFallback(),
    );
  }
}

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
