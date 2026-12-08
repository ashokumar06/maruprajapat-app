import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart' show User;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maru_prajapat/providers/auth_provider.dart';
import 'package:maru_prajapat/providers/honours_provider.dart';
import 'package:maru_prajapat/services/api_client.dart';
import 'package:maru_prajapat/services/auth_service.dart';
import 'package:maru_prajapat/views/honours/honours_screen.dart';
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
  testWidgets('retries failed honours request with selected category', (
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

    final categories = <Object?>[];
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          if (options.path.endsWith('/pratibha')) {
            categories.add(options.queryParameters['category']);
            if (categories.length == 2) {
              handler.reject(DioException(requestOptions: options));
              return;
            }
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
          ChangeNotifierProvider(create: (_) => HonoursProvider()),
        ],
        child: const MaterialApp(home: HonoursScreen()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pratibha'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('शिक्षा'));
    await tester.pumpAndSettle();

    final retry = find.text('Retry');
    final empty = find.text('No talent found.');
    expect(find.text('Could not load honours.'), findsOneWidget);
    expect(empty, findsNothing);

    await tester.tap(retry);
    await tester.pumpAndSettle();

    expect(categories, [null, 'शिक्षा', 'शिक्षा']);
    expect(retry, findsNothing);
    expect(empty, findsOneWidget);
  });
}
