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
  DateTime _today = DateUtils.dateOnly(DateTime.now());

  final Set<int> _closingRequestIds = {};
  late final TabController _tabs = TabController(
    length: 2,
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
      if (mounted) context.read<BloodRequestProvider>().fetchRequests();
    });
  }

  void _scheduleMidnight() {
    _midnight?.cancel();
    final tomorrow = DateUtils.addDaysToDate(_today, 1);
    _midnight = Timer(tomorrow.difference(DateTime.now()), _checkDay);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _checkDay();
  }

  void _checkDay() {
    final today = DateUtils.dateOnly(DateTime.now());
    if (today != _today) {
      setState(() => _today = today);
      // Expired rows shift the server's page boundaries.
      context.read<BloodRequestProvider>().fetchRequests();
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
          content: Text(_text('This request will be removed from the list.', 'यह अनुरोध सूची से हट जाएगा।')),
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
    return Scaffold(
      appBar: AppBar(
        title: Text(_text('Blood donation', 'रक्तदान')),
        bottom: TabBar(
          controller: _tabs,
          tabs: [
            Tab(text: _text('Requests', 'अनुरोध')),
            Tab(text: _text('Donors', 'रक्तदाता')),
          ],
        ),
      ),
      floatingActionButton: _tabs.index == 0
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
          Expanded(child: _buildBody(provider)),
        ],
    );
  }

  Widget _buildBody(BloodRequestProvider provider) {
    final requests = provider.requests
        .where((request) => !(request.neededBy?.isBefore(_today) ?? false))
        .toList();
    if (requests.isEmpty && !provider.hasMore) {
      if (provider.isLoading) return const Center(child: CircularProgressIndicator());
      if (provider.error != null) {
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(provider.errorMessage(isEnglish: _english)!),
              const SizedBox(height: 12),
              ElevatedButton(onPressed: provider.fetchRequests, child: Text(_text('Retry', 'पुनः प्रयास करें'))),
            ],
          ),
        );
      }
      return RefreshIndicator(
        onRefresh: provider.fetchRequests,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            const SizedBox(height: 160),
            Center(child: Text(_text('No open requests.', 'कोई खुला अनुरोध नहीं है।'))),
          ],
        ),
      );
    }

    return Column(
      children: [
        if (provider.refreshFailed)
          _buildRetry(provider.errorMessage(isEnglish: _english)!, provider.fetchRequests),
        Expanded(
          child: RefreshIndicator(
            onRefresh: provider.fetchRequests,
            child: ListView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 96),
              itemCount: requests.length + 1,
              itemBuilder: (context, index) {
                if (index == requests.length) {
                  return _buildFooter(provider);
                }
                return _buildCard(requests[index]);
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildFooter(BloodRequestProvider provider) {
    if (provider.isLoading) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (provider.refreshFailed) return const SizedBox.shrink();
    if (provider.error != null) {
      return _buildRetry(provider.errorMessage(isEnglish: _english)!, provider.loadMore);
    }
    if (!provider.hasMore) return const SizedBox.shrink();
    return Center(
      child: TextButton(onPressed: provider.loadMore, child: Text(_text('Load more', 'और देखें'))),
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

  Widget _buildCard(BloodRequestModel req) {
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
                if (req.isOwner)
                  TextButton(
                    onPressed: _closingRequestIds.contains(req.id)
                        ? null
                        : () => _close(req),
                    child: Text(_text('Close', 'बंद करें')),
                  ),
              ],
            ),
            const SizedBox(height: 8),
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
