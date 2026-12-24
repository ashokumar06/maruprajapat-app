import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../../services/share_text.dart';
import 'package:intl/intl.dart';
import '../widgets/post_location_link.dart';
import '../../config/app_links.dart';
import '../../config/theme_config.dart';
import '../../models/event_model.dart';
import '../../services/api_client.dart';
import '../../services/api_error.dart';
import 'create_event_screen.dart';
import 'event_day.dart';
import 'photo_url.dart';
import 'package:flutter_widget_from_html/flutter_widget_from_html.dart';

class EventDetailsScreen extends StatefulWidget {
  final EventModel event;

  const EventDetailsScreen({
    super.key,
    required this.event,
  });

  @override
  State<EventDetailsScreen> createState() => _EventDetailsScreenState();
}

class _EventDetailsScreenState extends State<EventDetailsScreen> with EventDay<EventDetailsScreen> {
  bool _isDeleting = false;

  EventModel get event => widget.event;

  IconData _getEventTypeIcon(String type) {
    switch (type.toLowerCase()) {
      case 'meeting':
        return Icons.groups;
      case 'ceremony':
        return Icons.military_tech;
      case 'conference':
        return Icons.co_present;
      case 'sports':
        return Icons.emoji_events;
      case 'festival':
        return Icons.celebration;
      default:
        return Icons.event;
    }
  }

  void _showShareSheet() {
    final english = Localizations.localeOf(context).languageCode == 'en';
    final dateTimeFormat = DateFormat('dd MMMM yyyy, hh:mm a', english ? 'en' : 'hi');
    final start = event.startDate;
    final end = event.endDate;
    final startLabel = dateTimeFormat.format(start);
    final endLabel = end == null
        ? null
        : DateUtils.isSameDay(start, end)
            ? DateFormat('hh:mm a', english ? 'en' : 'hi').format(end)
            : dateTimeFormat.format(end);
    final schedule =
        endLabel == null ? startLabel : english ? '$startLabel to $endLabel' : '$startLabel से $endLabel तक';
    final location = event.location?.trim();
    final textToShare = [
      event.title,
      english ? 'Date and time: $schedule' : 'दिनांक और समय: $schedule',
      if (location != null && location.isNotEmpty) english ? 'Location: $location' : 'स्थान: $location',
      '',
      english ? 'Download the app: $playStoreUrl' : 'ऐप डाउनलोड करें: $playStoreUrl',
    ].join('\n');
    shareText(context, textToShare);
  }

