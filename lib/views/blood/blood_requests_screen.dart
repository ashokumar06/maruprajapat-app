import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../models/blood_request_model.dart';
import '../../providers/auth_provider.dart';
import '../../providers/blood_request_provider.dart';
import 'blood_donors_tab.dart';
import 'blood_phone.dart';
import 'create_blood_request_screen.dart';

class BloodRequestsScreen extends StatelessWidget {
  const BloodRequestsScreen({super.key, this.showDonorsInitially = false});

  final bool showDonorsInitially;

  @override
  Widget build(BuildContext context) {
    final uid = context.select<AuthProvider, String?>((auth) => auth.firebaseUser?.uid);
    if (uid == null) {
      final english = Localizations.localeOf(context).languageCode == 'en';
      return Scaffold(
        appBar: AppBar(),
        body: Center(child: Text(english ? 'Please sign in.' : 'कृपया साइन इन करें।')),
      );
    }
    return _BloodRequests(key: ValueKey(uid), uid: uid, showDonorsInitially: showDonorsInitially);
  }
}

class _BloodRequests extends StatefulWidget {
  const _BloodRequests({super.key, required this.uid, required this.showDonorsInitially});

  final String uid;
  final bool showDonorsInitially;

  @override
  State<_BloodRequests> createState() => _BloodRequestsScreenState();
}

