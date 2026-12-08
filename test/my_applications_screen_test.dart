import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart' show User;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maru_prajapat/models/user_model.dart';
import 'package:maru_prajapat/providers/auth_provider.dart';
import 'package:maru_prajapat/providers/membership_provider.dart';
import 'package:maru_prajapat/services/api_client.dart';
import 'package:maru_prajapat/services/auth_service.dart';
import 'package:maru_prajapat/views/profile/my_applications_screen.dart';
import 'package:provider/provider.dart';

class _AuthService implements AuthService {
  @override
  Stream<User?> get authStateChanges => const Stream<User?>.empty();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _AuthProvider extends AuthProvider {
  _AuthProvider() : super(authService: _AuthService());

  @override
  final currentUserModel = UserModel(
    id: 1,
    uid: 'test',
    fullName: 'Test',
    role: 'member',
  );
}

void main() {
  for (final cacheRequest in [false, true]) {
    testWidgets('Membership load retries with cached request: $cacheRequest', (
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

      final membership = MembershipProvider();
      addTearDown(membership.dispose);
      final requests = <Uri>[];
      final failingCall = cacheRequest ? 2 : 1;
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            requests.add(options.uri);
            if (requests.length == failingCall) {
              handler.reject(DioException(requestOptions: options));
              return;
            }
            handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: {
                  'success': true,
                  'items': [
                    if (requests.length < failingCall)
                      {'id': 1, 'status': 'pending'},
                  ],
                },
              ),
            );
          },
        ),
      );

      if (cacheRequest) {
        await tester.runAsync(membership.fetchMyRequests);
        expect(membership.latestRequest?.id, 1);
      }
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AuthProvider>(
              create: (_) => _AuthProvider(),
            ),
            ChangeNotifierProvider.value(value: membership),
          ],
          child: const MaterialApp(home: MyApplicationsScreen()),
        ),
      );
      await tester.pumpAndSettle();

      final retry = find.text('फिर से कोशिश करें');
      final empty = find.text('कोई सदस्यता आवेदन नहीं मिला');
      expect(find.text('सदस्यता आवेदन लोड नहीं हो सके।'), findsOneWidget);
      expect(find.text('लंबित (Pending)'), findsNothing);
      expect(empty, findsNothing);

      await tester.tap(retry);
      await tester.pumpAndSettle();

      expect(requests, hasLength(failingCall + 1));
      expect(requests.last.path, '/api/v1/memberships/my');
      expect(requests.last.queryParameters, {'page': '1', 'per_page': '5'});
      expect(requests.last, requests[failingCall - 1]);
      expect(retry, findsNothing);
      expect(empty, findsOneWidget);
    });
  }
}
