import 'package:flutter/foundation.dart';

class EnvConfig {
  static String get firebaseDatabaseUrl => const String.fromEnvironment(
    'FIREBASE_DATABASE_URL',
    defaultValue:
        'https://maru-prajapat-89e33-default-rtdb.asia-southeast1.firebasedatabase.app/',
  );

  static String get apiUrl {
    const dartDefineUrl = String.fromEnvironment('API_URL');
    if (dartDefineUrl.isNotEmpty) {
      // Request paths already include /api/v1. Accept legacy versioned bases.
      final uri = Uri.parse(dartDefineUrl);
      final basePath = uri.path.replaceFirst(RegExp(r'/api/v1/*$|/+$'), '');
      return uri.replace(path: basePath).toString();
    }
    if (kReleaseMode) {
      return 'https://api.maruprajapat.in';
    }
    return 'http://127.0.0.1:8000';
  }
}
