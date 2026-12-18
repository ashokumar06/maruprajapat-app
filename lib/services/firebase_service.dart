import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import '../config/env_config.dart';
import 'api_client.dart';

// Background message handler for Firebase Messaging
@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp();
}

class FirebaseService {
  static final FirebaseService _instance = FirebaseService._internal();
  factory FirebaseService() => _instance;
  FirebaseService._internal();

  late final FirebaseFirestore _firestore;
  late final FirebaseDatabase _realtimeDb;
  late final FirebaseMessaging _messaging;
  late final FirebaseAnalytics _analytics;
  StreamSubscription<String>? _tokenRefreshSub;
  int _tokenGeneration = 0;

  static const List<String> _topics = [
    'all_members',
    'all_users',
    'blood_requests',
  ];

  Future<void> init() async {
    // 1. Initialize Firebase Core
    await Firebase.initializeApp();

    // 2. Initialize Analytics
    _analytics = FirebaseAnalytics.instance;

    // 3. Initialize Firestore with Offline Caching enabled to optimize reads (Spark Plan limits)
    _firestore = FirebaseFirestore.instance;
    _firestore.settings = const Settings(
      persistenceEnabled: true,
      cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED,
    );

    // 4. Initialize Realtime Database with Offline Persistence
    final dbUrl = EnvConfig.firebaseDatabaseUrl;
    if (dbUrl.isNotEmpty) {
      _realtimeDb = FirebaseDatabase.instanceFor(
        app: Firebase.app(),
        databaseURL: dbUrl,
      );
    } else {
      _realtimeDb = FirebaseDatabase.instance;
    }
    // Enable offline persistence for RTDB to save read operations
    _realtimeDb.setPersistenceEnabled(true);
    _realtimeDb.setPersistenceCacheSizeBytes(10000000); // 10MB cache

    // 5. Initialize Firebase Cloud Messaging (FCM)
    _messaging = FirebaseMessaging.instance;
    await _setupMessaging();
  }

  // Getters for service instances
  FirebaseFirestore get firestore => _firestore;
  FirebaseDatabase get realtimeDb => _realtimeDb;
  FirebaseMessaging get messaging => _messaging;
  FirebaseAnalytics get analytics => _analytics;

  // Setup FCM
  Future<void> _setupMessaging() async {
    // Set background messaging handler
    FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);

    // Request permissions for push notifications (compliant with Google Play guidelines)
    NotificationSettings settings = await _messaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
      provisional: false,
    );

    if (kDebugMode) {
      debugPrint('Notification permission: ${settings.authorizationStatus}');
    }

    // Subscribe to common notification channels/topics
    if (settings.authorizationStatus == AuthorizationStatus.authorized) {
      for (final topic in _topics) {
        await _messaging.subscribeToTopic(topic);
      }
    }
  }

  // Re-subscribe after login when permission already granted. Never throws.
  Future<void> resubscribeToAllTopics() async {
    try {
      final settings = await _messaging.getNotificationSettings();
      if (settings.authorizationStatus != AuthorizationStatus.authorized) {
        return;
      }
      await Future.wait(_topics.map(_messaging.subscribeToTopic));
    } catch (e) {
      if (kDebugMode) {
        debugPrint('FCM resubscribe failed: $e');
      }
    }
  }

  // Unsubscribe from all topics on logout. Never throws.
  Future<void> unsubscribeFromAllTopics() async {
    Future<void> unsubscribe(String topic) async {
      try {
        await _messaging
            .unsubscribeFromTopic(topic)
            .timeout(const Duration(seconds: 5));
      } catch (e) {
        if (kDebugMode) {
          debugPrint('FCM unsubscribe "$topic" failed: $e');
        }
      }
    }

    await Future.wait(_topics.map(unsubscribe));
  }

  Future<void> _sendToken(String token, String uid) async {
    try {
      await ApiClient().dio.post(
        '/api/v1/auth/fcm-token',
        options: ApiClient.forUser(uid),
        data: {'token': token},
      );
    } catch (e) {
      if (kDebugMode) {
        debugPrint('FCM token upload failed: $e');
      }
    }
  }

  // Bind this device's FCM token to the signed-in user and follow rotations.
  // Call after the backend profile exists. Never throws.
  Future<void> bindTokenToUser(String uid) async {
    if (FirebaseAuth.instance.currentUser?.uid != uid) return;
    final generation = ++_tokenGeneration;
    bool active() => generation == _tokenGeneration &&
        FirebaseAuth.instance.currentUser?.uid == uid;
    final previous = _tokenRefreshSub;
    _tokenRefreshSub = null;
    try {
      await previous?.cancel();
      if (!active()) return;
      var refreshed = false;
      _tokenRefreshSub = _messaging.onTokenRefresh.listen(
        (token) {
          if (!active() || token.isEmpty) return;
          refreshed = true;
          unawaited(_sendToken(token, uid));
        },
        onError: (Object e) {
          if (kDebugMode) {
            debugPrint('FCM token refresh failed: $e');
          }
        },
      );
      final token = await _messaging.getToken();
      if (active() && !refreshed && token != null && token.isNotEmpty) {
        await _sendToken(token, uid);
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('FCM token bind failed: $e');
      }
    }
  }

  // Unbind on sign-out: stop rotation uploads, clear server copy, drop device
  // token. Must run before Firebase signOut (needs the ID token). Never throws.
  Future<void> unbindToken({String? expectedUid}) async {
    final uid = expectedUid ?? FirebaseAuth.instance.currentUser?.uid;
    if (FirebaseAuth.instance.currentUser?.uid != uid) return;
    final generation = ++_tokenGeneration;
    bool switched() => generation != _tokenGeneration ||
        FirebaseAuth.instance.currentUser?.uid != uid;
    final previous = _tokenRefreshSub;
    _tokenRefreshSub = null;
    await previous?.cancel();
    if (switched() || uid == null) return;
    try {
      await ApiClient()
          .dio
          .delete(
            '/api/v1/auth/fcm-token',
            options: ApiClient.forUser(uid),
          )
          .timeout(const Duration(seconds: 5));
    } catch (e) {
      if (kDebugMode) {
        debugPrint('FCM token clear failed: $e');
      }
    }
    if (switched()) return;
    try {
      await _messaging.deleteToken().timeout(const Duration(seconds: 5));
    } catch (e) {
      if (kDebugMode) {
        debugPrint('FCM deleteToken failed: $e');
      }
    }
  }

  // Optimize Firestore reads with cache-first option
  Future<DocumentSnapshot<Map<String, dynamic>>> getDocWithCache(
      String collection, String docId) async {
    try {
      // Attempt cache read first
      return await _firestore.collection(collection).doc(docId).get(
            const GetOptions(source: Source.cache),
          );
    } catch (_) {
      // Fallback to server if cache is empty or fails
      return await _firestore.collection(collection).doc(docId).get(
            const GetOptions(source: Source.server),
          );
    }
  }

  // Log Custom Analytics Events
  Future<void> logEvent(String name, Map<String, Object>? parameters) async {
    await _analytics.logEvent(name: name, parameters: parameters);
  }
}
