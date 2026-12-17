import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/share_text.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../config/app_links.dart';
import '../../config/theme_config.dart';
import '../../models/business_model.dart';
import '../forms/form_validation.dart' show normalizeDevanagariDigits;

class BusinessDetailScreen extends StatelessWidget {
  final BusinessModel business;

  const BusinessDetailScreen({super.key, required this.business});

  static bool _has(String? v) => v != null && v.trim().isNotEmpty;

  Future<void> _open(BuildContext context, Uri? uri, {String? copyText}) async {
    final english = Localizations.localeOf(context).languageCode == 'en';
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
      messenger.showSnackBar(SnackBar(content: Text(english ? 'Could not open the link.' : 'लिंक नहीं खुल सका।')));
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
            Text(english ? 'Could not copy.' : 'कॉपी नहीं हो सका।'),
            SelectableText(copyText),
          ],
        ),
      ));
      return;
    }
    if (context.mounted) {
      messenger.showSnackBar(SnackBar(content: Text(english ? 'Copied.' : 'कॉपी किया गया।')));
    }
  }

  String? _contactNumber(String? raw) {
    if (raw == null) return null;
    // Strip display formatting only. Extensions must never become dial digits.
    final number = normalizeDevanagariDigits(raw.trim())
        .replaceAll(RegExp(r'[ ().\u00a0\u202f-]'), '');
    if (RegExp(r'^(?:\+|00)[1-9][0-9]{7,14}$').hasMatch(number)) {
      return number.startsWith('00') ? '+${number.substring(2)}' : number;
    }
    return RegExp(r'^(?:0[1-9][0-9]{9}|[1-9][0-9]{9,12})$').hasMatch(number)
        ? number
        : null;
  }

  Uri _whatsappUri(String number) {
    var digits = number;
    if (number.startsWith('+')) {
      digits = number.substring(1);
    } else if (number.startsWith('0')) {
      digits = '91${number.substring(1)}';
    } else if (number.length == 10) {
      digits = '91$number';
    }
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

  void _share(BuildContext context) {
    final english = Localizations.localeOf(context).languageCode == 'en';
    final b = business;
    final desc = b.description?.trim() ?? '';
    final shortDesc = shareExcerpt(desc);
    final textToShare = [
      b.businessName,
      if (shortDesc.isNotEmpty) shortDesc,
      if (_has(b.mobile)) '${english ? 'Mobile' : 'मोबाइल'}: ${b.mobile!.trim()}',
      if (_has(b.address)) '${english ? 'Address' : 'पता'}: ${b.address!.trim()}',
      '',
      '${english ? 'Download the app' : 'ऐप डाउनलोड करें'}: $playStoreUrl',
    ].join('\n');
    shareText(context, textToShare);
  }

  @override
  Widget build(BuildContext context) {
    final english = Localizations.localeOf(context).languageCode == 'en';
    final b = business;
    final images = (b.images ?? const <String>[]).where((e) => e.isNotEmpty).toList();
    final phone = _contactNumber(b.mobile);
    final wa = _has(b.whatsapp) ? _contactNumber(b.whatsapp) : phone;

    return Scaffold(
      backgroundColor: ThemeConfig.background,
      appBar: AppBar(
        title: Text(b.businessName),
        actions: [
          IconButton(
            icon: const Icon(Icons.share_outlined),
            tooltip: english ? 'Share' : 'शेयर करें',
            onPressed: () => _share(context),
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
                  Text('${english ? 'Owner' : 'मालिक'}: ${b.ownerName}',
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
                        label: Text(english ? 'Call' : 'कॉल करें'),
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
                        label: Text(english ? 'Website' : 'वेबसाइट'),
                      ),
                    if (_has(b.email))
                      OutlinedButton.icon(
                        onPressed: () => _open(context, Uri(scheme: 'mailto', path: b.email!.trim()),
                            copyText: b.email!.trim()),
                        icon: const Icon(Icons.email),
                        label: Text(english ? 'Email' : 'ईमेल'),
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
                        label: Text(english ? 'Map' : 'मानचित्र'),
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
