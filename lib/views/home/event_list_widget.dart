import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../../config/theme_config.dart';
import '../../models/event_model.dart';
import '../../services/api_client.dart';
import '../../services/api_error.dart';
import 'create_event_screen.dart';
import 'event_day.dart';
import 'photo_url.dart';
import 'event_details_screen.dart';

class EventListWidget extends StatefulWidget {
  final int? communityId;
  final bool canCreate;
  final VoidCallback? onEventCreated;

  const EventListWidget({
    super.key,
    this.communityId,
    required this.canCreate,
    this.onEventCreated,
  });

  @override
  State<EventListWidget> createState() => _EventListWidgetState();
}

class _EventListWidgetState extends State<EventListWidget>
    with SingleTickerProviderStateMixin, EventDay<EventListWidget> {
  late TabController _tabController;
  bool _isLoading = false;
  List<EventModel> _allEvents = [];
  String _searchQuery = '';
  Object? _error;
  int _page = 0;
  int _totalPages = 0;
  int _failedPage = 1;
  int _requestId = 0;

  bool get _hasMore => _page < _totalPages;

  // Inline Search State
  bool _isSearching = false;
  final _searchController = TextEditingController();

  // Filter criteria
  DateTime? _filterFromDate;
  DateTime? _filterToDate;
  String? _filterType;

  bool get _hasActiveFilters =>
      _filterFromDate != null ||
      _filterToDate != null ||
      (_filterType != null && _filterType != 'all');

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(() {
      if (!_tabController.indexIsChanging) {
        setState(() {});
      }
    });
    _fetchEvents();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _fetchEvents({int page = 1}) async {
    if (!mounted || (page > 1 && _isLoading)) return;
    final requestId = ++_requestId;
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final dio = ApiClient().dio;
      final Map<String, dynamic> params = {
        'page': page,
        'per_page': 50,
      };
      if (widget.communityId != null) {
        params['community_id'] = widget.communityId;
      }

      final response = await dio.get('/api/v1/events/', queryParameters: params);
      if (!mounted || requestId != _requestId) return;

      final data = response.data;
      if (response.statusCode != 200 || data is! Map<String, dynamic>) {
        throw const FormatException('Invalid events response');
      }
      final items = data['items'];
      final totalPages = data['total_pages'];
      if (items is! List || totalPages is! int) {
        throw const FormatException('Invalid events page');
      }
      final eventsById = <int, EventModel>{
        if (page > 1)
          for (final event in _allEvents) event.id: event,
      };
      for (final item in items) {
        final event = EventModel.fromJson(item);
        eventsById[event.id] = event;
      }

      setState(() {
        _allEvents = eventsById.values.toList();
        _page = page;
        _totalPages = totalPages;
      });
    } catch (error) {
      if (mounted && requestId == _requestId) {
        setState(() {
          _failedPage = page;
          _error = error;
        });
      }
    } finally {
      if (mounted && requestId == _requestId) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  List<EventModel> _getSegmentedEvents(int tabIndex) {
    final events = _allEvents.where((event) {
      return event.isPastOn(eventDay) == (tabIndex == 1);
    }).toList();

    if (tabIndex == 0) {
      // Upcoming: Nearest dates first (Ascending)
      events.sort((a, b) => a.startDate.compareTo(b.startDate));
    } else {
      // Past: show the most recently finished events first.
      events.sort((a, b) =>
          (b.endDate ?? b.startDate).compareTo(a.endDate ?? a.startDate));
    }

    return events;
  }

  static final _whitespace = RegExp(r'\s+');
  static final _lineBreak = RegExp(r'<br\s*/?>', caseSensitive: false);

  String _searchText(String text) =>
      text.trim().toLowerCase().replaceAll(_whitespace, ' ');

  List<EventModel> _getFilteredEvents(List<EventModel> events) {
    final query = _searchQuery;
    return events.where((e) {
      if (query.isNotEmpty &&
          !_searchText(e.title).contains(query) &&
          !_searchText(e.location ?? '').contains(query) &&
          !_searchText((e.description ?? '').replaceAll(_lineBreak, ' ')).contains(query)) {
        return false;
      }

      if (_filterType != null && _filterType != 'all' && e.eventType != _filterType) {
        return false;
      }

      final startDay = DateUtils.dateOnly(e.startDate);
      final endDay = DateUtils.dateOnly(e.endDate ?? e.startDate);
      if (_filterFromDate != null && endDay.isBefore(_filterFromDate!)) {
        return false;
      }
      if (_filterToDate != null && startDay.isAfter(_filterToDate!)) {
        return false;
      }

      return true;
    }).toList();
  }

  void _showFilterSheet() {
    var draftFromDate = _filterFromDate;
    var draftToDate = _filterToDate;
    var draftType = _filterType;
    var typeResetCount = 0;
    final today = DateUtils.dateOnly(DateTime.now());
    var firstFilterDate = DateTime(2025);
    var lastFilterDate = DateTime(2030);
    for (final date in [
      today,
      ?draftFromDate,
      ?draftToDate,
      for (final event in _allEvents) ...[
        event.startDate,
        event.endDate ?? event.startDate,
      ],
    ]) {
      final day = DateUtils.dateOnly(date);
      if (day.isBefore(firstFilterDate)) firstFilterDate = day;
      if (day.isAfter(lastFilterDate)) lastFilterDate = day;
    }

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            final english = Localizations.localeOf(context).languageCode == 'en';
            final fromText = draftFromDate == null
                ? 'dd/mm/yyyy'
                : DateFormat('dd/MM/yyyy').format(draftFromDate!);
            final toText = draftToDate == null
                ? 'dd/mm/yyyy'
                : DateFormat('dd/MM/yyyy').format(draftToDate!);

            return SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                20, 24, 20,
                MediaQuery.viewInsetsOf(context).bottom + MediaQuery.paddingOf(context).bottom + 24,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: Text(
                          (english ? 'Filters' : 'फ़िल्टर'),
                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: ThemeConfig.textPrimary),
                        ),
                      ),
                      IconButton(
                        tooltip: english ? 'Close filters' : 'फ़िल्टर बंद करें',
                        icon: const Icon(Icons.close),
                        onPressed: () => Navigator.pop(context),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  Text(english ? 'Filter by date' : 'तिथि के अनुसार', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                  const SizedBox(height: 10),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final scaledSize = MediaQuery.textScalerOf(context).scale(13);
                      final halfWidth = (constraints.maxWidth - 12) / 2;
                      final width = halfWidth >= 48 + 7 * scaledSize
                          ? halfWidth
                          : constraints.maxWidth;
                      return Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: [
                          SizedBox(
                            width: width,
                            child: InkWell(
                              onTap: () async {
                                final picked = await showDatePicker(
                                  context: context,
                                  initialDate: draftFromDate ?? draftToDate ?? today,
                                  firstDate: firstFilterDate,
                                  lastDate: draftToDate ?? lastFilterDate,
                                );
                                if (context.mounted && picked != null) {
                                  setSheetState(() => draftFromDate = picked);
                                }
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                                decoration: BoxDecoration(
                                  color: ThemeConfig.background,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: ThemeConfig.border),
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Flexible(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(english ? 'Start date' : 'आरंभ तिथि'),
                                          Text(fromText, style: TextStyle(color: draftFromDate == null ? ThemeConfig.textHint : ThemeConfig.textPrimary, fontSize: 13)),
                                        ],
                                      ),
                                    ),
                                    const Icon(Icons.calendar_today, size: 14, color: ThemeConfig.textSecondary),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          SizedBox(
                            width: width,
                            child: InkWell(
                              onTap: () async {
                                final picked = await showDatePicker(
                                  context: context,
                                  initialDate: draftToDate ?? draftFromDate ?? today,
                                  firstDate: draftFromDate ?? firstFilterDate,
                                  lastDate: lastFilterDate,
                                );
                                if (context.mounted && picked != null) {
                                  setSheetState(() => draftToDate = picked);
                                }
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                                decoration: BoxDecoration(
                                  color: ThemeConfig.background,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: ThemeConfig.border),
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Flexible(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(english ? 'End date' : 'अंतिम तिथि'),
                                          Text(toText, style: TextStyle(color: draftToDate == null ? ThemeConfig.textHint : ThemeConfig.textPrimary, fontSize: 13)),
                                        ],
                                      ),
                                    ),
                                    const Icon(Icons.calendar_today, size: 14, color: ThemeConfig.textSecondary),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                  if (draftFromDate != null || draftToDate != null)
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      children: [
                        if (draftFromDate != null)
                          TextButton.icon(
                            onPressed: () => setSheetState(() => draftFromDate = null),
                            icon: const Icon(Icons.clear, size: 16),
                            label: Text(english ? 'Clear start date' : 'आरंभ तिथि हटाएँ'),
                          ),
                        if (draftToDate != null)
                          TextButton.icon(
                            onPressed: () => setSheetState(() => draftToDate = null),
                            icon: const Icon(Icons.clear, size: 16),
                            label: Text(english ? 'Clear end date' : 'अंतिम तिथि हटाएँ'),
                          ),
                      ],
                    ),
                  const SizedBox(height: 20),

                  Text(english ? 'Event type' : 'कार्यक्रम प्रकार', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    isDense: false,
                    itemHeight: null,
                    key: ValueKey(typeResetCount),
                    initialValue: draftType ?? 'all',
                    items: [
                      DropdownMenuItem(value: 'all', child: Text(english ? 'All types' : 'सभी प्रकार')),
                      DropdownMenuItem(value: 'meeting', child: Text(english ? 'Meeting' : 'बैठक')),
                      DropdownMenuItem(value: 'ceremony', child: Text(english ? 'Ceremony' : 'समारोह')),
                      DropdownMenuItem(value: 'conference', child: Text(english ? 'Conference' : 'सम्मेलन')),
                      DropdownMenuItem(value: 'sports', child: Text(english ? 'Sports' : 'खेलकूद')),
                      DropdownMenuItem(value: 'festival', child: Text(english ? 'Festival' : 'उत्सव')),
                      DropdownMenuItem(value: 'general', child: Text(english ? 'General' : 'सामान्य')),
                    ],
                    onChanged: (val) {
                      setSheetState(() => draftType = val);
                    },
                    decoration: InputDecoration(
                      filled: true,
                      fillColor: ThemeConfig.background,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: ThemeConfig.border)),
                      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: ThemeConfig.border)),
                    ),
                  ),
                  const SizedBox(height: 24),

                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () {
                            setSheetState(() {
                              draftFromDate = null;
                              draftToDate = null;
                              draftType = null;
                              typeResetCount++;
                            });
                          },
                          style: OutlinedButton.styleFrom(
                            side: const BorderSide(color: ThemeConfig.primary),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            padding: const EdgeInsets.symmetric(vertical: 14),
                          ),
                          child: Text(english ? 'Reset' : 'रीसेट करें', style: const TextStyle(color: ThemeConfig.primary, fontWeight: FontWeight.bold)),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: ElevatedButton(
                          onPressed: () {
                            setState(() {
                              _filterFromDate = draftFromDate;
                              _filterToDate = draftToDate;
                              _filterType = draftType;
                            });
                            Navigator.pop(context);
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: ThemeConfig.primary,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            elevation: 0,
                          ),
                          child: Text(english ? 'Apply filters' : 'फ़िल्टर लागू करें', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final english = Localizations.localeOf(context).languageCode == 'en';
    final title = english ? 'Community events' : 'समाज कार्यक्रम (Events)';
    final height = MediaQuery.textScalerOf(context).scale(16) * (_isSearching ? 3.2 : 1.6) + 32;
    final labelHeight = MediaQuery.textScalerOf(context).scale(13) * 1.6 + 16;
    final tabHeight = labelHeight < 48 ? 48.0 : labelHeight;
    return Scaffold(
      backgroundColor: widget.communityId == null ? Colors.white : Colors.transparent,
      appBar: widget.communityId == null
          ? AppBar(
              toolbarHeight: height < kToolbarHeight ? kToolbarHeight : height,
              title: _isSearching
                  ? TextField(
                      controller: _searchController,
                      minLines: 1,
                      maxLines: 2,
                      keyboardType: TextInputType.text,
                      textInputAction: TextInputAction.done,
                      inputFormatters: [FilteringTextInputFormatter.singleLineFormatter],
                      autofocus: true,
                      decoration: InputDecoration(
                        hintText: (english ? 'Search events...' : 'कार्यक्रम खोजें...'),
                        border: InputBorder.none,
                        hintStyle: const TextStyle(color: ThemeConfig.textHint),
                      ),
                      style: const TextStyle(color: ThemeConfig.textPrimary, fontSize: 16),
                      onChanged: (val) {
                        setState(() {
                          _searchQuery = _searchText(val);
                        });
                      },
                    )
                  : Tooltip(
                      message: title,
                      excludeFromSemantics: true,
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: ThemeConfig.textPrimary,
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                    ),
              backgroundColor: Colors.white,
              elevation: 0,
              iconTheme: const IconThemeData(color: ThemeConfig.textPrimary),
              actions: [
                IconButton(
                  tooltip: _isSearching
                      ? (english ? 'Close search' : 'खोज बंद करें')
                      : (english ? 'Search events' : 'कार्यक्रम खोजें'),
                  icon: Icon(_isSearching ? Icons.close : Icons.search),
                  onPressed: () {
                    setState(() {
                      _isSearching = !_isSearching;
                      if (!_isSearching) {
                        _searchQuery = '';
                        _searchController.clear();
                      }
                    });
                  },
                ),
                IconButton(
                  tooltip: english ? 'Filter events' : 'कार्यक्रम फ़िल्टर करें',
                  icon: const Icon(Icons.tune),
                  onPressed: _showFilterSheet,
                ),
              ],
            )
          : null,
      body: Column(
        children: [
          // Standard Tab Bar matching Figma
          Container(
            color: Colors.white,
            child: TabBar(
              isScrollable: true,
              tabAlignment: TabAlignment.center,
              controller: _tabController,
              indicatorColor: ThemeConfig.primary,
              indicatorWeight: 3,
              labelColor: ThemeConfig.primary,
              unselectedLabelColor: ThemeConfig.textSecondary,
              labelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
              unselectedLabelStyle: const TextStyle(fontWeight: FontWeight.normal, fontSize: 13),
              tabs: [
                Tab(height: tabHeight, text: (english ? 'Upcoming' : 'आगामी कार्यक्रम')),
                Tab(height: tabHeight, text: (english ? 'Past' : 'बीते कार्यक्रम')),
              ],
            ),
          ),
          const Divider(height: 1, thickness: 1, color: ThemeConfig.divider),

          if (_error != null && _allEvents.isNotEmpty)
            Center(child: _buildLoadError()),

          // Events List View
          Expanded(
            child: Container(
              color: const Color(0xFFFAF8F5), // Light warm background matching Figma
              child: TabBarView(
                controller: _tabController,
                children: [
                  _buildEventsListView(0),
                  _buildEventsListView(1),
                ],
              ),
            ),
          ),
          
          // Fixed Bottom Button Area (Footer)
          if (widget.canCreate)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 8),
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: ThemeConfig.divider)),
              ),
              child: ElevatedButton.icon(
                onPressed: () {
                  Navigator.push<bool>(
                    context,
                    MaterialPageRoute(
                      builder: (_) => CreateEventScreen(communityId: widget.communityId),
                    ),
                  ).then((created) {
                    if (!mounted || created != true) return;
                    _fetchEvents();
                    widget.onEventCreated?.call();
                  });
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: ThemeConfig.primary,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  elevation: 0,
                ),
                icon: const Icon(Icons.add, color: Colors.white, size: 20),
                label: Text(
                  (english ? 'Add event' : 'नया कार्यक्रम जोड़ें'),
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildLoadError() {
    final english = Localizations.localeOf(context).languageCode == 'en';
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            apiErrorText(_error!, isEnglish: english),
            textAlign: TextAlign.center,
            style: const TextStyle(color: ThemeConfig.error),
          ),
        ),
        const SizedBox(height: 8),
        ElevatedButton(
          onPressed: () => _fetchEvents(page: _failedPage),
          child: Text(english ? 'Retry' : 'पुनः प्रयास करें'),
        ),
      ],
    );
  }

  Widget _buildEventsListView(int tabIndex) {
    final english = Localizations.localeOf(context).languageCode == 'en';
    final rawEvents = _getSegmentedEvents(tabIndex);
    final events = _getFilteredEvents(rawEvents);

    if (_isLoading && _allEvents.isEmpty) {
      return const Center(
        child: CircularProgressIndicator(color: ThemeConfig.primary),
      );
    }

    if (_error != null && _allEvents.isEmpty) {
      return Center(child: _buildLoadError());
    }

    if (events.isEmpty) {
      return RefreshIndicator(
        onRefresh: _fetchEvents,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            SizedBox(height: MediaQuery.of(context).size.height * 0.2),
            Center(
              child: Text(
                _hasMore
                    ? (english ? 'No matches in the events loaded so far.' : 'अब तक लोड किए गए कार्यक्रमों में कोई मेल नहीं मिला।')
                    : _hasActiveFilters
                        ? (english ? 'No events match your filters.' : 'लागू फ़िल्टर से मेल खाता कोई कार्यक्रम नहीं मिला।')
                        : _searchQuery.isNotEmpty
                            ? (english ? 'No events match your search.' : 'खोज से मेल खाता कोई कार्यक्रम नहीं मिला।')
                            : (tabIndex == 0
                                ? (english ? 'No upcoming events.' : 'कोई आगामी कार्यक्रम नहीं है।')
                                : (english ? 'No past events.' : 'कोई बीते कार्यक्रम नहीं हैं।')),
                textAlign: TextAlign.center,
                style: const TextStyle(color: ThemeConfig.textSecondary),
              ),
            ),
            if (_hasActiveFilters)
              Center(
                child: TextButton(
                  onPressed: () {
                    setState(() {
                      _filterFromDate = null;
                      _filterToDate = null;
                      _filterType = null;
                    });
                  },
                  child: Text(english ? 'Clear filters' : 'फ़िल्टर हटाएँ'),
                ),
              ),
            if (_hasMore && _error == null) _buildLoadMoreButton(),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _fetchEvents,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(vertical: 8),
        itemCount: events.length + (_hasMore && _error == null ? 1 : 0),
        itemBuilder: (context, index) {
          if (index == events.length) {
            return _buildLoadMoreButton();
          }
          final event = events[index];
          return _buildEventCard(event, tabIndex);
        },
      ),
    );
  }

  Widget _buildLoadMoreButton() {
    final english = Localizations.localeOf(context).languageCode == 'en';
    return Center(
      child: OutlinedButton(
        onPressed: _isLoading ? null : () => _fetchEvents(page: _page + 1),
        child: Text(_isLoading ? (english ? 'Loading…' : 'लोड हो रहा है…') : (english ? 'Load more events' : 'और कार्यक्रम देखें')),
      ),
    );
  }

  Widget _buildEventCard(EventModel event, int tabIndex) {
    final english = Localizations.localeOf(context).languageCode == 'en';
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

    Color statusBgColor = Colors.green.shade50;
    Color statusTextColor = Colors.green.shade700;
    final statusLabel = eventStatusLabel(event, english: english);

    if (tabIndex == 1) {
      statusBgColor = Colors.blue.shade50;
      statusTextColor = Colors.blue.shade700;
    }

    final coverUrl = validatedPhotoUrl(event.coverImageUrl);
    const coverFallback = Icon(
      Icons.event,
      color: ThemeConfig.primary,
      size: 32,
    );

    return Container(
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: ThemeConfig.divider, width: 1.0)),
      ),
      child: InkWell(
        onTap: () async {
          final changed = await Navigator.push<bool>(
            context,
            MaterialPageRoute<bool>(
              builder: (_) => EventDetailsScreen(event: event),
            ),
          );
          if (changed == true) await _fetchEvents();
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 16.0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  width: 85,
                  height: 85,
                  color: ThemeConfig.primary.withOpacity(0.06),
                  child: coverUrl == null
                      ? coverFallback
                      : Image.network(
                          coverUrl,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) => coverFallback,
                        ),
                ),
              ),
              const SizedBox(width: 14),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      event.title,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: ThemeConfig.textPrimary,
                        height: 1.3,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 8),

                    Row(
                      children: [
                        const Icon(Icons.calendar_today_outlined, size: 14, color: ThemeConfig.primary),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            endLabel == null
                                ? (english ? 'From $startLabel' : '$startLabel से')
                                : (english ? 'From $startLabel\nTo $endLabel' : '$startLabel से\n$endLabel तक'),
                            style: const TextStyle(fontSize: 12, color: ThemeConfig.textSecondary, fontWeight: FontWeight.w500),
                            maxLines: endLabel == null ? 1 : null,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),

                    Row(
                      children: [
                        const Icon(Icons.location_on_outlined, size: 14, color: ThemeConfig.primary),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            event.location ?? (english ? 'Location unavailable' : 'स्थान उपलब्ध नहीं'),
                            style: const TextStyle(fontSize: 12, color: ThemeConfig.textSecondary, fontWeight: FontWeight.w500),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),

                    Align(
                      alignment: Alignment.centerRight,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: statusBgColor,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          statusLabel,
                          style: TextStyle(
                            color: statusTextColor,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
