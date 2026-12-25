import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../services/share_text.dart';
import '../../config/theme_config.dart';
import '../../providers/honours_provider.dart';
import 'apply_honour_screen.dart';
import 'honour_avatar.dart';
import 'honour_detail_field.dart';

class BhamashahDetailsScreen extends StatefulWidget {
  final BhamashahModel bhamashah;
  final bool isAdmin;
  final VoidCallback onRefresh;

  const BhamashahDetailsScreen({
    super.key,
    required this.bhamashah,
    required this.isAdmin,
    required this.onRefresh,
  });

  @override
  State<BhamashahDetailsScreen> createState() => _BhamashahDetailsScreenState();
}

class _BhamashahDetailsScreenState extends State<BhamashahDetailsScreen> {
  bool _isDeleting = false;

  String _text(String en, String hi) =>
      Localizations.localeOf(context).languageCode == 'en' ? en : hi;

  void _share() {
    final details = '${widget.bhamashah.name} ${widget.bhamashah.district != null ? '- ${widget.bhamashah.district}' : ''}'.trimRight();
    shareText(
      context,
      _text(
        'Bhamashah details: $details\nView this honour in the Maru Prajapat Samaj app!',
        'भामाशाह विवरण: $details\nयह गौरवशाली जानकारी मारू प्रजापत समाज ऐप पर देखें!',
      ),
    );
  }

