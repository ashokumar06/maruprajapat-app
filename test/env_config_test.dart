import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maru_prajapat/config/env_config.dart';
import 'package:maru_prajapat/services/api_client.dart';

void main() {
  testWidgets('local environment file is excluded from Flutter assets', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
      expect(manifest.listAssets(), isNot(contains('.env')));
    });
  });

  const expectedApiUrl = String.fromEnvironment(
    'EXPECTED_API_URL',
    defaultValue: 'http://127.0.0.1:8000',
  );

  test('endpoint configuration works without loading assets', () {
    expect(EnvConfig.apiUrl, expectedApiUrl);
    expect(
      EnvConfig.firebaseDatabaseUrl,
      const String.fromEnvironment(
        'EXPECTED_FIREBASE_DATABASE_URL',
        defaultValue:
            'https://maru-prajapat-89e33-default-rtdb.asia-southeast1.firebasedatabase.app/',
      ),
    );
  });

  test('API request URI includes the version once', () {
    final request = RequestOptions(
      baseUrl: ApiClient().dio.options.baseUrl,
      path: '/api/v1/events/',
      queryParameters: {'page': 2},
    );

    expect(request.uri.toString(), '$expectedApiUrl/api/v1/events/?page=2');
  });
}
