import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../models/blood_request_model.dart';
import '../../providers/blood_request_provider.dart';
import 'blood_donors_tab.dart';
import 'create_blood_request_screen.dart';

class BloodRequestsScreen extends StatefulWidget {
  const BloodRequestsScreen({super.key, this.showDonorsInitially = false});

  final bool showDonorsInitially;

  @override
  State<BloodRequestsScreen> createState() => _BloodRequestsScreenState();
}

class _BloodRequestsScreenState extends State<BloodRequestsScreen>
    with SingleTickerProviderStateMixin {
  final Set<int> _closingRequestIds = {};
  late final TabController _tabs = TabController(
    length: 2,
    initialIndex: widget.showDonorsInitially ? 1 : 0,
    vsync: this,
  )
    ..addListener(() {
      if (mounted) setState(() {});
    });

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<BloodRequestProvider>().fetchRequests();
    });
  }

  Future<void> _openCreate() async {
    final created = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const CreateBloodRequestScreen()),
    );
    if (!mounted || created != true) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('रक्तदान अनुरोध जोड़ा गया।')),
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
        builder: (ctx) => AlertDialog(
          title: const Text('अनुरोध बंद करें?'),
          content: const Text('यह अनुरोध सूची से हट जाएगा।'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('रद्द करें')),
            TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('बंद करें')),
          ],
        ),
      );
      if (ok != true || !mounted) return;
      final error = await provider.closeRequest(req.id);
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(content: Text(error ?? 'अनुरोध बंद किया गया।')));
    } finally {
      if (mounted) setState(() => _closingRequestIds.remove(req.id));
    }
  }

  Future<void> _call(String phone) async {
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
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('नंबर कॉपी नहीं हो सका।'),
          content: SelectableText(phone),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('बंद करें'),
            ),
          ],
        ),
      );
      return;
    }
    if (mounted) {
      messenger.showSnackBar(const SnackBar(content: Text('नंबर कॉपी किया गया।')));
    }
  }

  String _date(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

  @override
  Widget build(BuildContext context) {
    final english = Localizations.localeOf(context).languageCode == 'en';
    final provider = context.watch<BloodRequestProvider>();
    return Scaffold(
      appBar: AppBar(
        title: Text(english ? 'Blood donation' : 'रक्तदान'),
        bottom: TabBar(
          controller: _tabs,
          tabs: [
            Tab(text: english ? 'Requests' : 'अनुरोध'),
            Tab(text: english ? 'Donors' : 'रक्तदाता'),
          ],
        ),
      ),
      floatingActionButton: _tabs.index == 0
          ? FloatingActionButton.extended(
              onPressed: _openCreate,
              icon: const Icon(Icons.add),
              label: const Text('अनुरोध जोड़ें'),
            )
          : null,
      body: TabBarView(
        controller: _tabs,
        children: [
          _buildRequestsTab(provider),
          BloodDonorsTab(onCall: _call),
        ],
      ),
    );
  }

  Widget _buildRequestsTab(BloodRequestProvider provider) {
    return Column(
        children: [
          SizedBox(
            height: 56,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: const Text('सभी'),
                    selected: provider.bloodGroup == null,
                    onSelected: (_) => provider.setBloodGroup(null),
                  ),
                ),
                for (final g in bloodGroups)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(g),
                      selected: provider.bloodGroup == g,
                      onSelected: (_) => provider.setBloodGroup(g),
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
    if (provider.requests.isEmpty) {
      if (provider.isLoading) return const Center(child: CircularProgressIndicator());
      if (provider.error != null) {
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(provider.error!),
              const SizedBox(height: 12),
              ElevatedButton(onPressed: provider.fetchRequests, child: const Text('पुनः प्रयास करें')),
            ],
          ),
        );
      }
      return RefreshIndicator(
        onRefresh: provider.fetchRequests,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: const [
            SizedBox(height: 160),
            Center(child: Text('कोई खुला अनुरोध नहीं है।')),
          ],
        ),
      );
    }

    return Column(
      children: [
        if (provider.refreshFailed)
          _buildRetry(provider.error!, provider.fetchRequests),
        Expanded(
          child: RefreshIndicator(
            onRefresh: provider.fetchRequests,
            child: ListView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 96),
              itemCount: provider.requests.length + 1,
              itemBuilder: (context, index) {
                if (index == provider.requests.length) {
                  return _buildFooter(provider);
                }
                return _buildCard(provider.requests[index]);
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
      return _buildRetry(provider.error!, provider.loadMore);
    }
    if (!provider.hasMore) return const SizedBox.shrink();
    return Center(
      child: TextButton(onPressed: provider.loadMore, child: const Text('और देखें')),
    );
  }

  Widget _buildRetry(String error, VoidCallback onRetry) {
    return Padding(
      padding: const EdgeInsets.all(8),
      child: Column(
        children: [
          Text(error),
          TextButton(onPressed: onRetry, child: const Text('पुनः प्रयास करें')),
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
                    child: const Text('बंद करें'),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            if (req.requesterName != null && req.requesterName!.isNotEmpty)
              Text('अनुरोधकर्ता: ${req.requesterName}'),
            if (req.neededBy != null) Text('आवश्यकता तिथि: ${_date(req.neededBy!)}'),
            const SizedBox(height: 4),
            InkWell(
              onTap: () => _call(req.contactPhone),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    const Icon(Icons.phone, size: 18),
                    const SizedBox(width: 6),
                    Text(req.contactPhone),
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
