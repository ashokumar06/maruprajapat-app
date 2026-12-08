import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maru_prajapat/services/api_client.dart';
import 'package:maru_prajapat/views/home/community_members_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late Dio dio;
  const screen = MaterialApp(home: CommunityMembersScreen(communityId: 42));
  const endpoint = '/api/v1/communities/42/members';

  setUp(() {
    final client = ApiClient();
    final originalDio = client.dio;
    dio = Dio();
    client.dio = dio;
    SharedPreferences.setMockInitialValues({});
    addTearDown(() {
      client.dio = originalDio;
      dio.close();
    });
  });

  testWidgets('uncached failure retries and shows successful empty state', (
    tester,
  ) async {
    final requests = <String>[];
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) {
          requests.add(request.path);
          if (requests.length == 1) {
            handler.reject(DioException(requestOptions: request));
            return;
          }
          handler.resolve(
            Response(requestOptions: request, data: {'items': []}),
          );
        },
      ),
    );

    await tester.pumpWidget(screen);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('Could not load members.'), findsOneWidget);
    expect(find.text('No members found'), findsNothing);

    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(requests, [endpoint, endpoint]);
    expect(find.text('No members found'), findsOneWidget);
    expect(find.text('Retry'), findsNothing);
  });

  testWidgets('failed refresh leaves cached members visible', (tester) async {
    SharedPreferences.setMockInitialValues({
      'community_members_42': '[{"user_name":"Cached Member","role":"member"}]',
    });
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) {
          expect(request.path, endpoint);
          handler.reject(DioException(requestOptions: request));
        },
      ),
    );

    await tester.pumpWidget(screen);
    await tester.pumpAndSettle();
    expect(find.text('Cached Member'), findsOneWidget);
    expect(find.text('No members found'), findsNothing);
  });
}
