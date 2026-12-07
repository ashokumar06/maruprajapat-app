import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maru_prajapat/config/env_config.dart';

void main() {
  testWidgets('local environment file is excluded from Flutter assets', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
      expect(manifest.listAssets(), isNot(contains('.env')));
    });
  });

  test('endpoint configuration works without loading assets', () {
    expect(
      EnvConfig.apiUrl,
      const String.fromEnvironment(
        'EXPECTED_API_URL',
        defaultValue: 'http://127.0.0.1:8000/api/v1',
      ),
    );
    expect(
      EnvConfig.firebaseDatabaseUrl,
      const String.fromEnvironment(
        'EXPECTED_FIREBASE_DATABASE_URL',
        defaultValue:
            'https://maru-prajapat-89e33-default-rtdb.asia-southeast1.firebasedatabase.app/',
      ),
    );
  });
}
