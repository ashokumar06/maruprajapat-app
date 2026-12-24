import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../config/theme_config.dart';
import '../../models/temple_model.dart';
import '../../providers/auth_provider.dart';
import '../../providers/temple_provider.dart';
import '../widgets/directory_app_bar.dart';
import '../forms/form_validation.dart' show templeDialNumber;
import 'photo_url.dart';
import 'add_temple_screen.dart';

class TemplesScreen extends StatefulWidget {
  const TemplesScreen({super.key});

  @override
  State<TemplesScreen> createState() => _TemplesScreenState();
}

class _TemplesScreenState extends State<TemplesScreen> {
  bool get _english => Localizations.localeOf(context).languageCode == 'en';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<TempleProvider>().fetchTemples();
    });
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<TempleProvider>();
    final adminUid = _adminUid(context.watch<AuthProvider>());
    return Scaffold(
      appBar: directoryAppBar(
        context,
        _english ? 'Temples and monasteries' : 'मन्दिर/मठ',
        actions: [
          if (adminUid != null)
            IconButton(
              tooltip: provider.showHidden
                  ? (_english ? 'Show visible temples only' : 'छिपे मन्दिर न दिखाएँ')
                  : (_english ? 'Show hidden temples' : 'छिपे मन्दिर दिखाएँ'),
              icon: Icon(provider.showHidden ? Icons.visibility : Icons.visibility_off_outlined),
              onPressed: () => provider.setShowHidden(!provider.showHidden),
            ),
        ],
      ),
      body: _buildBody(provider, adminUid),
      floatingActionButton: adminUid != null
          ? FloatingActionButton(
              tooltip: _english ? 'Add temple' : 'मन्दिर जोड़ें',
              onPressed: _openAddTemple,
              child: const Icon(Icons.add),
            )
          : null,
    );
  }

  Future<void> _openAddTemple() async {
    final provider = context.read<TempleProvider>();
    final added = await openTempleEditor(context);
    if (added == true && mounted) await provider.fetchTemples();
  }

  Future<void> _openEditTemple(TempleModel temple) async {
    final provider = context.read<TempleProvider>();
    final saved = await openTempleEditor(context, temple: temple);
    if (saved == true && mounted) await provider.fetchTemples();
  }

  String? _adminUid(AuthProvider auth) {
    final user = auth.currentUserModel;
    final role = user?.role.toLowerCase();
    if (role != 'admin' && role != 'superadmin') return null;
    return user?.uid == auth.firebaseUser?.uid ? user?.uid : null;
  }

  bool _stillAdmin(String uid) =>
      mounted && _adminUid(context.read<AuthProvider>()) == uid;

  Future<void> _confirmHide(TempleModel temple, String uid) async {
    final provider = context.read<TempleProvider>();
    final messenger = ScaffoldMessenger.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        title: Text(_english ? 'Hide temple?' : 'मन्दिर छिपाएँ?'),
        content: Text(_english ? '"${temple.name}" will be hidden from the directory.' : '"${temple.name}" सूची से हटा दिया जाएगा।'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(_english ? 'No' : 'नहीं'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(_english ? 'Yes, hide' : 'हाँ, छिपाएँ', style: const TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    if (confirmed != true || !_stillAdmin(uid)) return;
    final error = await provider.hideTemple(temple.id, uid: uid, isEnglish: _english);
    if (!_stillAdmin(uid)) return;
    messenger.showSnackBar(SnackBar(content: Text(error ?? (_english ? 'Temple hidden.' : 'मन्दिर छिपा दिया गया।'))));
    if (error == null) await provider.fetchTemples();
  }

  Future<void> _unhide(TempleModel temple, String uid) async {
    final provider = context.read<TempleProvider>();
    final messenger = ScaffoldMessenger.of(context);
    final error = await provider.unhideTemple(temple.id, uid: uid, isEnglish: _english);
    if (!_stillAdmin(uid)) return;
    messenger.showSnackBar(SnackBar(content: Text(error ?? (_english ? 'Temple visible again.' : 'मन्दिर फिर से दिखने लगा।'))));
    if (error == null) await provider.fetchTemples();
  }

  Widget _buildBody(TempleProvider provider, String? adminUid) {
    if (provider.temples.isEmpty) {
      if (provider.isLoading) return const Center(child: CircularProgressIndicator());
      if (provider.errorFor(_english) != null) {
        return Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(provider.errorFor(_english)!),
                const SizedBox(height: 12),
                ElevatedButton(onPressed: provider.fetchTemples, child: Text(_english ? 'Retry' : 'पुनः प्रयास करें')),
              ],
            ),
          ),
        );
      }
      return RefreshIndicator(
        onRefresh: provider.fetchTemples,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            const SizedBox(height: 160),
            Center(child: Text(_english ? 'No temples listed yet.' : 'अभी कोई मन्दिर सूचीबद्ध नहीं है।')),
          ],
        ),
      );
    }

    final refreshError = provider.refreshErrorFor(_english);
    return RefreshIndicator(
      onRefresh: provider.fetchTemples,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
        itemCount: provider.temples.length + 1,
        itemBuilder: (context, index) {
          if (refreshError != null && index == 0) {
            return _buildRetry(refreshError, provider.fetchTemples);
          }
          final cardIndex = refreshError != null ? index - 1 : index;
          if (cardIndex == provider.temples.length) return _buildFooter(provider);
          return _buildCard(provider.temples[cardIndex], adminUid);
        },
      ),
    );
  }

  Widget _buildFooter(TempleProvider provider) {
    if (provider.refreshErrorFor(_english) != null) return const SizedBox.shrink();
    if (provider.isLoading) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (provider.errorFor(_english) != null) {
      return _buildRetry(provider.errorFor(_english)!, provider.loadMore);
    }
    if (!provider.hasMore) return const SizedBox.shrink();
    return Center(
      child: TextButton(onPressed: provider.loadMore, child: Text(_english ? 'Load more' : 'और देखें')),
    );
  }

  Widget _buildRetry(String message, VoidCallback onRetry) {
    return Padding(
      padding: const EdgeInsets.all(8),
      child: Column(
        children: [
          Text(message),
          TextButton(onPressed: onRetry, child: Text(_english ? 'Retry' : 'पुनः प्रयास करें')),
        ],
      ),
    );
  }

  Future<void> _open(Uri uri, String fallbackText) async {
    try {
      if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
    } on Exception {
      // Offer manual copy when the platform cannot launch the handler.
    }
    if (!mounted) return;
    final calling = uri.scheme == 'tel';
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        title: Text(calling
            ? (_english ? 'Could not open dialer' : 'डायलर नहीं खुल सका')
            : (_english ? 'Could not open map' : 'मैप नहीं खुल सका')),
        content: SelectableText(fallbackText),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(_english ? 'Close' : 'बंद करें'),
          ),
        ],
      ),
    );
  }

  Widget _placeholder() => Container(
        width: 64,
        height: 64,
        color: ThemeConfig.primary.withValues(alpha: 0.1),
        child: const Icon(Icons.account_balance_outlined, color: ThemeConfig.primary),
      );

  Widget _buildCard(TempleModel temple, String? adminUid) {
    final photo = validatedPhotoUrl(temple.photoUrl);
    final address = temple.address?.trim();
    final dialNumber = templeDialNumber(temple.contact ?? '');
    final location =
        address != null && address.isNotEmpty && address != temple.city
        ? '$address, ${temple.city}'
        : temple.city;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: photo != null
                  ? Image.network(
                      photo,
                      width: 64,
                      height: 64,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => _placeholder(),
                    )
                  : _placeholder(),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(temple.name, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
                  if (!temple.isActive) ...[
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        const Icon(Icons.visibility_off, size: 14, color: Colors.red),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(_english ? 'Hidden' : 'छिपा हुआ', style: const TextStyle(color: Colors.red, fontSize: 12)),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 2),
                  InkWell(
                    onTap: location.trim().isEmpty
                        ? null
                        : () => _open(Uri.https('www.google.com', '/maps/search/',
                            {'api': '1', 'query': location}), location),
                    child: Text(location),
                  ),
                  if (temple.description?.isNotEmpty == true) ...[
                    const SizedBox(height: 6),
                    Text(temple.description!, style: TextStyle(color: Colors.grey.shade700)),
                  ],
                  if (temple.contact?.isNotEmpty == true) ...[
                    const SizedBox(height: 6),
                    InkWell(
                      onTap: dialNumber != null
                          ? () => _open(Uri(scheme: 'tel', path: dialNumber), dialNumber)
                          : null,
                      child: Row(
                        children: [
                          const Icon(Icons.phone, size: 16),
                          const SizedBox(width: 6),
                          Flexible(
                            child: dialNumber == null
                                ? SelectableText(temple.contact!)
                                : Text(temple.contact!),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (adminUid != null)
              PopupMenuButton<String>(
                key: ValueKey((adminUid, temple.id)),
                tooltip: _english ? 'Options' : 'विकल्प',
                onSelected: (value) {
                  if (!_stillAdmin(adminUid)) return;
                  if (value == 'edit') _openEditTemple(temple);
                  if (value == 'hide') _confirmHide(temple, adminUid);
                  if (value == 'unhide') _unhide(temple, adminUid);
                },
                itemBuilder: (_) => temple.isActive
                    ? [
                        PopupMenuItem(value: 'edit', child: Text(_english ? 'Edit' : 'संपादित करें')),
                        PopupMenuItem(value: 'hide', child: Text(_english ? 'Hide' : 'छिपाएँ')),
                      ]
                    : [
                        PopupMenuItem(value: 'unhide', child: Text(_english ? 'Unhide' : 'फिर से दिखाएँ')),
                      ],
              ),
          ],
        ),
      ),
    );
  }
}