class _BloodRequestsScreenState extends State<_BloodRequests>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  Timer? _midnight;
  static const _istOffset = Duration(hours: 5, minutes: 30);

  static DateTime _istMidnight() {
    final now = DateTime.now().toUtc().add(_istOffset);
    return DateTime.utc(now.year, now.month, now.day).subtract(_istOffset);
  }

  DateTime _today = _istMidnight();

  final Set<int> _closingRequestIds = {};
  late final TabController _tabs = TabController(
    length: 3,
    initialIndex: widget.showDonorsInitially ? 1 : 0,
    vsync: this,
  )
    ..addListener(() {
      if (mounted) setState(() {});
    });

  bool get _english => Localizations.localeOf(context).languageCode == 'en';

  String _text(String english, String hindi) => _english ? english : hindi;

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _midnight?.cancel();
    _tabs.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _scheduleMidnight();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<BloodRequestProvider>().refreshAll();
    });
  }

  void _scheduleMidnight() {
    _midnight?.cancel();
    final tomorrow = _today.add(const Duration(days: 1));
    _midnight = Timer(tomorrow.difference(DateTime.now()), _checkDay);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _checkDay();
  }

  void _checkDay() {
    final today = _istMidnight();
    if (today != _today) {
      setState(() => _today = today);
      // Expired rows shift the server's page boundaries.
      context.read<BloodRequestProvider>().refreshAll();
    }
    _scheduleMidnight();
  }

  Future<void> _openCreate() async {
    final created = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const CreateBloodRequestScreen()),
    );
    if (!mounted || created != true) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(_text('Blood donation request added.', 'रक्तदान अनुरोध जोड़ा गया।'))),
    );
  }

  Future<void> _openEdit(BloodRequestModel req) async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => CreateBloodRequestScreen(request: req)),
    );
    if (!mounted || saved != true) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(_text('Request updated.', 'अनुरोध अपडेट किया गया।'))),
    );
  }

  Widget _accountDialog(BuildContext dialog, WidgetBuilder builder) {
    final uid = dialog.watch<AuthProvider>().firebaseUser?.uid;
    if (mounted && uid == widget.uid) return builder(dialog);
    final english = Localizations.localeOf(dialog).languageCode == 'en';
    return AlertDialog(
      scrollable: true,
      content: Text(english ? 'Account changed.' : 'खाता बदल गया है।'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialog),
          child: Text(MaterialLocalizations.of(dialog).closeButtonLabel),
        ),
      ],
    );
  }

  Future<void> _close(BloodRequestModel req) async {
    if (_closingRequestIds.contains(req.id)) return;
    final provider = context.read<BloodRequestProvider>();
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _closingRequestIds.add(req.id));
    try {
      final ok = await showDialog<bool>(
        context: context,
        builder: (dialog) => _accountDialog(dialog, (ctx) => AlertDialog(
          scrollable: true,
          title: Text(_text('Close request?', 'अनुरोध बंद करें?')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${req.bloodGroup} · ${req.hospital}'),
              Text(req.city),
              Text(req.contactPhone),
              if (req.neededBy != null)
                Text(_text('Needed by: ${_date(req.neededBy!)}', 'आवश्यकता तिथि: ${_date(req.neededBy!)}')),
              const SizedBox(height: 12),
              Text(_text('Other members will no longer see this request.', 'अन्य सदस्यों को यह अनुरोध नहीं दिखेगा।')),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(_text('Cancel', 'रद्द करें'))),
            TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(_text('Close', 'बंद करें'))),
          ],
        )),
      );
      if (ok != true || !mounted) return;
      final error = await provider.closeRequest(req.id, uid: widget.uid, isEnglish: _english);
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(content: Text(error ?? _text('Request closed.', 'अनुरोध बंद किया गया।'))));
    } finally {
      if (mounted) setState(() => _closingRequestIds.remove(req.id));
    }
  }

  Future<void> _showPhone(String title, String phone) {
    return showDialog<void>(
      context: context,
      builder: (dialog) => _accountDialog(dialog, (dialogContext) => AlertDialog(
        scrollable: true,
        title: Text(title),
        content: SelectableText(phone),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(_text('Close', 'बंद करें')),
          ),
        ],
      )),
    );
  }

  Future<void> _call(String rawPhone) async {
    if (!isValidBloodPhone(rawPhone)) {
      await _showPhone(
        _text('Check the phone number before calling', 'कॉल करने से पहले नंबर जाँचें'),
        rawPhone,
      );
      return;
    }
    final phone = normalizeBloodPhone(rawPhone);
    final messenger = ScaffoldMessenger.of(context);
    final uri = Uri(scheme: 'tel', path: phone);
    try {
      if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
    } on PlatformException {
      // Some platforms throw when no app can handle the phone number.
    }
    if (!mounted) return;
    try {
      await Clipboard.setData(ClipboardData(text: phone));
    } on PlatformException {
      if (!mounted) return;
      await _showPhone(_text('Could not copy the number.', 'नंबर कॉपी नहीं हो सका।'), phone);
      return;
    }
    if (mounted) {
      messenger.showSnackBar(SnackBar(content: Text(_text('Number copied.', 'नंबर कॉपी किया गया।'))));
    }
  }

  String _date(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<BloodRequestProvider>();
    final title = _text('Blood donation', 'रक्तदान');
    final scaler = MediaQuery.textScalerOf(context);
    final headerHeight = scaler.scale(22) * 1.5 + 24;
    final labelHeight = scaler.scale(16) * 1.6 + 16;
    final tabHeight = labelHeight < 48 ? 48.0 : labelHeight;
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: headerHeight < kToolbarHeight ? kToolbarHeight : headerHeight,
        title: Tooltip(
          message: title,
          excludeFromSemantics: true,
          child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
        bottom: TabBar(
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          controller: _tabs,
          tabs: [
            Tab(height: tabHeight, text: _text('Requests', 'अनुरोध')),
            Tab(height: tabHeight, text: _text('Donors', 'रक्तदाता')),
            Tab(height: tabHeight, text: _text('My requests', 'मेरे अनुरोध')),
          ],
        ),
      ),
      floatingActionButton: _tabs.index != 1
          ? FloatingActionButton.extended(
              onPressed: _openCreate,
              icon: const Icon(Icons.add),
              label: Text(_text('Add request', 'अनुरोध जोड़ें')),
            )
          : null,
      body: TabBarView(
        controller: _tabs,
        children: [
          _buildRequestsTab(provider),
          BloodDonorsTab(uid: widget.uid, onCall: _call),
          _buildBody(provider, provider.mine, provider.mine.requests),
        ],
      ),
    );
  }

  Widget _buildRequestsTab(BloodRequestProvider provider) {
    return Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(_text('All', 'सभी')),
                    selected: provider.bloodGroup == null,
                    onSelected: (selected) {
                      if (selected) provider.setBloodGroup(null);
                    },
                  ),
                ),
                for (final g in bloodGroups)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(g),
                      selected: provider.bloodGroup == g,
                      onSelected: (selected) {
                        if (selected) provider.setBloodGroup(g);
                      },
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: _buildBody(
              provider,
              provider.open,
              provider.open.requests.where((request) => !_isExpired(request)).toList(),
            ),
          ),
        ],
    );
  }

  Widget _buildBody(BloodRequestProvider provider, BloodRequestFeed feed, List<BloodRequestModel> requests) {
    final isMine = feed == provider.mine;
    Future<void> refresh() => provider.refresh(feed);
    final error = feed.errorMessage(isEnglish: _english);
    if (requests.isEmpty && !feed.hasMore) {
      if (feed.isLoading) return const Center(child: CircularProgressIndicator());
      if (error != null) {
        return Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(error),
                const SizedBox(height: 12),
                ElevatedButton(onPressed: refresh, child: Text(_text('Retry', 'पुनः प्रयास करें'))),
              ],
            ),
          ),
        );
      }
      return RefreshIndicator(
        onRefresh: refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            const SizedBox(height: 160),
            Center(
              child: Text(isMine
                  ? _text('You have not made any requests.', 'आपने कोई अनुरोध नहीं किया है।')
                  : _text('No open requests.', 'कोई खुला अनुरोध नहीं है।')),
            ),
          ],
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) => Column(
        children: [
          if (feed.refreshFailed)
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: constraints.maxHeight / 2),
              child: SingleChildScrollView(child: _buildRetry(error!, refresh)),
            ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: refresh,
              child: ListView.builder(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 96),
                itemCount: requests.length + 1,
                itemBuilder: (context, index) {
                  if (index == requests.length) {
                    return _buildFooter(provider, feed);
                  }
                  return _buildCard(requests[index], isMine: isMine);
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFooter(BloodRequestProvider provider, BloodRequestFeed feed) {
    if (feed.isLoading) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (feed.refreshFailed) return const SizedBox.shrink();
    final error = feed.errorMessage(isEnglish: _english);
    if (error != null) return _buildRetry(error, () => provider.loadMore(feed));
    if (!feed.hasMore) return const SizedBox.shrink();
    return Center(
      child: TextButton(onPressed: () => provider.loadMore(feed), child: Text(_text('Load more', 'और देखें'))),
    );
  }

  Widget _buildRetry(String error, VoidCallback onRetry) {
    return Padding(
      padding: const EdgeInsets.all(8),
      child: Column(
        children: [
          Text(error),
          TextButton(onPressed: onRetry, child: Text(_text('Retry', 'पुनः प्रयास करें'))),
        ],
      ),
    );
  }

  bool _isExpired(BloodRequestModel request) {
    // Cached rows can survive a failed midnight refresh. needed_by is date-only.
    final due = request.neededBy;
    if (request.isExpired || due == null) return request.isExpired;
    final midnight = DateTime.utc(due.year, due.month, due.day).subtract(_istOffset);
    return midnight.isBefore(_today);
  }

  String _status(BloodRequestModel req) {
    if (req.isClosed) return _text('Closed', 'बंद');
    if (_isExpired(req)) return _text('Expired', 'तिथि बीत गई');
    return _text('Open', 'खुला');
  }

  Widget _buildCard(BloodRequestModel req, {required bool isMine}) {
    final isClosing = _closingRequestIds.contains(req.id);
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: Colors.red.shade50,
                  child: Text(
                    req.bloodGroup,
                    style: TextStyle(color: Colors.red.shade700, fontWeight: FontWeight.bold),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(req.hospital, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
                      Text(req.city),
                    ],
                  ),
                ),
                if (isMine && !req.isClosed)
                  IconButton(
                    onPressed: isClosing ? null : () => _openEdit(req),
                    tooltip: _text('Edit request', 'अनुरोध बदलें'),
                    icon: const Icon(Icons.edit),
                  ),
                if (req.isOwner && !req.isClosed)
                  TextButton(
                    onPressed: isClosing ? null : () => _close(req),
                    child: Text(_text('Close', 'बंद करें')),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            if (isMine) Text(_text('Status: ${_status(req)}', 'स्थिति: ${_status(req)}')),
            if (req.requesterName != null && req.requesterName!.isNotEmpty)
              Text(_text('Requested by: ${req.requesterName}', 'अनुरोधकर्ता: ${req.requesterName}')),
            if (req.neededBy != null) Text(_text('Needed by: ${_date(req.neededBy!)}', 'आवश्यकता तिथि: ${_date(req.neededBy!)}')),
            const SizedBox(height: 4),
            InkWell(
              onTap: () => _call(req.contactPhone),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    const Icon(Icons.phone, size: 18),
                    const SizedBox(width: 6),
                    Flexible(child: Text(req.contactPhone)),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
