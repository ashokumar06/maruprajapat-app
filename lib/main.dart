import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';
import 'config/theme_config.dart';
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
import 'views/home/notice_detail_screen.dart';
import 'views/home/notices_screen.dart';
import 'views/home/schemes_screen.dart';
import 'views/news/post_detail_screen.dart';
import 'views/profile/content_reports_screen.dart';
import 'views/profile/my_applications_screen.dart';
import 'views/profile/my_businesses_screen.dart';
import 'views/blood/blood_requests_screen.dart';
import 'views/forms/forms_screen.dart';
import 'views/home/complaints_screen.dart';
import 'views/home/complaint_detail_screen.dart';
import 'views/home/events_screen.dart';
import 'views/home/community_screen.dart';
import 'views/home/community_details_screen.dart';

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
        ChangeNotifierProvider(create: (_) => MembershipProvider()),
        ChangeNotifierProvider(create: (_) => ComplaintProvider()),
        ChangeNotifierProvider(create: (_) => ScholarshipProvider()),
        ChangeNotifierProvider(create: (_) => BloodRequestProvider()),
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

class _MyAppState extends State<MyApp> {
  static const _channel = MethodChannel('com.avirastra.maruprajapat/deeplink');
  Locale _locale = const Locale('hi', '');
  StreamSubscription<RemoteMessage>? _pushOpenSub;

  void changeLocale(Locale locale) {
    setState(() {
      _locale = locale;
    });
  }

  @override
  void initState() {
    super.initState();
    _initDeepLinks();
    _initPushTaps();
  }

  @override
  void dispose() {
    _pushOpenSub?.cancel();
    super.dispose();
  }

  void _initPushTaps() async {
    _pushOpenSub = FirebaseMessaging.onMessageOpenedApp.listen(_handlePushTap);
    try {
      final initial = await FirebaseMessaging.instance.getInitialMessage();
      if (initial != null) _handlePushTap(initial);
    } catch (e) {
      debugPrint('Failed to get initial push message: $e');
    }
  }

  void _handlePushTap(RemoteMessage message) {
    final data = message.data;
    Widget? target;
    switch (data['type']) {
      case 'scholarship_status':
        target = const MyApplicationsScreen();
      case 'notice':
        final noticeId =
            int.tryParse('${data['notice_id'] ?? data['id'] ?? ''}');
        target = noticeId == null
            ? const NoticesScreen()
            : NoticeDetailScreen(noticeId: noticeId);
      case 'scholarship':
        final id = int.tryParse('${data['scholarship_id'] ?? data['id'] ?? ''}');
        target = SchemesScreen(focusScholarshipId: id);
      case 'membership_status':
        target = const MyApplicationsScreen();
      case 'blood_request':
        target = const BloodRequestsScreen();
      case 'post':
        final postId = int.tryParse('${data['post_id'] ?? data['id'] ?? ''}');
        if (postId != null) target = PostDetailScreen(postId: postId);
      case 'form':
        // FormDetailScreen needs a title the payload lacks; open the list.
        target = const FormsScreen();
      case 'complaint_status':
        final complaintId =
            int.tryParse('${data['complaint_id'] ?? data['id'] ?? ''}');
        target = complaintId == null
            ? const ComplaintsScreen()
            : ComplaintDetailScreen(complaintId: complaintId);
      case 'honour_status':
        // My honours list lives in MyApplicationsScreen.
        target = const MyApplicationsScreen();
      case 'business_approved' || 'business_rejected':
        target = const MyBusinessesScreen();
      case 'event':
        // EventDetailsScreen needs a full EventModel; open the list.
        target = const EventsScreen();
      case 'community':
        final communityId =
            int.tryParse('${data['community_id'] ?? data['id'] ?? ''}');
        target = communityId == null
            ? const CommunityScreen()
            : CommunityDetailsScreen(communityId: communityId);
      case 'community_status':
        final communityId =
            int.tryParse('${data['community_id'] ?? data['id'] ?? ''}');
        // Rejected requests remove the membership or community; open the list.
        target = communityId == null || data['status'] != 'approved'
            ? const CommunityScreen()
            : CommunityDetailsScreen(communityId: communityId);
      case 'content_report':
        // Sent to admins only; backend guards the reports API.
        target = const ContentReportsScreen();
    }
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
