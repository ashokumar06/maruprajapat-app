import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../config/env_config.dart';

class ApiClient {
  static final ApiClient _instance = ApiClient._internal();
  late Dio dio;

  static Options forUser(String uid) => forViewer(uid);

  // Explicit null pins a guest request. Omitted key leaves auth unscoped.
  static Options forViewer(String? uid) => Options(extra: {'expectedUid': uid});

  factory ApiClient() {
    return _instance;
  }

  ApiClient._internal() {
    final String baseUrl = EnvConfig.apiUrl;

    dio = Dio(BaseOptions(
      baseUrl: baseUrl,
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 15),
      headers: {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      },
    ));

    dio.interceptors.add(InterceptorsWrapper(
      onRequest: (options, handler) async {
        final expectedUid = options.extra['expectedUid'];
        String? tokenUid;
        try {
          final user = FirebaseAuth.instance.currentUser;
          if (user != null) {
            final token = await user.getIdToken();
            if (token != null) {
              tokenUid = user.uid;
              options.headers['Authorization'] = 'Bearer $token';
            }
          }
        } catch (e) {
          // Ignore auth errors during request interception
        }
        if (options.extra.containsKey('expectedUid') &&
            (tokenUid != expectedUid ||
                FirebaseAuth.instance.currentUser?.uid != expectedUid)) {
          return handler.reject(DioException(
            requestOptions: options,
            type: DioExceptionType.cancel,
          ));
        }
        return handler.next(options);
      },
      onResponse: (response, handler) {
        return handler.next(response);
      },
      onError: (DioException e, handler) {
        return handler.next(e);
      },
    ));

    // Debug builds only: log API requests and responses. Headers are never
    // logged because they carry the Firebase ID token.
    if (kDebugMode) {
      dio.interceptors.add(buildApiLogInterceptor());
    }
  }
}

/// Builds the debug-only API log interceptor. Headers are disabled so the
/// Firebase bearer token is never printed.
@visibleForTesting
LogInterceptor buildApiLogInterceptor() => LogInterceptor(
      request: true,
      requestHeader: false,
      requestBody: true,
      responseHeader: false,
      responseBody: true,
      error: true,
      logPrint: (obj) => debugPrint(obj.toString()),
    );
