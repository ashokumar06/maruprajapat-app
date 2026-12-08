import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maru_prajapat/services/api_client.dart';
import 'package:maru_prajapat/views/home/all_people_screen.dart';

void main() {
  testWidgets('only active directory search updates results', (tester) async {
    final client = ApiClient();
    final originalDio = client.dio;
    final dio = Dio();
    client.dio = dio;
    addTearDown(() {
      client.dio = originalDio;
      dio.close();
    });

    final requests = <RequestOptions>[];
    final handlers = <RequestInterceptorHandler>[];
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) {
          requests.add(request);
          handlers.add(handler);
        },
      ),
    );

    void complete(int index, String name, {int totalPages = 1, int count = 1}) {
      handlers[index].resolve(
        Response(
          requestOptions: requests[index],
          statusCode: 200,
          data: {
            'success': true,
            'total_pages': totalPages,
            'items': [
              for (var row = 0; row < count; row++)
                {'id': index * 20 + row + 1, 'full_name': '$name $row'},
            ],
          },
        ),
      );
    }

    await tester.pumpWidget(const MaterialApp(home: AllPeopleScreen()));
    await tester.pump();
    final searchField = find.byType(TextField);
    await tester.enterText(searchField, 'Old');
    await tester.pump();
    await tester.enterText(searchField, 'Current');
    await tester.pump();
    expect(requests[2].queryParameters, {
      'page': 1,
      'per_page': 20,
      'search': 'Current',
    });

    handlers[1].reject(DioException(requestOptions: requests[1]));
    await tester.pump();
    expect(find.byType(SnackBar), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    complete(2, 'Current member', totalPages: 2, count: 20);
    await tester.pump();
    complete(0, 'Stale member');
    await tester.pump();
    expect(find.text('Current member 0'), findsOneWidget);
    expect(find.text('Stale member 0'), findsNothing);

    for (var attempt = 0; attempt < 10 && requests.length < 4; attempt++) {
      final position = tester
          .widget<ListView>(find.byType(ListView))
          .controller!
          .position;
      position.jumpTo(position.maxScrollExtent);
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(requests, hasLength(4));
    expect(requests[3].queryParameters, {
      'page': 2,
      'per_page': 20,
      'search': 'Current',
    });
    complete(3, 'Next page member');
    await tester.pumpAndSettle();

    await tester.enterText(searchField, 'Dispose');
    await tester.pump();
    await tester.pumpWidget(const SizedBox.shrink());
    complete(4, 'Disposed member');
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
