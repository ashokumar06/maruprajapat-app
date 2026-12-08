import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maru_prajapat/providers/forms_provider.dart';
import 'package:maru_prajapat/services/api_client.dart';
import 'package:maru_prajapat/views/forms/forms_screen.dart';
import 'package:provider/provider.dart';

void main() {
  testWidgets('shows load failure and retries to an empty result', (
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

    var attempts = 0;
    final firstResponse = Completer<void>();
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          attempts++;
          if (attempts == 1) {
            await firstResponse.future;
            handler.reject(DioException(requestOptions: options));
            return;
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
      ChangeNotifierProvider(
        create: (_) => FormsProvider(),
        child: const MaterialApp(home: FormsScreen()),
      ),
    );
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    firstResponse.complete();
    await tester.pumpAndSettle();

    final retry = find.text('फिर से कोशिश करें');
    final empty = find.text('कोई फॉर्म उपलब्ध नहीं है।');
    expect(find.text('फॉर्म लोड नहीं हो सके।'), findsOneWidget);
    expect(empty, findsNothing);

    await tester.tap(retry);
    await tester.pumpAndSettle();

    expect(attempts, 2);
    expect(retry, findsNothing);
    expect(empty, findsOneWidget);
  });
}
