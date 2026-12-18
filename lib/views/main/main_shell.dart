import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../config/theme_config.dart';

import '../home/home_screen.dart';
import '../news/news_screen.dart';
import '../forms/forms_screen.dart';
import '../honours/honours_screen.dart';
import '../home/community_groups_tab.dart';
import '../gallery/gallery_screen.dart';

import 'package:url_launcher/url_launcher.dart';

class CreatePostScreen extends StatelessWidget {
  const CreatePostScreen({super.key});
  @override
  Widget build(BuildContext context) => const Center(child: Text('पोस्ट बनाएं'));
}

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  static final _homeRequests = ValueNotifier<int>(0);

  static void goHome(BuildContext context) {
    Navigator.popUntil(context, (route) => route.isFirst);
    _homeRequests.value++;
  }

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _currentIndex = 0;
  bool _showNavBar = true;

  @override
  void initState() {
    super.initState();
    MainShell._homeRequests.addListener(_selectHome);
  }

  @override
  void dispose() {
    MainShell._homeRequests.removeListener(_selectHome);
    super.dispose();
  }

  void _selectHome() {
    setState(() {
      _currentIndex = 0;
      _showNavBar = true;
    });
  }

  List<Widget> get _screens => [
    HomeScreen(onNavigateToNews: () => setState(() => _currentIndex = 2)),
    const FormsScreen(),
    const NewsScreen(),
    const HonoursScreen(),
    const CommunityGroupsTab(),
    const GalleryScreen(),
  ];

  void _onItemTapped(int index) {
    setState(() {
      _currentIndex = index;
    });
  }

  @override
  Widget build(BuildContext context) {
    final isEnglish = Localizations.localeOf(context).languageCode == 'en';
    return Scaffold(
      body: NotificationListener<ScrollNotification>(
        onNotification: (ScrollNotification notification) {
          if (notification is ScrollUpdateNotification &&
              notification.metrics.axis == Axis.vertical) {
            final delta = notification.scrollDelta;
            if (delta != null) {
              if (delta > 5 && _showNavBar) {
                setState(() => _showNavBar = false);
              } else if (delta < -5 && !_showNavBar) {
                setState(() => _showNavBar = true);
              }
            }
          }
          return false;
        },
        child: IndexedStack(
          index: _currentIndex,
          children: _screens,
        ),
      ),
      bottomNavigationBar: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        decoration: BoxDecoration(
          color: Colors.white,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.04),
              blurRadius: _showNavBar ? 8 : 3,
              offset: Offset(0, _showNavBar ? -3 : -1),
            ),
          ],
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Navigation Items
              TweenAnimationBuilder<double>(
                duration: const Duration(milliseconds: 200),
                tween: Tween(end: _showNavBar ? 1.0 : 0.0),
                curve: Curves.easeInOut,
                builder: (_, factor, child) => ClipRect(
                  child: Align(heightFactor: factor, child: child),
                ),
                child: LayoutBuilder(
                  builder: (_, constraints) => SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minWidth: constraints.maxWidth),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          _buildNavItem(0, Icons.home_outlined, Icons.home, isEnglish ? 'Home' : 'होम'),
                          _buildNavItem(1, Icons.list_alt_outlined, Icons.list_alt, isEnglish ? 'Forms' : 'फॉर्म'),
                          _buildNavItem(2, Icons.article_outlined, Icons.article, isEnglish ? 'News' : 'न्यूज़'),
                          _buildNavItem(3, Icons.military_tech_outlined, Icons.military_tech, isEnglish ? 'Honours' : 'गौरव'),
                          _buildNavItem(4, Icons.people_outline, Icons.people, isEnglish ? 'Communities' : 'समुदाय'),
                          _buildNavItem(5, Icons.photo_library_outlined, Icons.photo_library, isEnglish ? 'Gallery' : 'गैलरी'),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              // Sponsor Footer
              InkWell(
                onTap: () async {
                  final url = Uri.parse('https://avirastra.com');
                  try {
                    if (await launchUrl(url,
                        mode: LaunchMode.externalApplication)) {
                      return;
                    }
                  } on PlatformException {
                    // Some platforms throw when no browser can open the link.
                  }
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(isEnglish
                          ? 'Could not open the sponsor website.'
                          : 'प्रायोजक की वेबसाइट नहीं खुल सकी।'),
                    ),
                  );
                },
                child: Semantics(
                  link: true,
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 48),
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    child: const Center(
                      widthFactor: 1,
                      heightFactor: 1,
                      child: Text.rich(
                        TextSpan(
                          style: TextStyle(fontSize: 10, color: ThemeConfig.textSecondary),
                          children: [
                            TextSpan(text: 'Charity by '),
                            TextSpan(
                              text: 'AVIRASTRA',
                              style: TextStyle(
                                color: Colors.orange,
                                fontWeight: FontWeight.bold,
                                decoration: TextDecoration.underline,
                              ),
                            ),
                          ],
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildNavItem(int index, IconData icon, IconData activeIcon, String label) {
    final isSelected = _currentIndex == index;
    final color = isSelected ? ThemeConfig.primary : ThemeConfig.textSecondary;

    return InkWell(
      onTap: () => _onItemTapped(index),
      child: Container(
        constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
        padding: const EdgeInsets.symmetric(horizontal: 4),
        alignment: Alignment.center,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              isSelected ? activeIcon : icon,
              color: color,
              size: 26,
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(
                color: color,
                fontSize: 10.5,
                fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
