import 'package:flutter/material.dart';

import '../../config/theme_config.dart';

class PostAuthorAvatar extends StatelessWidget {
  const PostAuthorAvatar(this.photoUrl, {super.key});

  final String? photoUrl;

  @override
  Widget build(BuildContext context) {
    final url = photoUrl?.trim() ?? '';
    const fallback = Icon(Icons.person, color: Colors.white);
    return CircleAvatar(
      backgroundColor: ThemeConfig.border,
      child: url.isEmpty
          ? fallback
          : ClipOval(
              child: Image.network(
                url,
                width: 40,
                height: 40,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => const Center(child: fallback),
              ),
            ),
    );
  }
}
