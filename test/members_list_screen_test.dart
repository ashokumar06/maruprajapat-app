import 'package:firebase_auth/firebase_auth.dart' show User;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maru_prajapat/providers/auth_provider.dart';
import 'package:maru_prajapat/services/auth_service.dart';
import 'package:maru_prajapat/views/home/members_list_screen.dart';
import 'package:provider/provider.dart';

class _AnonymousUser implements User {
  @override
  bool get isAnonymous => true;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _AnonymousAuthService implements AuthService {
  @override
  User get currentUser => _AnonymousUser();

  @override
  Stream<User?> get authStateChanges => const Stream<User?>.empty();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('Anonymous guests see sign-in guidance instead of the directory', (
    tester,
  ) async {
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => AuthProvider(authService: _AnonymousAuthService()),
        child: const MaterialApp(home: MembersListScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Sign in to view the member directory.'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(find.byType(SnackBar), findsNothing);
  });
}
