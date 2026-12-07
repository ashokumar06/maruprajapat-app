import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

class EnvConfig {
  static Future<void> init() async {
    try {
      await dotenv.load(fileName: ".env");
    } catch (e) {
      debugPrint("Warning: Could not load .env file: $e");
    }
  }

  static String get firebaseDatabaseUrl =>
      dotenv.env['FIREBASE_DATABASE_URL'] ??
      const String.fromEnvironment('FIREBASE_DATABASE_URL',
          defaultValue: 'https://maru-prajapat-89e33-default-rtdb.asia-southeast1.firebasedatabase.app/');

  static String get apiUrl {
    // 1. Try to read from dotenv
    final envUrl = dotenv.env['API_URL'];
    if (envUrl != null && envUrl.isNotEmpty) {
      return envUrl;
    }
    // 2. Try to read from dart-define (compile-time)
    const dartDefineUrl = String.fromEnvironment('API_URL');
    if (dartDefineUrl.isNotEmpty) {
      return dartDefineUrl;
    }
    // 3. Fallback based on build mode
    if (kReleaseMode) {
      return 'https://api.maruprajapat.in';
    }
    return 'http://127.0.0.1:8000/api/v1';
  }
}

