import 'package:flutter/widgets.dart';
import 'package:share_plus/share_plus.dart';

Future<ShareResult> shareText(BuildContext context, String text) {
  // iPad requires a nonempty popover anchor inside the current window.
  final center = MediaQuery.sizeOf(context).center(Offset.zero);
  return SharePlus.instance.share(
    ShareParams(
      text: text,
      sharePositionOrigin: Rect.fromCenter(center: center, width: 1, height: 1),
    ),
  );
}

String shareExcerpt(String text) {
  final prefix = text.characters.take(300).toString();
  return prefix.length < text.length ? '$prefix...' : prefix;
}
