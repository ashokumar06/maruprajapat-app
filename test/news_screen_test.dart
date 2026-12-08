import 'dart:async';

import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart' show User;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maru_prajapat/providers/auth_provider.dart';
import 'package:maru_prajapat/providers/news_provider.dart';
import 'package:maru_prajapat/services/api_client.dart';
import 'package:maru_prajapat/services/auth_service.dart';
import 'package:maru_prajapat/views/news/news_screen.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _SignedOutAuthService implements AuthService {
  @override
  User? get currentUser => null;

  @override
  Stream<User?> get authStateChanges => const Stream<User?>.empty();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('shows feed failure and retries to an empty result', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final client = ApiClient();
    final originalDio = client.dio;
    final dio = Dio();
    client.dio = dio;
    addTearDown(() {
      client.dio = originalDio;
      dio.close();
    });

    var attempts = 0;
    final firstResponse = Completer<void>();
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          attempts++;
          if (attempts == 1) {
            await firstResponse.future;
            handler.reject(DioException(requestOptions: options));
            return;
          }
          handler.resolve(
            Response(
              requestOptions: options,
              statusCode: 200,
              data: {'success': true, 'items': []},
            ),
          );
        },
      ),
    );

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(
            create: (_) => AuthProvider(authService: _SignedOutAuthService()),
          ),
          ChangeNotifierProvider(create: (_) => NewsProvider()),
        ],
        child: const MaterialApp(home: NewsScreen()),
      ),
    );
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    firstResponse.complete();
    await tester.pumpAndSettle();

    final retry = find.text('Retry');
    final failure = find.text('Could not load posts.');
    final empty = find.text('कोई पोस्ट नहीं मिली।');
    expect(failure, findsOneWidget);
    expect(empty, findsNothing);

    await tester.tap(retry);
    await tester.pumpAndSettle();

    expect(attempts, 2);
    expect(failure, findsNothing);
    expect(retry, findsNothing);
    expect(empty, findsOneWidget);
  });
}
