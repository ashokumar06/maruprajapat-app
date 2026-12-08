import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maru_prajapat/services/api_client.dart';
import 'package:maru_prajapat/views/home/event_list_widget.dart';

void main() {
  testWidgets('empty events message matches the selected tab', (tester) async {
    final client = ApiClient();
    final originalDio = client.dio;
    final dio = Dio();
    client.dio = dio;
    addTearDown(() {
      client.dio = originalDio;
      dio.close();
    });

    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) {
          expect(request.path, '/api/v1/events/');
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
    expect(find.text('कोई आगामी कार्यक्रम नहीं है।'), findsOneWidget);

    await tester.tap(find.text('बीते कार्यक्रम'));
    await tester.pumpAndSettle();
    expect(find.text('कोई बीते कार्यक्रम नहीं हैं।'), findsOneWidget);
  });
}
