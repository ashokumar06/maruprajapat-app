import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maru_prajapat/services/api_client.dart';
import 'package:maru_prajapat/views/home/community_screen.dart';

void main() {
  testWidgets('community stats retry until counts are available', (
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

    final requests = <String>[];
    final pending = <RequestInterceptorHandler>[];
    final options = <RequestOptions>[];
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) {
          requests.add(request.path);
          pending.add(handler);
          options.add(request);
        },
      ),
    );

    await tester.pumpWidget(const MaterialApp(home: CommunityScreen()));
    await tester.pump(const Duration(milliseconds: 1));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('4.2K+'), findsNothing);

    pending[0].reject(DioException(requestOptions: options[0]));
    await tester.pumpAndSettle();
    final retry = find.text('Retry');
    final error = find.text('Could not load community statistics.');
    expect(error, findsOneWidget);
    expect(find.text('4200'), findsNothing);

    await tester.tap(retry);
    await tester.pump(const Duration(milliseconds: 1));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(error, findsNothing);

    pending[1].resolve(
      Response(requestOptions: options[1], data: {'success': false}),
    );
    await tester.pumpAndSettle();
    expect(error, findsOneWidget);

    await tester.tap(retry);
    await tester.pump(const Duration(milliseconds: 1));
    pending[2].resolve(
      Response(
        requestOptions: options[2],
        data: {
          'success': true,
          'total_members': 37,
          'total_villages': 4,
          'total_districts': 2,
          'total_educated': 12,
          'total_businesses': 0,
          'total_social_workers': 10,
        },
      ),
    );
    await tester.pumpAndSettle();
    expect(requests, List.filled(3, '/api/v1/users/community-stats'));
    expect(find.text('37'), findsOneWidget);
    expect(find.text('0'), findsOneWidget);
    expect(retry, findsNothing);
    expect(
      find.text('Samaj Introduction', skipOffstage: false),
      findsOneWidget,
    );
  });
}
