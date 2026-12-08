import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maru_prajapat/services/api_client.dart';
import 'package:maru_prajapat/views/home/notices_screen.dart';

void main() {
  late Dio dio;

  setUp(() {
    final client = ApiClient();
    final originalDio = client.dio;
    dio = Dio();
    client.dio = dio;
    addTearDown(() {
      client.dio = originalDio;
      dio.close();
    });
  });

  testWidgets('retries failed pages and keeps loaded notices', (tester) async {
    final pages = <int>[];
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) {
          expect(request.path, '/api/v1/notices/');
          final page = request.queryParameters['page'] as int;
          final retry = pages.contains(page);
          pages.add(page);
          if (!retry) {
            handler.reject(DioException(requestOptions: request));
            return;
          }
          handler.resolve(
            Response(
              requestOptions: request,
              data: {
                'success': true,
                'items': [
                  {'id': page, 'title': 'Notice $page', 'content': 'Update'},
                ],
                'total_pages': 2,
              },
            ),
          );
        },
      ),
    );

    await tester.pumpWidget(const MaterialApp(home: NoticesScreen()));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('Could not load notices.'), findsOneWidget);

    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Notice 1'), findsOneWidget);

    await tester.tap(find.text('Load more'));
    await tester.pumpAndSettle();
    expect(find.text('Notice 1'), findsOneWidget);
    expect(find.text('Could not load notices.'), findsOneWidget);

    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(pages, [1, 1, 2, 2]);
    expect(find.text('Notice 1'), findsOneWidget);
    expect(find.text('Notice 2'), findsOneWidget);
    expect(find.text('Load more'), findsNothing);
  });

  testWidgets('shows empty state after successful empty response', (
    tester,
  ) async {
    dio.options.baseUrl = 'http://127.0.0.1:8000/api/v1/';
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) {
          expect(request.uri.path, '/api/v1/notices/');
          handler.resolve(
            Response(
              requestOptions: request,
              data: {'success': true, 'items': [], 'total_pages': 0},
            ),
          );
        },
      ),
    );

    await tester.pumpWidget(const MaterialApp(home: NoticesScreen()));
    await tester.pumpAndSettle();
    expect(find.text('No notices yet.'), findsOneWidget);
    expect(find.byType(Card), findsNothing);
  });
}
