import 'package:flutter/material.dart';
import '../home/photo_url.dart';

class HonourAvatar extends StatelessWidget {
  const HonourAvatar({super.key, required this.photoUrl, required this.fallback});

  final String? photoUrl;
  final Icon fallback;

  @override
  Widget build(BuildContext context) {
    final url = validatedPhotoUrl(photoUrl);
    return CircleAvatar(
      radius: 50,
      backgroundColor: Colors.white,
      child: url == null
          ? fallback
          : ClipOval(
              child: Image.network(
                url,
                width: 100,
                height: 100,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => Center(child: fallback),
              ),
            ),
    );
  }
}
