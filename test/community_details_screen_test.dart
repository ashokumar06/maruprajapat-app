import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maru_prajapat/services/api_client.dart';
import 'package:maru_prajapat/views/home/community_details_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('retries a failed community posts request', (tester) async {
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
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          switch (options.path) {
            case '/api/v1/communities/42':
              handler.resolve(
                Response(
                  requestOptions: options,
                  data: {'name': 'Test community', 'is_approved': true},
                ),
              );
            case '/api/v1/communities/42/posts':
              if (++attempts == 1) {
                handler.reject(DioException(requestOptions: options));
              } else {
                handler.resolve(
                  Response(requestOptions: options, data: {'items': []}),
                );
              }
            default:
              handler.reject(DioException(requestOptions: options));
          }
        },
      ),
    );

    await tester.pumpWidget(
      const MaterialApp(home: CommunityDetailsScreen(communityId: 42)),
    );
    await tester.pumpAndSettle();

    final failure = find.text('Could not load community posts.');
    final empty = find.text('No posts inside this community yet.');
    expect(failure, findsOneWidget);
    expect(empty, findsNothing);

    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(attempts, 2);
    expect(failure, findsNothing);
    expect(find.text('Retry'), findsNothing);
    expect(empty, findsOneWidget);
  });
}
