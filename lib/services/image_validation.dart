import 'dart:io';
import 'dart:ui' as ui;

Future<bool> canDecodePhoto(String path) async {
  try {
    final bytes = await File(path).readAsBytes();
    final codec = await ui.instantiateImageCodec(
      bytes,
      targetWidth: 200,
      allowUpscaling: false,
    );
    try {
      final frame = await codec.getNextFrame();
      frame.image.dispose();
      return true;
    } finally {
      codec.dispose();
    }
  } catch (_) {
    return false;
  }
}
