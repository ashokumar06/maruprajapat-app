import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../config/theme_config.dart';
import '../../models/temple_model.dart';
import '../../providers/auth_provider.dart';
import '../../providers/temple_provider.dart';
import '../forms/form_validation.dart' show normalizeDevanagariDigits;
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
    final role = (context.watch<AuthProvider>().currentUserModel?.role ?? '').toLowerCase();
    final isAdmin = role == 'admin' || role == 'superadmin';
    return Scaffold(
      appBar: AppBar(
        title: Text(_english ? 'Temples and monasteries' : 'मन्दिर/मठ'),
        actions: [
          if (isAdmin)
            IconButton(
              tooltip: provider.showHidden
                  ? (_english ? 'Show visible temples only' : 'छिपे मन्दिर न दिखाएँ')
                  : (_english ? 'Show hidden temples' : 'छिपे मन्दिर दिखाएँ'),
              icon: Icon(provider.showHidden ? Icons.visibility : Icons.visibility_off_outlined),
              onPressed: () => provider.setShowHidden(!provider.showHidden),
            ),
        ],
      ),
      body: _buildBody(provider, isAdmin),
      floatingActionButton: isAdmin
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
    final added = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const AddTempleScreen()),
    );
    if (added == true && mounted) await provider.fetchTemples();
  }

  Future<void> _openEditTemple(TempleModel temple) async {
    final provider = context.read<TempleProvider>();
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => AddTempleScreen(temple: temple)),
    );
    if (saved == true && mounted) await provider.fetchTemples();
  }

  Future<void> _confirmHide(TempleModel temple) async {
    final provider = context.read<TempleProvider>();
    final messenger = ScaffoldMessenger.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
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
    if (confirmed != true || !mounted) return;
    final error = await provider.hideTemple(temple.id, isEnglish: _english);
    if (!mounted) return;
    messenger.showSnackBar(SnackBar(content: Text(error ?? (_english ? 'Temple hidden.' : 'मन्दिर छिपा दिया गया।'))));
    if (error == null) await provider.fetchTemples();
  }

  Future<void> _unhide(TempleModel temple) async {
    final provider = context.read<TempleProvider>();
    final messenger = ScaffoldMessenger.of(context);
    final error = await provider.unhideTemple(temple.id, isEnglish: _english);
    if (!mounted) return;
    messenger.showSnackBar(SnackBar(content: Text(error ?? (_english ? 'Temple visible again.' : 'मन्दिर फिर से दिखने लगा।'))));
    if (error == null) await provider.fetchTemples();
  }

  Widget _buildBody(TempleProvider provider, bool isAdmin) {
    if (provider.temples.isEmpty) {
      if (provider.isLoading) return const Center(child: CircularProgressIndicator());
      if (provider.errorFor(_english) != null) {
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(provider.errorFor(_english)!),
              const SizedBox(height: 12),
              ElevatedButton(onPressed: provider.fetchTemples, child: Text(_english ? 'Retry' : 'पुनः प्रयास करें')),
            ],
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
          return _buildCard(provider.temples[cardIndex], isAdmin);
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

  Future<void> _open(Uri uri) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
    } on PlatformException {
      // No app available to handle this link.
    }
    if (!mounted) return;
    messenger.showSnackBar(SnackBar(content: Text(_english ? 'Could not open link.' : 'लिंक नहीं खुल सका।')));
  }

  Widget _placeholder() => Container(
        width: 64,
        height: 64,
        color: ThemeConfig.primary.withValues(alpha: 0.1),
        child: const Icon(Icons.account_balance_outlined, color: ThemeConfig.primary),
      );

  Widget _buildCard(TempleModel temple, bool isAdmin) {
    final photo = temple.photoUrl;
    final photoScheme = photo == null ? null : Uri.tryParse(photo)?.scheme;
    final hasPhoto =
        photo != null && (photoScheme == 'https' || photoScheme == 'http');
    final address = temple.address?.trim();
    final number = normalizeDevanagariDigits(temple.contact ?? '')
        .trim()
        .replaceAll(RegExp(r'[ ().\u00a0\u202f-]'), '');
    final international = RegExp(r'^(?:\+|00)([1-9]\d{7,14})$')
        .firstMatch(number)
        ?.group(1);
    final dialNumber = international != null
        ? '+$international'
        : RegExp(r'^(?:0?[1-9]\d{6,9}|91[1-9]\d{9})$').hasMatch(number)
            ? number
            : null;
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
              child: hasPhoto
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
                        Text(_english ? 'Hidden' : 'छिपा हुआ', style: const TextStyle(color: Colors.red, fontSize: 12)),
                      ],
                    ),
                  ],
                  const SizedBox(height: 2),
                  InkWell(
                    onTap: location.trim().isEmpty
                        ? null
                        : () => _open(Uri.https('www.google.com', '/maps/search/',
                            {'api': '1', 'query': location})),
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
                          ? () => _open(Uri(scheme: 'tel', path: dialNumber))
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
            if (isAdmin)
              PopupMenuButton<String>(
                tooltip: _english ? 'Options' : 'विकल्प',
                onSelected: (value) {
                  if (value == 'edit') _openEditTemple(temple);
                  if (value == 'hide') _confirmHide(temple);
                  if (value == 'unhide') _unhide(temple);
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
