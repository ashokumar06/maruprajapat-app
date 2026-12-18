import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

/// Keep an owner route tied to the account that opened it.
mixin BusinessOwner<T extends StatefulWidget> on State<T> {
  final _accounts = FirebaseAuth.instance.authStateChanges();
  final _openingUid = FirebaseAuth.instance.currentUser?.uid;

  String? get ownerUid => _openingUid;

  bool get isOwner =>
      mounted &&
      ownerUid != null &&
      FirebaseAuth.instance.currentUser?.uid == ownerUid;

  @override
  Widget build(BuildContext context) => StreamBuilder<User?>(
    stream: _accounts,
    initialData: FirebaseAuth.instance.currentUser,
    builder: (context, snapshot) {
      if (isOwner && snapshot.data?.uid == ownerUid) {
        return buildOwnerView(context);
      }
      final english = Localizations.localeOf(context).languageCode == 'en';
      return Scaffold(
        appBar: AppBar(),
        body: Center(
          child: Text(
            english
                ? 'Account changed. Reopen this screen.'
                : 'खाता बदल गया है। यह स्क्रीन फिर से खोलें।',
          ),
        ),
      );
    },
  );

  Widget buildOwnerView(BuildContext context);
}
