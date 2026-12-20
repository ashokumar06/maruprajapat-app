import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';
import 'config/theme_config.dart';
import 'services/push_routes.dart';
import 'services/firebase_service.dart';
import 'providers/auth_provider.dart';
import 'providers/home_provider.dart';
import 'providers/explore_provider.dart';
import 'providers/forms_provider.dart';
import 'providers/news_provider.dart';
import 'providers/honours_provider.dart';
import 'providers/membership_provider.dart';
import 'providers/complaint_provider.dart';
import 'providers/scholarship_provider.dart';
import 'providers/blood_request_provider.dart';
import 'providers/temple_provider.dart';
import 'views/auth/login_screen.dart';
import 'views/main/main_shell.dart';
import 'views/news/post_detail_screen.dart';

final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

void main() async {
  // Ensure Flutter engine is initialized
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize Firebase, Firestore caching, RTDB persistence, and FCM permissions
  await FirebaseService().init();

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthProvider()),
        ChangeNotifierProvider(create: (_) => HomeProvider()),
        ChangeNotifierProvider(create: (_) => ExploreProvider()),
        ChangeNotifierProvider(create: (_) => FormsProvider()),
        ChangeNotifierProvider(create: (_) => NewsProvider()),
        ChangeNotifierProvider(create: (_) => HonoursProvider()),
        ChangeNotifierProxyProvider<AuthProvider, MembershipProvider>(
          create: (_) => MembershipProvider(),
          update: (_, auth, provider) => provider!..bindUser(auth.firebaseUser?.uid),
        ),
        ChangeNotifierProvider(create: (_) => ComplaintProvider()),
        ChangeNotifierProxyProvider<AuthProvider, ScholarshipProvider>(
          create: (_) => ScholarshipProvider(),
          update: (_, auth, provider) => provider!..bindUser(auth.firebaseUser?.uid),
        ),
        ChangeNotifierProxyProvider<AuthProvider, BloodRequestProvider>(
          create: (_) => BloodRequestProvider(),
          update: (_, auth, provider) => provider!..bindUser(auth.firebaseUser?.uid),
        ),
        ChangeNotifierProvider(create: (_) => TempleProvider()),
      ],
      child: const MyApp(),
    ),
  );
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  static void setLocale(BuildContext context, Locale newLocale) {
    _MyAppState? state = context.findAncestorStateOfType<_MyAppState>();
    state?.changeLocale(newLocale);
  }

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> with WidgetsBindingObserver {
  static const _channel = MethodChannel('com.avirastra.maruprajapat/deeplink');
  Locale _locale = const Locale('hi', '');
  static const _resumeRefreshInterval = Duration(seconds: 60);
  StreamSubscription<RemoteMessage>? _pushOpenSub;
  StreamSubscription<RemoteMessage>? _pushForegroundSub;
  DateTime? _lastProfileRefresh;

  void changeLocale(Locale locale) {
    setState(() {
      _locale = locale;
    });
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initDeepLinks();
    _initPushTaps();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pushOpenSub?.cancel();
    _pushForegroundSub?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    final last = _lastProfileRefresh;
    if (last != null &&
        DateTime.now().difference(last) < _resumeRefreshInterval) {
      return;
    }
    _refreshProfile();
  }

  void _refreshProfile() {
    if (!mounted) return;
    _lastProfileRefresh = DateTime.now();
    unawaited(context.read<AuthProvider>().refreshProfile());
  }

  /// Role/membership pushes only trigger a re-read; the role comes from the server.
  void _refreshProfileForPush(RemoteMessage message) {
    final type = message.data['type'];
    if (type == 'membership_status' || type == 'role_update') _refreshProfile();
  }

  void _initPushTaps() async {
    _pushForegroundSub =
        FirebaseMessaging.onMessage.listen(_refreshProfileForPush);
    _pushOpenSub = FirebaseMessaging.onMessageOpenedApp.listen(_handlePushTap);
    try {
      final initial = await FirebaseMessaging.instance.getInitialMessage();
      if (initial != null) _handlePushTap(initial);
    } catch (e) {
      debugPrint('Failed to get initial push message: $e');
    }
  }

  void _handlePushTap(RemoteMessage message) {
    _refreshProfileForPush(message);
    final target = routeForPayload(message.data);
    if (target == null) return;
    final screen = target;
    // Delay so MaterialApp and Navigator are mounted on cold start
    Future.delayed(const Duration(milliseconds: 1000), () {
      navigatorKey.currentState?.push(
        MaterialPageRoute(builder: (_) => screen),
      );
    });
  }

  void _initDeepLinks() async {
    // 1. Listen for warm starts / onNewIntent links
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onDeepLink') {
        final link = call.arguments as String?;
        if (link != null) {
          _handleDeepLink(link);
        }
      }
    });

    // 2. Check for cold start / initialLink
    try {
      final String? initialLink = await _channel.invokeMethod('getInitialLink');
      if (initialLink != null) {
        _handleDeepLink(initialLink);
      }
    } catch (e) {
      print('Failed to get initial deep link: $e');
    }
  }

  void _handleDeepLink(String link) {
    try {
      final uri = Uri.parse(link);
      if (uri.scheme == 'maruprajapat' && uri.host == 'posts') {
        final segments = uri.pathSegments;
        if (segments.isNotEmpty) {
          final postId = int.tryParse(segments.first);
          if (postId != null) {
            // Delay navigation slightly to ensure MaterialApp is mounted and Navigator is ready
            Future.delayed(const Duration(milliseconds: 1000), () {
              navigatorKey.currentState?.push(
                MaterialPageRoute(
                  builder: (_) => PostDetailScreen(postId: postId),
                ),
              );
            });
          }
        }
      }
    } catch (e) {
      print('Error parsing deep link: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: navigatorKey,
      title: 'मारू प्रजापत',
      locale: _locale,
      supportedLocales: const [
        Locale('hi', ''), // Hindi
        Locale('en', ''), // English
      ],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: ThemeConfig.lightTheme,
      home: Consumer<AuthProvider>(
        builder: (context, authProvider, _) {
          if (authProvider.isAuthenticated) {
            return const MainShell();
          }
          return const LoginScreen();
        },
      ),
    );
  }
}
