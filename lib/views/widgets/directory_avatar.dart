import 'package:flutter/material.dart';

import '../../config/theme_config.dart';

class DirectoryAvatar extends StatelessWidget {
  const DirectoryAvatar(this.photoUrl, {super.key});

  final String? photoUrl;

  @override
  Widget build(BuildContext context) {
    final url = photoUrl?.trim() ?? '';
    const fallback = Icon(Icons.person, size: 30, color: Colors.white);
    return CircleAvatar(
      radius: 30,
      backgroundColor: ThemeConfig.border,
      child: url.isEmpty
          ? fallback
          : ClipOval(
              child: Image.network(
                url,
                width: 60,
                height: 60,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => const Center(child: fallback),
              ),
            ),
    );
  }
}
