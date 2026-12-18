import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maru_prajapat/providers/complaint_provider.dart';
import 'package:maru_prajapat/services/api_client.dart';

void main() {
  for (final admin in [false, true]) {
    test('ignores superseded complaint requests (admin: $admin)', () async {
      final client = ApiClient();
      final originalDio = client.dio;
      final dio = Dio();
      final provider = ComplaintProvider();
      addTearDown(() {
        client.dio = originalDio;
        dio.close();
        provider.dispose();
      });
      client.dio = dio;

      final requests = {
        for (final status in ['open', 'assigned', 'closed'])
          status: Completer<void Function(int?)>(),
      };
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            final status = options.uri.queryParameters['status'];
            requests[status]!.complete((id) {
              if (id == null) {
                handler.reject(DioException(requestOptions: options));
                return;
              }
              handler.resolve(
                Response(
                  requestOptions: options,
                  statusCode: 200,
                  data: {
                    'items': [
                      {'id': id, 'user_id': 1, 'status': status},
                    ],
                  },
                ),
              );
            });
          },
        ),
      );

      final fetch = admin
          ? provider.fetchAllComplaints
          : provider.fetchMyComplaints;
      final oldSuccess = fetch(uid: 'test-uid', status: 'open');
      final oldFailure = fetch(uid: 'test-uid', status: 'assigned');
      final latest = fetch(uid: 'test-uid', status: 'closed');

      (await requests['assigned']!.future)(null);
      await oldFailure;
      expect(provider.isLoading, isTrue);
      expect(provider.error, isNull);

      (await requests['closed']!.future)(3);
      await latest;
      (await requests['open']!.future)(1);
      await oldSuccess;

      final complaints = admin ? provider.allComplaints : provider.myComplaints;
      expect(complaints.single.id, 3);
      expect(provider.isLoading, isFalse);
      expect(provider.error, isNull);
    });
  }
}
