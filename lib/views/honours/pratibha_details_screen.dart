import 'package:flutter/material.dart';
import 'pratibha_category.dart';
import 'package:provider/provider.dart';
import '../../services/share_text.dart';
import '../../config/theme_config.dart';
import '../../providers/honours_provider.dart';
import 'apply_honour_screen.dart';

class PratibhaDetailsScreen extends StatefulWidget {
  final PratibhaModel pratibha;
  final bool isAdmin;
  final VoidCallback onRefresh;

  const PratibhaDetailsScreen({
    super.key,
    required this.pratibha,
    required this.isAdmin,
    required this.onRefresh,
  });

  @override
  State<PratibhaDetailsScreen> createState() => _PratibhaDetailsScreenState();
}

class _PratibhaDetailsScreenState extends State<PratibhaDetailsScreen> {
  bool _isDeleting = false;

  String _text(String en, String hi) =>
      Localizations.localeOf(context).languageCode == 'en' ? en : hi;

  void _share() {
    final details = '${widget.pratibha.name} - ${widget.pratibha.achievement}'.trimRight();
    shareText(
      context,
      _text(
        'Pratibha details: $details\nView this honour in the Maru Prajapat Samaj app!',
        'प्रतिभा विवरण: $details\nयह गौरवशाली जानकारी मारू प्रजापत समाज ऐप पर देखें!',
      ),
    );
  }

  void _edit() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ApplyHonourScreen(
          isAdminOrMember: true,
          isBhamashah: false,
          editPratibha: widget.pratibha,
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

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(_text('Delete entry?', 'डिलीट करें?')),
        content: Text(_text('Delete this Pratibha entry?', 'क्या आप वाकई इस प्रतिभा को हटाना चाहते हैं?')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(_text('Cancel', 'रद्द करें'))),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(_text('Delete', 'डिलीट'), style: const TextStyle(color: Colors.red))),
        ],
      ),
    );
    if (confirm != true || !mounted || _isDeleting) return;
    setState(() => _isDeleting = true);

    final error = await context.read<HonoursProvider>()
        .deletePratibha(widget.pratibha.id);
    if (!mounted) return;

    if (error != null) {
      setState(() => _isDeleting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_text('Could not delete this entry. Please try again.', error))),
      );
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(_text('Pratibha entry deleted', 'प्रतिभा हटा दी गई'))),
    );
    widget.onRefresh();
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final scaffold = Scaffold(
      backgroundColor: Colors.orange.shade50,
      appBar: AppBar(
        automaticallyImplyLeading: !_isDeleting,
        title: Text(_text('Pratibha details', 'प्रतिभा विवरण'), style: const TextStyle(color: ThemeConfig.textPrimary, fontWeight: FontWeight.bold, fontSize: 18)),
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
                  CircleAvatar(
                    radius: 50,
                    backgroundColor: Colors.white,
                    backgroundImage: widget.pratibha.photoUrl != null && widget.pratibha.photoUrl!.isNotEmpty
                        ? NetworkImage(widget.pratibha.photoUrl!)
                        : null,
                    child: widget.pratibha.photoUrl == null || widget.pratibha.photoUrl!.isEmpty
                        ? const Icon(Icons.military_tech, color: ThemeConfig.primary, size: 50)
                        : null,
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(widget.pratibha.name, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.black87)),
                        const SizedBox(height: 6),
                        Text(widget.pratibha.achievement, style: const TextStyle(fontSize: 14, color: ThemeConfig.textSecondary)),
                        const SizedBox(height: 8),
                        if (widget.pratibha.year != null && widget.pratibha.year!.isNotEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.orange.shade100,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(_text('Year: ${widget.pratibha.year}', 'वर्ष: ${widget.pratibha.year}'), style: TextStyle(color: Colors.orange.shade800, fontWeight: FontWeight.bold, fontSize: 12)),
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
              child: Row(
                children: [
                  _buildGridItem(Icons.school_outlined, _text('Category', 'श्रेणी'), pratibhaCategoryLabel(context, widget.pratibha.category)),
                  _buildVerticalDivider(),
                  _buildGridItem(Icons.location_on_outlined, _text('Location', 'स्थान'), widget.pratibha.location ?? _text('Unavailable', 'उपलब्ध नहीं')),
                  _buildVerticalDivider(),
                  _buildGridItem(Icons.calendar_today_outlined, _text('Honour year', 'सम्मान वर्ष'), widget.pratibha.year ?? _text('Unavailable', 'उपलब्ध नहीं')),
                  _buildVerticalDivider(),
                  _buildGridItem(Icons.check_circle_outline, _text('Status', 'स्थिति'), widget.pratibha.status == 'approved' ? _text('Published', 'प्रकाशित') : _text('Under review', 'समीक्षा में')),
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
                  Text(_text('Achievement details', 'उपलब्धि विवरण'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.black87)),
                  const SizedBox(height: 12),
                  Text(
                    widget.pratibha.details != null && widget.pratibha.details!.isNotEmpty
                        ? widget.pratibha.details!
                        : _text('${widget.pratibha.name} made our community proud with this achievement: ${widget.pratibha.achievement}.', '${widget.pratibha.name} ने ${widget.pratibha.achievement} में सफलता प्राप्त की और समाज का गौरव बढ़ाया।'),
                    style: const TextStyle(fontSize: 14, color: ThemeConfig.textSecondary, height: 1.5),
                  ),
                  
                  const Divider(height: 48, thickness: 1, color: ThemeConfig.border),
                  
                  Text(_text('Inspiration', 'प्रेरणा'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.black87)),
                  const SizedBox(height: 12),
                  Text(
                    _text('Their hard work and dedication inspire young people in our community.', 'इनकी मेहनत, लगन और समर्पण से समाज के युवाओं को प्रेरणा मिलती है।'),
                    style: TextStyle(fontSize: 14, color: ThemeConfig.textSecondary, height: 1.5),
                  ),
                  
                  if (widget.pratibha.dob != null && widget.pratibha.dob!.isNotEmpty) ...[
                    const Divider(height: 48, thickness: 1, color: ThemeConfig.border),
                    Text(_text('Personal information', 'व्यक्तिगत जानकारी'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.black87)),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        const Icon(Icons.cake_outlined, size: 16, color: ThemeConfig.textSecondary),
                        const SizedBox(width: 8),
                        Text(_text('Date of birth: ${widget.pratibha.dob}', 'जन्म तिथि: ${widget.pratibha.dob}'), style: const TextStyle(fontSize: 14, color: ThemeConfig.textSecondary)),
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

  Widget _buildGridItem(IconData icon, String title, String value) {
    return Expanded(
      child: Column(
        children: [
          Icon(icon, color: ThemeConfig.primary, size: 24),
          const SizedBox(height: 8),
          Text(title, style: const TextStyle(fontSize: 11, color: Colors.black87, fontWeight: FontWeight.bold), textAlign: TextAlign.center),
          const SizedBox(height: 4),
          Text(value, style: const TextStyle(fontSize: 11, color: ThemeConfig.textSecondary), textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis),
        ],
      ),
    );
  }

  Widget _buildVerticalDivider() {
    return Container(
      height: 40,
      width: 1,
      color: Colors.orange.shade200,
      margin: const EdgeInsets.symmetric(horizontal: 4),
    );
  }
}