  void _edit() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ApplyHonourScreen(
          isAdminOrMember: true,
          isBhamashah: true,
          editBhamashah: widget.bhamashah,
        ),
      ),
    ).then((val) {
      if (val == true) {
        widget.onRefresh();
        Navigator.pop(context);
      }
    });
  }

  Future<void> _delete() async {
    if (_isDeleting) return;

    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Text(_text('Delete entry?', 'डिलीट करें?')),
        content: Text(_text('Delete this Bhamashah entry?', 'क्या आप वाकई इस भामाशाह को हटाना चाहते हैं?')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(_text('Cancel', 'रद्द करें'))),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(_text('Delete', 'डिलीट'), style: const TextStyle(color: Colors.red))),
        ],
      ),
    );
    if (confirm != true || !mounted || _isDeleting) return;
    if (FirebaseAuth.instance.currentUser?.uid != uid) return;
    setState(() => _isDeleting = true);

    final error = await context.read<HonoursProvider>()
        .deleteBhamashah(
          widget.bhamashah.id,
          expectedUid: uid,
          isEnglish: Localizations.localeOf(context).languageCode == 'en',
        );
    if (!mounted) return;
    if (FirebaseAuth.instance.currentUser?.uid != uid) {
      setState(() => _isDeleting = false);
      return;
    }

    if (error != null) {
      setState(() => _isDeleting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error)),
      );
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(_text('Bhamashah entry deleted', 'भामाशाह हटा दिया गया'))),
    );
    widget.onRefresh();
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final title = _text('Bhamashah details', 'भामाशाह विवरण');
    final headerHeight = MediaQuery.textScalerOf(context).scale(18) * 1.5 + 24;
    final scaffold = Scaffold(
      backgroundColor: Colors.orange.shade50,
      appBar: AppBar(
        automaticallyImplyLeading: !_isDeleting,
        toolbarHeight: headerHeight < kToolbarHeight ? kToolbarHeight : headerHeight,
        title: Tooltip(
          message: title,
          excludeFromSemantics: true,
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: ThemeConfig.textPrimary,
              fontWeight: FontWeight.bold,
              fontSize: 18,
            ),
          ),
        ),
        backgroundColor: Colors.orange.shade50,
        elevation: 0,
        iconTheme: const IconThemeData(color: ThemeConfig.textPrimary),
        actions: [
          if (widget.isAdmin)
            IconButton(
              icon: const Icon(Icons.edit, color: Colors.blue),
              onPressed: _isDeleting ? null : _edit,
              tooltip: _text('Edit', 'एडिट करें'),
            ),
          if (widget.isAdmin)
            IconButton(
              icon: const Icon(Icons.delete, color: Colors.red),
              onPressed: _isDeleting ? null : _delete,
              tooltip: _text('Delete', 'डिलीट करें'),
            ),
          IconButton(
            tooltip: _text('Share', 'शेयर करें'),
            icon: const Icon(Icons.share, color: ThemeConfig.textPrimary),
            onPressed: _isDeleting ? null : _share,
          ),
        ],
      ),
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  HonourAvatar(
                    photoUrl: widget.bhamashah.photoUrl,
                    fallback: const Icon(Icons.person, color: ThemeConfig.textSecondary, size: 50),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(widget.bhamashah.name, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.black87)),
                        const SizedBox(height: 6),
                        if (widget.bhamashah.district != null && widget.bhamashah.district!.isNotEmpty)
                          Text(widget.bhamashah.district!, style: const TextStyle(fontSize: 14, color: ThemeConfig.textSecondary)),
                        const SizedBox(height: 8),
                        if (widget.bhamashah.donationAmount != null)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.green.shade100,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(_text('Contribution: ₹${widget.bhamashah.donationAmount}', 'योगदान: ₹${widget.bhamashah.donationAmount}'), style: TextStyle(color: Colors.green.shade800, fontWeight: FontWeight.bold, fontSize: 12)),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            
            const SizedBox(height: 24),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                children: [
                  HonourDetailField(Icons.location_city_outlined, _text('District', 'ज़िला'), widget.bhamashah.district ?? _text('Unavailable', 'उपलब्ध नहीं')),
                  HonourDetailField(Icons.phone_outlined, _text('Mobile', 'मोबाइल'), widget.bhamashah.mobileNumber ?? _text('Unavailable', 'उपलब्ध नहीं')),
                  HonourDetailField(Icons.email_outlined, _text('Email', 'ईमेल'), (widget.bhamashah.email != null && widget.bhamashah.email!.isNotEmpty) ? widget.bhamashah.email! : _text('Unavailable', 'उपलब्ध नहीं')),
                  HonourDetailField(Icons.check_circle_outline, _text('Status', 'स्थिति'), widget.bhamashah.status == 'approved' ? _text('Published', 'प्रकाशित') : _text('Under review', 'समीक्षा में')),
                ],
              ),
            ),
            
            const SizedBox(height: 24),
            Container(
              width: double.infinity,
              color: Colors.white,
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_text('Contribution details', 'योगदान विवरण'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.black87)),
                  const SizedBox(height: 12),
                  Text(
                    widget.bhamashah.details != null && widget.bhamashah.details!.isNotEmpty
                        ? widget.bhamashah.details!
                        : _text('${widget.bhamashah.name} made a valuable contribution to our community. We are grateful for their support.', '${widget.bhamashah.name} जी ने समाज के विकास में अपना बहुमूल्य योगदान दिया है। समाज उनके इस सहयोग के लिए सदैव आभारी रहेगा।'),
                    style: const TextStyle(fontSize: 14, color: ThemeConfig.textSecondary, height: 1.5),
                  ),
                  
                  if (widget.bhamashah.dob != null && widget.bhamashah.dob!.isNotEmpty || widget.bhamashah.address != null && widget.bhamashah.address!.isNotEmpty) ...[
                    const Divider(height: 48, thickness: 1, color: ThemeConfig.border),
                    Text(_text('Personal information', 'व्यक्तिगत जानकारी'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.black87)),
                    const SizedBox(height: 12),
                    if (widget.bhamashah.dob != null && widget.bhamashah.dob!.isNotEmpty)
                      Row(
                        children: [
                          const Icon(Icons.cake_outlined, size: 16, color: ThemeConfig.textSecondary),
                          const SizedBox(width: 8),
                          Expanded(child: Text(_text('Date of birth: ${widget.bhamashah.dob}', 'जन्म तिथि: ${widget.bhamashah.dob}'), style: const TextStyle(fontSize: 14, color: ThemeConfig.textSecondary))),
                        ],
                      ),
                    const SizedBox(height: 8),
                    if (widget.bhamashah.address != null && widget.bhamashah.address!.isNotEmpty)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.home_outlined, size: 16, color: ThemeConfig.textSecondary),
                          const SizedBox(width: 8),
                          Expanded(child: Text(_text('Address: ${widget.bhamashah.address}', 'पता: ${widget.bhamashah.address}'), style: const TextStyle(fontSize: 14, color: ThemeConfig.textSecondary))),
                        ],
                      ),
                  ],
                  const SizedBox(height: 40),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    return PopScope(canPop: !_isDeleting, child: scaffold);
  }
}