  Future<void> _deleteEvent() async {
    final english = Localizations.localeOf(context).languageCode == 'en';
    if (_isDeleting) return;

    final auth = FirebaseAuth.instance;
    final uid = auth.currentUser?.uid;
    if (uid == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(english ? 'Sign in to delete this event.' : 'इवेंट डिलीट करने के लिए लॉग इन करें।')),
      );
      return;
    }

    final confirm = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        scrollable: true,
        title: Text(english ? 'Delete event' : 'इवेंट डिलीट करें'),
        content: Text(
          english ? 'Delete this event? This cannot be undone.' : 'क्या आप वाकई इस इवेंट को डिलीट करना चाहते हैं? इसे वापस नहीं लाया जा सकता।',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(english ? 'Cancel' : 'रद्द करें')),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(english ? 'Delete' : 'डिलीट करें', style: const TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );

    if (confirm != true || !mounted || _isDeleting) return;
    if (auth.currentUser?.uid != uid) return;
    setState(() => _isDeleting = true);

    try {
      await ApiClient().dio.delete(
        '/api/v1/events/${event.id}',
        options: ApiClient.forUser(uid),
      );
    } catch (error) {
      if (!mounted) return;
      if (auth.currentUser?.uid != uid) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(apiErrorText(error, isEnglish: english)),
        ),
      );
      return;
    } finally {
      if (mounted) setState(() => _isDeleting = false);
    }

    if (!mounted || auth.currentUser?.uid != uid) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(english ? 'Event deleted' : 'इवेंट डिलीट कर दिया गया है')),
    );
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final english = Localizations.localeOf(context).languageCode == 'en';
    final typeIcon = _getEventTypeIcon(event.eventType);
    final dateFormat = DateFormat('dd MMMM yyyy', english ? 'en' : 'hi');
    final timeFormat = DateFormat('hh:mm a', english ? 'en' : 'hi');
    final start = event.startDate;
    final end = event.endDate;
    final startLabel = '${dateFormat.format(start)} | ${timeFormat.format(start)}';
    final endLabel = end == null
        ? null
        : DateUtils.isSameDay(start, end)
            ? timeFormat.format(end)
            : '${dateFormat.format(end)} | ${timeFormat.format(end)}';
    final isPast = event.isPastOn(eventDay);

    final coverUrl = validatedPhotoUrl(event.coverImageUrl);
    final coverFallback = Center(
      child: Icon(typeIcon, color: ThemeConfig.primary, size: 54),
    );

    final toolbarTitle = english ? 'Event details' : 'इवेंट विवरण';
    final headerHeight = MediaQuery.textScalerOf(context).scale(16) * 1.5 + 24;
    final scaffold = Scaffold(
      backgroundColor: ThemeConfig.background,
      appBar: AppBar(
        toolbarHeight: headerHeight < kToolbarHeight ? kToolbarHeight : headerHeight,
        title: Tooltip(
          message: toolbarTitle,
          excludeFromSemantics: true,
          child: Text(
            toolbarTitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: ThemeConfig.textPrimary, fontWeight: FontWeight.bold, fontSize: 16),
          ),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        iconTheme: const IconThemeData(color: ThemeConfig.textPrimary),
        actions: [
          IconButton(
            tooltip: english ? 'Share event' : 'इवेंट साझा करें',
            icon: const Icon(Icons.share_outlined, color: ThemeConfig.textPrimary),
            onPressed: _isDeleting ? null : _showShareSheet,
          ),
          PopupMenuButton<String>(
            enabled: !_isDeleting,
            icon: _isDeleting
                ? SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      semanticsLabel: english ? 'Deleting event' : 'इवेंट डिलीट हो रहा है',
                    ),
                  )
                : const Icon(Icons.more_vert, color: ThemeConfig.textPrimary),
            onSelected: (val) {
              if (_isDeleting) return;
              if (val == 'edit') {
                Navigator.push(context, MaterialPageRoute(builder: (_) => CreateEventScreen(existingEvent: event))).then((val) {
                  if (val == true) Navigator.pop(context, true);
                });
              } else if (val == 'delete') {
                _deleteEvent();
              }
            },
            itemBuilder: (context) => [
              PopupMenuItem(value: 'edit', child: Text(english ? 'Edit' : 'एडिट करें')),
              PopupMenuItem(value: 'delete', child: Text(english ? 'Delete' : 'डिलीट करें', style: const TextStyle(color: Colors.red))),
            ],
          ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16.0, 10.0, 16.0, 16.0),
              children: [
                // Top cover image banner
                ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    width: double.infinity,
                    height: 180,
                    color: ThemeConfig.primary.withOpacity(0.08),
                    child: coverUrl == null
                        ? coverFallback
                        : Image.network(
                            coverUrl,
                            fit: BoxFit.cover,
                            errorBuilder: (context, error, stackTrace) => coverFallback,
                          ),
                  ),
                ),
                const SizedBox(height: 16),

                // Title and status badge
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    Text(
                      event.title,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: ThemeConfig.textPrimary,
                        height: 1.25,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.green.shade50,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        eventStatusLabel(event, english: english),
                        style: TextStyle(
                          color: isPast
                              ? ThemeConfig.textSecondary
                              : Colors.green.shade700,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Info box details (Screen 2 style)
                Row(
                  children: [
                    const Icon(Icons.calendar_today_outlined, color: ThemeConfig.primary, size: 18),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        endLabel == null
                            ? english ? 'From $startLabel' : '$startLabel से'
                            : english ? '$startLabel to $endLabel' : '$startLabel से $endLabel तक',
                        style: const TextStyle(
                          fontSize: 13,
                          color: ThemeConfig.textSecondary,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (event.location != null && event.location!.trim().isNotEmpty) ...[
                  InkWell(
                    onTap: () => openLocation(context, name: event.location),
                    child: Row(
                      children: [
                        const Icon(Icons.location_on_outlined, color: ThemeConfig.primary, size: 20),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            event.location!,
                            style: const TextStyle(fontSize: 13, color: ThemeConfig.textSecondary, fontWeight: FontWeight.w500),
                          ),
                        ),
                        const Icon(Icons.map_outlined, color: ThemeConfig.primary, size: 18),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                Row(
                  children: [
                    const Icon(Icons.business_center_outlined, color: ThemeConfig.primary, size: 18),
                    const SizedBox(width: 10),
                    Expanded(child: Text(
                      english ? 'Organizer: Maru Prajapat Samaj Samiti' : 'आयोजक: मारू प्रजापत समाज समिति',
                      style: const TextStyle(fontSize: 13, color: ThemeConfig.textSecondary, fontWeight: FontWeight.w500),
                    )),
                  ],
                ),
                const SizedBox(height: 16),
                const Divider(color: ThemeConfig.divider),
                const SizedBox(height: 16),

                // Description section
                Text(
                  english ? 'Description' : 'कार्यक्रम का विवरण',
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: ThemeConfig.textPrimary),
                ),
                const SizedBox(height: 8),
                HtmlWidget(
                  event.description ?? (english ? 'No description provided.' : 'कोई विवरण प्रदान नहीं किया गया है।'),
                  textStyle: const TextStyle(fontSize: 13, color: ThemeConfig.textSecondary, height: 1.45),
                ),

              ],
            ),
          ),

          // Bottom full-width outlined share button (No Register button, as requested)
          SafeArea(
            top: false,
            minimum: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: OutlinedButton.icon(
                onPressed: _isDeleting ? null : _showShareSheet,
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: ThemeConfig.primary, width: 1.5),
                  backgroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  elevation: 0,
                ),
                icon: const Icon(Icons.share, color: ThemeConfig.primary, size: 20),
                label: Text(
                  english ? 'Share' : 'शेयर करें',
                  style: const TextStyle(color: ThemeConfig.primary, fontSize: 14, fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ),
        ],
      ),
    );
    return PopScope(canPop: !_isDeleting, child: scaffold);
  }
}
