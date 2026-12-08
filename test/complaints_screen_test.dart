import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart' show User;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maru_prajapat/models/user_model.dart';
import 'package:maru_prajapat/providers/auth_provider.dart';
import 'package:maru_prajapat/providers/complaint_provider.dart';
import 'package:maru_prajapat/services/api_client.dart';
import 'package:maru_prajapat/services/auth_service.dart';
import 'package:maru_prajapat/views/home/complaints_screen.dart';
import 'package:provider/provider.dart';

class _AuthService implements AuthService {
  @override
  Stream<User?> get authStateChanges => const Stream<User?>.empty();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _AuthProvider extends AuthProvider {
  _AuthProvider(String role)
    : currentUserModel = UserModel(
        id: 1,
        uid: 'test',
        fullName: 'Test',
        role: role,
      ),
      super(authService: _AuthService());

  @override
  final UserModel currentUserModel;
}

void main() {
  for (final role in ['member', 'admin']) {
    testWidgets('$role retries complaint load with selected status', (
      tester,
    ) async {
      final client = ApiClient();
      final originalDio = client.dio;
      final dio = Dio();
      client.dio = dio;
      addTearDown(() {
        client.dio = originalDio;
        dio.close();
      });

      final requests = <Uri>[];
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            requests.add(options.uri);
            if (requests.length == 2) {
              handler.reject(DioException(requestOptions: options));
              return;
            }
            handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: {'items': []},
              ),
            );
          },
        ),
      );

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AuthProvider>(
              create: (_) => _AuthProvider(role),
            ),
            ChangeNotifierProvider(create: (_) => ComplaintProvider()),
          ],
          child: const MaterialApp(home: ComplaintsScreen()),
        ),
      );
      await tester.pumpAndSettle();

      final empty = find.text('No complaints found');
      expect(empty, findsOneWidget);
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.text('Could not load complaints.'), findsOneWidget);
      expect(empty, findsNothing);
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      expect(requests, hasLength(3));
      expect(
        requests.last.path,
        role == 'admin' ? '/api/v1/complaints/' : '/api/v1/complaints/my',
      );
      expect(requests.last.queryParameters['status'], 'open');
      expect(requests.last, requests[1]);
      expect(find.text('Retry'), findsNothing);
      expect(empty, findsOneWidget);
    });
  }
}
