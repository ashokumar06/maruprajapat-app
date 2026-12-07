import 'package:flutter_test/flutter_test.dart';
import 'package:maru_prajapat/services/api_client.dart';

void main() {
  test('API log interceptor never logs headers', () {
    final interceptor = buildApiLogInterceptor();
    expect(interceptor.requestHeader, isFalse);
    expect(interceptor.responseHeader, isFalse);
  });
}
