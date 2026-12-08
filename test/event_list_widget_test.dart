import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maru_prajapat/services/api_client.dart';
import 'package:maru_prajapat/views/home/event_list_widget.dart';

void main() {
  testWidgets('initial failure can be retried and empty message follows tab', (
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

    var failFirstRequest = true;
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) {
          expect(request.path, '/api/v1/events/');
          if (failFirstRequest) {
            failFirstRequest = false;
            handler.reject(DioException(requestOptions: request));
            return;
          }
          handler.resolve(
            Response(
              requestOptions: request,
              statusCode: 200,
              data: {'items': []},
            ),
          );
        },
      ),
    );

    await tester.pumpWidget(
      const MaterialApp(home: EventListWidget(canCreate: false)),
    );
    await tester.pumpAndSettle();
    expect(find.text('कार्यक्रम लोड करने में विफल'), findsOneWidget);
    await tester.tap(find.text('पुनः प्रयास करें'));
    await tester.pumpAndSettle();
    expect(find.text('कोई आगामी कार्यक्रम नहीं है।'), findsOneWidget);

    await tester.tap(find.text('बीते कार्यक्रम'));
    await tester.pumpAndSettle();
    expect(find.text('कोई बीते कार्यक्रम नहीं हैं।'), findsOneWidget);
  });

  testWidgets('event refresh failure retains cards and can be retried', (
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

    var requestCount = 0;
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) {
          requestCount++;
          if (requestCount == 2) {
            handler.reject(DioException(requestOptions: request));
            return;
          }
          handler.resolve(
            Response(
              requestOptions: request,
              statusCode: 200,
              data: {
                'items': [
                  {
                    'id': 1,
                    'title': requestCount == 1
                        ? 'Cached event'
                        : 'Updated event',
                    'start_date': DateTime.now()
                        .add(const Duration(days: 2))
                        .toIso8601String(),
                  },
                ],
              },
            ),
          );
        },
      ),
    );

    await tester.pumpWidget(
      const MaterialApp(home: EventListWidget(canCreate: false)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Cached event'), findsOneWidget);

    await tester.drag(find.byType(RefreshIndicator), const Offset(0, 320));
    await tester.pumpAndSettle();
    expect(requestCount, 2);
    expect(find.text('Cached event'), findsOneWidget);
    expect(find.text('कार्यक्रम लोड करने में विफल'), findsOneWidget);

    await tester.tap(find.text('पुनः प्रयास करें'));
    await tester.pumpAndSettle();
    expect(requestCount, 3);
    expect(find.text('Updated event'), findsOneWidget);
    expect(find.text('Cached event'), findsNothing);
    expect(find.text('कार्यक्रम लोड करने में विफल'), findsNothing);
  });
}
