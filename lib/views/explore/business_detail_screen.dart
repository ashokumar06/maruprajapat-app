import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../config/theme_config.dart';
import '../../models/business_model.dart';

class BusinessDetailScreen extends StatelessWidget {
  final BusinessModel business;

  const BusinessDetailScreen({super.key, required this.business});

  static bool _has(String? v) => v != null && v.trim().isNotEmpty;

  Future<void> _open(BuildContext context, Uri? uri, {String? copyText}) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      if (uri != null &&
          await launchUrl(uri, mode: LaunchMode.externalApplication)) {
        return;
      }
    } on PlatformException {
      // No app available to handle this link.
    }
    if (!context.mounted) return;
    if (copyText == null) {
      messenger.showSnackBar(const SnackBar(content: Text('लिंक नहीं खुल सका।')));
      return;
    }
    try {
      await Clipboard.setData(ClipboardData(text: copyText));
    } on PlatformException {
      if (!context.mounted) return;
      messenger.showSnackBar(SnackBar(
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('कॉपी नहीं हो सका।'),
            SelectableText(copyText),
          ],
        ),
      ));
      return;
    }
    if (context.mounted) {
      messenger.showSnackBar(const SnackBar(content: Text('कॉपी किया गया।')));
    }
  }

  Uri _whatsappUri(String number) {
    var digits = number.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length == 10) digits = '91$digits';
    return Uri.parse('https://wa.me/$digits');
  }

  Uri? _webUri(String url) {
    final u = url.trim();
    final hasScheme = RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*://').hasMatch(u);
    final uri = Uri.tryParse(hasScheme ? u : 'https://$u');
    if (uri == null || !['http', 'https'].contains(uri.scheme) ||
        uri.host.isEmpty || uri.host.contains('%20')) {
      return null;
    }
    return uri;
  }

  void _share() {
    const appUrl =
        'https://play.google.com/store/apps/details?id=com.maruprajapat.app';
    final b = business;
    final desc = b.description?.trim() ?? '';
    final shortDesc =
        desc.length > 300 ? '${desc.substring(0, 300)}...' : desc;
    final textToShare = [
      b.businessName,
      if (shortDesc.isNotEmpty) shortDesc,
      if (_has(b.mobile)) 'मोबाइल: ${b.mobile!.trim()}',
      if (_has(b.address)) 'पता: ${b.address!.trim()}',
      '',
      'ऐप डाउनलोड करें: $appUrl',
    ].join('\n');
    SharePlus.instance.share(ShareParams(text: textToShare));
  }

  @override
  Widget build(BuildContext context) {
    final b = business;
    final images = (b.images ?? const <String>[]).where((e) => e.isNotEmpty).toList();
    final phone = _has(b.mobile) ? b.mobile!.trim() : null;
    final wa = _has(b.whatsapp) ? b.whatsapp!.trim() : phone;

    return Scaffold(
      backgroundColor: ThemeConfig.background,
      appBar: AppBar(
        title: Text(b.businessName),
        actions: [
          IconButton(
            icon: const Icon(Icons.share_outlined),
            tooltip: 'शेयर करें',
            onPressed: _share,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          if (images.isNotEmpty)
            SizedBox(
              height: 220,
              child: PageView.builder(
                itemCount: images.length,
                itemBuilder: (_, i) => Image.network(
                  images[i],
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => const ColoredBox(
                    color: ThemeConfig.border,
                    child: Center(child: Icon(Icons.broken_image, color: Colors.white, size: 48)),
                  ),
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  b.businessName,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: ThemeConfig.textPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                if (_has(b.category))
                  Chip(label: Text(b.category), visualDensity: VisualDensity.compact),
                if (_has(b.ownerName)) ...[
                  const SizedBox(height: 8),
                  Text('मालिक: ${b.ownerName}',
                      style: const TextStyle(color: ThemeConfig.textSecondary)),
                ],
                if (_has(b.address)) ...[
                  const SizedBox(height: 8),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.location_on, size: 18, color: ThemeConfig.textSecondary),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(b.address!,
                            style: const TextStyle(color: ThemeConfig.textSecondary)),
                      ),
                    ],
                  ),
                ],
                if (_has(b.description)) ...[
                  const SizedBox(height: 16),
                  Text(b.description!, style: const TextStyle(fontSize: 15, height: 1.4)),
                ],
                const SizedBox(height: 24),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    if (phone != null)
                      FilledButton.icon(
                        onPressed: () => _open(context, Uri(scheme: 'tel', path: phone),
                            copyText: phone),
                        icon: const Icon(Icons.call),
                        label: const Text('कॉल करें'),
                      ),
                    if (wa != null)
                      OutlinedButton.icon(
                        onPressed: () => _open(context, _whatsappUri(wa), copyText: wa),
                        icon: const Icon(Icons.chat),
                        label: const Text('WhatsApp'),
                      ),
                    if (_has(b.websiteUrl))
                      OutlinedButton.icon(
                        onPressed: () => _open(context, _webUri(b.websiteUrl!)),
                        icon: const Icon(Icons.language),
                        label: const Text('वेबसाइट'),
                      ),
                    if (_has(b.email))
                      OutlinedButton.icon(
                        onPressed: () => _open(context, Uri(scheme: 'mailto', path: b.email!.trim()),
                            copyText: b.email!.trim()),
                        icon: const Icon(Icons.email),
                        label: const Text('ईमेल'),
                      ),
                    if (_has(b.address))
                      OutlinedButton.icon(
                        onPressed: () => _open(
                          context,
                          Uri.https('www.google.com', '/maps/search/', {
                            'api': '1',
                            'query': b.address!.trim(),
                          }),
                        ),
                        icon: const Icon(Icons.map),
                        label: const Text('मानचित्र'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
