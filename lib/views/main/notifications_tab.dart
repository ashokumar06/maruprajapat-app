import 'package:flutter/material.dart';

import '../../config/theme_config.dart';

class NotificationsTab extends StatelessWidget {
  const NotificationsTab({super.key});

  @override
  Widget build(BuildContext context) {
    final isEnglish = Localizations.localeOf(context).languageCode == 'en';

    return Scaffold(
      backgroundColor: ThemeConfig.background,
      appBar: AppBar(
        title: Text(
          isEnglish ? 'Notifications' : 'सूचनाएं',
          style: const TextStyle(
            color: ThemeConfig.textPrimary,
            fontWeight: FontWeight.bold,
          ),
        ),
        backgroundColor: Colors.white,
        elevation: 0,
      ),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.notifications_none,
              size: 64,
              color: ThemeConfig.textHint.withValues(alpha: 0.5),
            ),
            const SizedBox(height: 16),
            Text(
              isEnglish ? 'No notifications yet' : 'अभी कोई सूचना नहीं है',
              style: const TextStyle(
                color: ThemeConfig.textSecondary,
                fontSize: 16,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
