import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../services/auth_service.dart';
import '../services/api_client.dart';
import '../services/firebase_service.dart';
import '../models/user_model.dart';

class AuthProvider extends ChangeNotifier {
  final AuthService _authService;
  UserModel? _currentUserModel;
  bool _isLoading = false;
  String? _error;

  User? get firebaseUser => _authService.currentUser;
  UserModel? get currentUserModel => _currentUserModel;
  bool get isLoading => _isLoading;
  String? get error => _error;
  bool get isAuthenticated => firebaseUser != null;

  AuthProvider({AuthService? authService})
    : _authService = authService ?? AuthService() {
    _authService.authStateChanges.listen((User? user) {
      if (user != null) {
        if (_currentUserModel?.uid != user.uid) {
          _currentUserModel = null;
          notifyListeners();
        }
        unawaited(FirebaseService().resubscribeToAllTopics());
        _fetchUserProfile();
      } else {
        _currentUserModel = null;
        notifyListeners();
      }
    });
  }

  Future<void> signInWithGoogle() async {
    _setLoading(true);
    try {
      await _authService.signInWithGoogle();
      // _fetchUserProfile will be called by the authStateChanges listener
    } catch (e) {
      _setError(e.toString());
    } finally {
      _setLoading(false);
    }
  }

  Future<void> signInWithEmailPassword(String email, String password) async {
    _setLoading(true);
    try {
      await _authService.signInWithEmailPassword(email: email, password: password);
    } catch (e) {
      _setError(e.toString());
    } finally {
      _setLoading(false);
    }
  }

  Future<void> signUpWithEmailPassword(String email, String password) async {
    _setLoading(true);
    try {
      await _authService.signUpWithEmailPassword(email: email, password: password);
    } catch (e) {
      _setError(e.toString());
    } finally {
      _setLoading(false);
    }
  }

  Future<void> signInAnonymously() async {
    _setLoading(true);
    try {
      await _authService.signInAnonymously();
    } catch (e) {
      _setError(e.toString());
    } finally {
      _setLoading(false);
    }
  }

  String? _signingOutUid;

  Future<void> signOut() async {
    final uid = firebaseUser?.uid;
    if (uid == null || _signingOutUid == uid) return;
    _signingOutUid = uid;
    _setLoading(true);
    try {
      await FirebaseService().unsubscribeFromAllTopics();
      if (firebaseUser?.uid != uid) return;
      await FirebaseService().unbindToken(expectedUid: uid);
      if (firebaseUser?.uid != uid) return;
      await _authService.signOut();
    } catch (e) {
      _setError(e.toString());
    } finally {
      if (_signingOutUid == uid) _signingOutUid = null;
      _setLoading(false);
    }
  }

  /// Deletes the account on the server, then signs out locally.
  /// Returns false (and sets [error]) if the server call fails.
  Future<bool> deleteAccount(String uid) async {
    if (_isLoading || firebaseUser?.uid != uid) return false;
    _setLoading(true);
    try {
      await ApiClient().dio.delete(
        '/api/v1/auth/me',
        options: ApiClient.forUser(uid),
      );
    } catch (e) {
      if (firebaseUser?.uid == uid) {
        _setError('खाता हटाया नहीं जा सका, फिर से प्रयास करें');
      }
      _setLoading(false);
      return false;
    }
    _signingOutUid = uid;
    try {
      if (firebaseUser?.uid != uid) return true;
      await FirebaseService().unsubscribeFromAllTopics();
      if (firebaseUser?.uid != uid) return true;
      await FirebaseService().unbindToken(expectedUid: uid);
      if (firebaseUser?.uid != uid) return true;
      await _authService.signOut();
    } catch (e) {
      if (kDebugMode) {
        debugPrint('Post-delete sign-out failed: $e');
      }
    } finally {
      if (_signingOutUid == uid) _signingOutUid = null;
      _setLoading(false);
    }
    return true;
  }

  // Bumped by each refresh and each applied profile load/update so a slow refresh cannot overwrite newer data.
  int _profileGeneration = 0;

  /// Re-reads /auth/me for the signed-in user. Never registers; on failure the
  /// current profile and [error] stay as they are.
  Future<void> refreshProfile() async {
    final uid = firebaseUser?.uid;
    if (uid == null || _signingOutUid == uid || _currentUserModel == null) return;
    final generation = ++_profileGeneration;
    try {
      final response = await ApiClient().dio.get('/api/v1/auth/me', options: ApiClient.forUser(uid));
      if (generation != _profileGeneration) return;
      if (firebaseUser?.uid != uid || _signingOutUid == uid) return;
      if (response.statusCode != 200) return;
      _currentUserModel = UserModel.fromJson(response.data, uid);
      notifyListeners();
    } catch (e) {
      if (kDebugMode) {
        debugPrint('Profile refresh failed; keeping current profile.');
      }
    }
  }

  Future<void> _fetchUserProfile() async {
    final user = firebaseUser;
    if (user == null) return;
    final uid = user.uid;
    try {
      // Calling our FastAPI backend to get the user's profile
      final response = await ApiClient().dio.get('/api/v1/auth/me', options: ApiClient.forUser(uid));
      if (firebaseUser?.uid != uid || _signingOutUid == uid) return;
      if (response.statusCode == 200) {
        _profileGeneration++;
        _currentUserModel = UserModel.fromJson(response.data, uid);
        _error = null;
        unawaited(FirebaseService().bindTokenToUser(uid));
      }
    } catch (_) {
      if (firebaseUser?.uid != uid || _signingOutUid == uid) return;
      if (kDebugMode) {
        debugPrint('Profile fetch failed. Attempting registration.');
      }
      // If the backend doesn't have the user yet, register them
      try {
        final registerResponse = await ApiClient().dio.post('/api/v1/auth/register', options: ApiClient.forUser(uid), data: {
          'firebase_uid': uid,
          'email': user.email ?? '',
          'full_name': user.displayName ?? '',
          'phone': user.phoneNumber ?? '',
        });
        
        if (firebaseUser?.uid != uid || _signingOutUid == uid) return;
        if (registerResponse.statusCode == 201 || registerResponse.statusCode == 200) {
          _profileGeneration++;
          _currentUserModel = UserModel.fromJson(registerResponse.data, uid);
          _error = null;
          unawaited(FirebaseService().bindTokenToUser(uid));
        }
      } catch (_) {
        if (firebaseUser?.uid != uid || _signingOutUid == uid) return;
        _error = 'Failed to load or register user profile.';
        if (kDebugMode) {
          debugPrint('Profile registration failed.');
        }
      }
    }
    notifyListeners();
  }

  Future<void> updateProfile(Map<String, dynamic> data, {required String uid}) async {
    if (firebaseUser?.uid != uid) return;
    final response = await ApiClient().dio.patch(
      '/api/v1/auth/me', data: data, options: ApiClient.forUser(uid),
    );
    if (firebaseUser?.uid != uid) return;
    if (response.statusCode == 200) {
      _profileGeneration++;
      _currentUserModel = UserModel.fromJson(response.data, uid);
      notifyListeners();
    } else {
      throw Exception('प्रोफाइल अपडेट करने में विफल');
    }
  }

  void _setLoading(bool value) {
    _isLoading = value;
    notifyListeners();
  }

  void _setError(String message) {
    _error = message;
    notifyListeners();
  }
}
