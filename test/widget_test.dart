import 'package:firebase_auth/firebase_auth.dart' show User;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maru_prajapat/main.dart';
import 'package:maru_prajapat/providers/auth_provider.dart';
import 'package:maru_prajapat/services/auth_service.dart';
import 'package:maru_prajapat/views/auth/login_screen.dart';
import 'package:provider/provider.dart';

class _SignedOutAuthService implements AuthService {
  @override
  User? get currentUser => null;

  @override
  Stream<User?> get authStateChanges => const Stream<User?>.empty();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('Signed-out app opens the login screen', (tester) async {
    const channel = MethodChannel('com.avirastra.maruprajapat/deeplink');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async => null);
    addTearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
      channel.setMethodCallHandler(null);
    });

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => AuthProvider(authService: _SignedOutAuthService()),
        child: const MyApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(LoginScreen), findsOneWidget);
  });
}
