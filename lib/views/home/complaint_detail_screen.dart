import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import '../widgets/photo_button.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../../config/theme_config.dart';
import '../../models/complaint_model.dart';
import '../../providers/auth_provider.dart';
import '../../providers/complaint_provider.dart';
import '../../services/api_error.dart';
import 'photo_url.dart';

class ComplaintDetailScreen extends StatefulWidget {
  final int complaintId;
  final VoidCallback? onRefresh;

  const ComplaintDetailScreen({super.key, required this.complaintId, this.onRefresh});

  @override
  State<ComplaintDetailScreen> createState() => _ComplaintDetailScreenState();
}

class _ComplaintDetailScreenState extends State<ComplaintDetailScreen> {
  late final String? _uid;

  bool get _isCurrent => mounted && _uid != null &&
      context.read<AuthProvider>().firebaseUser?.uid == _uid;

  bool _watchOwner(BuildContext ctx) {
    final uid = ctx.select((AuthProvider auth) => auth.firebaseUser?.uid);
    return mounted && uid != null && uid == _uid;
  }

  ComplaintModel? _complaint;
  Object? _loadFailure;
  bool _isLoading = true;
  bool _isCancelling = false;
  String? _retryCancelReason;
  String _retryCancelDetails = '';
  bool _isUpdatingStatus = false;
  String? _retryStatus;
  String _retryNote = '';

  String _t(String hi, String en) {
    return Localizations.localeOf(context).languageCode == 'en' ? en : hi;
  }

  @override
  void initState() {
    super.initState();
    _uid = context.read<AuthProvider>().firebaseUser?.uid;
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    if (!_isCurrent) return;
    setState(() => _isLoading = true);
    ComplaintModel? complaint;
    Object? failure;
    try {
      complaint = await context.read<ComplaintProvider>().fetchDetail(widget.complaintId, uid: _uid!);
    } catch (error) {
      failure = error;
    }
    if (!_isCurrent) return;
    setState(() {
      _complaint = complaint;
      _loadFailure = failure;
      _isLoading = false;
    });
  }

  String _loadFailureMessage() {
    final failure = _loadFailure;
    if (failure is DioException) {
      switch (failure.type) {
        case DioExceptionType.connectionError:
        case DioExceptionType.connectionTimeout:
        case DioExceptionType.sendTimeout:
        case DioExceptionType.receiveTimeout:
          return _t(
            'इंटरनेट कनेक्शन जांचें और फिर कोशिश करें।',
            'Check your internet connection and try again.',
          );
        default:
          final detail = apiServerErrorText(failure);
          if (detail != null) return detail;
      }
    }
    return _t(
      'शिकायत का विवरण लोड नहीं हो सका',
      'Could not load complaint details',
    );
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'open': return Colors.blue;
      case 'assigned': return Colors.purple;
      case 'in_progress': return Colors.orange;
      case 'resolved': return ThemeConfig.success;
      case 'closed': return ThemeConfig.textSecondary;
      case 'cancelled': return ThemeConfig.error;
      default: return ThemeConfig.textHint;
    }
  }

  String _statusLabel(String status) {
    final isEn = Localizations.localeOf(context).languageCode == 'en';
    switch (status) {
      case 'open': return isEn ? 'Complaint Filed' : 'शिकायत दर्ज की गई';
      case 'assigned': return isEn ? 'Complaint Assigned' : 'शिकायत सौंपी गई';
      case 'in_progress': return isEn ? 'Under Review' : 'जांच जारी है';
      case 'resolved': return isEn ? 'Resolved' : 'समाधान हो गया';
      case 'closed': return isEn ? 'Closed' : 'बंद';
      case 'cancelled': return isEn ? 'Cancelled' : 'रद्द';
      default: return status;
    }
  }

  Widget _scrollableSheet(BuildContext context, {required Widget child}) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: child,
        ),
      ),
    );
  }

  void _showCancelDialog() {
    if (!_isCurrent || _isCancelling) return;
    final detailsKey = GlobalKey<FormFieldState<String>>();
    String? selectedReason = _retryCancelReason;
    final reasons = {
      'duplicate': _t('डुप्लीकेट शिकायत', 'Duplicate complaint'),
      'resolved_self': _t('समस्या स्वयं हल हो गई', 'Issue resolved by itself'),
      'wrong': _t('गलती से दर्ज हुई', 'Submitted by mistake'),
    };
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) {
        if (!_watchOwner(ctx)) return const SizedBox.shrink();
        return _scrollableSheet(
          ctx,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(child: Text(_t('शिकायत रद्द करें', 'Cancel Complaint'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: ThemeConfig.textPrimary))),
                  IconButton(
                    tooltip: _t('बंद करें', 'Close'),
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
              if (_complaint != null) ...[
                const SizedBox(height: 8),
                Text('#${_complaint!.complaintNumber ?? _complaint!.id}', style: const TextStyle(fontWeight: FontWeight.bold, color: ThemeConfig.primary)),
                Text(_complaint!.title, style: const TextStyle(color: ThemeConfig.textSecondary, fontSize: 13)),
              ],
              const SizedBox(height: 16),
              Text(_t('रद्द करने का कारण *', 'Reason for cancellation *'), style: const TextStyle(fontWeight: FontWeight.w600, color: ThemeConfig.textPrimary, fontSize: 14)),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: _retryCancelReason,
                isExpanded: true,
                isDense: false,
                itemHeight: null,
                decoration: InputDecoration(filled: true, fillColor: Colors.white, border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: ThemeConfig.border))),
                items: [
                  for (final entry in reasons.entries)
                    DropdownMenuItem(value: entry.key, child: Text(entry.value)),
                  DropdownMenuItem(value: 'other', child: Text(_t('अन्य', 'Other'))),
                ],
                onChanged: (value) {
                  selectedReason = value;
                  if (detailsKey.currentState?.hasError ?? false) {
                    detailsKey.currentState?.validate();
                  }
                },
              ),
              const SizedBox(height: 12),
              Text(_t('विवरण (अन्य के लिए ज़रूरी)', 'Details (required for Other)'), style: const TextStyle(fontWeight: FontWeight.w600, color: ThemeConfig.textPrimary, fontSize: 14)),
              const SizedBox(height: 8),
              TextFormField(
                key: detailsKey,
                autovalidateMode: AutovalidateMode.onUserInteractionIfError,
                initialValue: _retryCancelDetails,
                validator: (value) {
                  if (reasons.containsKey(selectedReason) ||
                      (value ?? '').trim().isNotEmpty) {
                    return null;
                  }
                  return selectedReason == 'other'
                      ? _t('कृपया कारण लिखें', 'Please enter a reason')
                      : _t('कारण चुनें या लिखें', 'Select or enter a reason');
                },
                maxLines: 3,
                maxLength: 300,
                decoration: InputDecoration(
                  hintText: _t('कारण लिखें...', 'Write reason...'),
                  filled: true,
                  fillColor: Colors.white,
                ),
              ),
              const SizedBox(height: 16),
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: ElevatedButton(
                  onPressed: () async {
                    if (!_isCurrent || _isCancelling) return;
                    final field = detailsKey.currentState!;
                    if (!field.validate()) return;
                    final preset = reasons[selectedReason];
                    final details = (field.value ?? '').trim();
                    final reason = [
                      ?preset,
                      if (details.isNotEmpty) details,
                    ].join(' — ');
                    _retryCancelReason = selectedReason;
                    _retryCancelDetails = field.value ?? '';
                    setState(() => _isCancelling = true);
                    Navigator.pop(ctx);
                    final refreshList = widget.onRefresh;
                    try {
                      final ok = await context.read<ComplaintProvider>().cancelComplaint(_complaint!.id, reason, uid: _uid!);
                      if (!_isCurrent) return;
                      if (ok) {
                        _retryCancelReason = null;
                        _retryCancelDetails = '';
                        refreshList?.call();
                      }
                      if (!mounted || !_isCurrent) return;
                      if (!ok) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(context.read<ComplaintProvider>().actionError ?? _t(
                              'शिकायत रद्द नहीं हो सकी',
                              'Could not cancel the complaint',
                            )),
                            backgroundColor: ThemeConfig.error,
                          ),
                        );
                        return;
                      }
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_t('शिकायत रद्द कर दी गई', 'Complaint cancelled')), backgroundColor: ThemeConfig.success));
                      await _load();
                    } finally {
                      if (mounted) setState(() => _isCancelling = false);
                    }
                  },
                  style: ElevatedButton.styleFrom(backgroundColor: ThemeConfig.error, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                  child: Text(_t('रद्द करें', 'Cancel'), textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _showStatusUpdateDialog() {
    if (!_isCurrent || _isUpdatingStatus) return;
    final statusKey = GlobalKey<FormFieldState<String>>();
    var noteText = _retryNote;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) {
        if (!_watchOwner(ctx)) return const SizedBox.shrink();
        return _scrollableSheet(
          ctx,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(_t('स्थिति अपडेट करें', 'Update Status'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: ThemeConfig.textPrimary)),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                isExpanded: true,
                isDense: false,
                itemHeight: null,
                decoration: InputDecoration(
                  labelText: _t('नई स्थिति', 'New Status'),
                  errorMaxLines: 3,
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: ThemeConfig.border)),
                ),
                items: [
                  DropdownMenuItem(value: 'assigned', child: Text(_t('सौंपी गई', 'Assigned'))),
                  DropdownMenuItem(value: 'in_progress', child: Text(_t('प्रक्रिया में', 'In Progress'))),
                  DropdownMenuItem(value: 'resolved', child: Text(_t('समाधान', 'Resolved'))),
                  DropdownMenuItem(value: 'closed', child: Text(_t('बंद', 'Closed'))),
                ],
                key: statusKey,
                initialValue: _retryStatus,
                autovalidateMode: AutovalidateMode.onUserInteraction,
                validator: (value) => value == null
                    ? _t('कृपया स्थिति चुनें', 'Please select a status.')
                    : null,
                onChanged: (_) {},
              ),
              const SizedBox(height: 16),
              TextFormField(
                initialValue: _retryNote,
                onChanged: (value) => noteText = value,
                maxLines: 3,
                decoration: InputDecoration(
                  labelText: _t('टिप्पणी (ऐच्छिक)', 'Note (Optional)'),
                  filled: true,
                  fillColor: Colors.white,
                ),
              ),
              const SizedBox(height: 20),
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: ElevatedButton(
                  onPressed: () async {
                    if (!_isCurrent || _isUpdatingStatus) return;
                    final field = statusKey.currentState!;
                    if (!field.validate()) return;
                    final status = field.value!;
                    final complaintId = _complaint!.id;
                    final note = noteText.trim();
                    _retryStatus = status;
                    _retryNote = noteText;
                    final provider = context.read<ComplaintProvider>();
                    final refreshList = widget.onRefresh;
                    setState(() => _isUpdatingStatus = true);
                    Navigator.pop(ctx);
                    try {
                      final ok = await provider.updateStatus(
                        complaintId,
                        status,
                        uid: _uid!,
                        note: note.isEmpty ? null : note,
                      );
                      if (!_isCurrent) return;
                      if (ok) {
                        _retryStatus = null;
                        _retryNote = '';
                        refreshList?.call();
                      }
                      if (!mounted || !_isCurrent) return;
                      if (!ok) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(provider.actionError ?? _t(
                              'शिकायत की स्थिति अपडेट नहीं हो सकी। फिर से कोशिश करें।',
                              'Could not update the complaint status. Try again.',
                            )),
                            backgroundColor: ThemeConfig.error,
                          ),
                        );
                        return;
                      }
                      await _load();
                    } finally {
                      if (mounted) setState(() => _isUpdatingStatus = false);
                    }
                  },
                  style: ElevatedButton.styleFrom(backgroundColor: ThemeConfig.primary, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                  child: Text(_t('अपडेट करें', 'Update'), textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_watchOwner(context)) return Scaffold(appBar: AppBar());
    return PopScope(
      canPop: !_isCancelling && !_isUpdatingStatus,
      child: _buildScaffold(),
    );
  }

  Widget _buildScaffold() {
    if (_isLoading) {
      return Scaffold(
        backgroundColor: ThemeConfig.background,
        appBar: AppBar(backgroundColor: Colors.transparent, elevation: 0, iconTheme: const IconThemeData(color: ThemeConfig.textPrimary)),
        body: const Center(child: CircularProgressIndicator(color: ThemeConfig.primary)),
      );
    }
    if (_complaint == null) {
      return Scaffold(
        backgroundColor: ThemeConfig.background,
        appBar: AppBar(backgroundColor: Colors.transparent, elevation: 0, iconTheme: const IconThemeData(color: ThemeConfig.textPrimary)),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Text(_loadFailureMessage(), textAlign: TextAlign.center),
              ),
              TextButton(
                onPressed: _load,
                child: Text(_t('फिर कोशिश करें', 'Retry')),
              ),
            ],
          ),
        ),
      );
    }
    final c = _complaint!;
    final photos = (c.imageUrls ?? const <String>[])
        .map(validatedPhotoUrl)
        .whereType<String>()
        .toList();
    final photo = validatedPhotoUrl(c.userPhoto);
    final statusNote = c.resolutionNote?.trim() ?? '';
    final sColor = _statusColor(c.status);
    final dateFormat = DateFormat('dd MMM yyyy - hh:mm a', _t('hi', 'en'));
    final dateStr = c.createdAt != null
        ? dateFormat.format(c.createdAt!.toLocal())
        : '';
    final role = context.watch<AuthProvider>().currentUserModel?.role;
    final isAdmin = role == 'admin' || role == 'superadmin';
    final canCancel = !isAdmin && c.status == 'open';

    return Scaffold(
      backgroundColor: ThemeConfig.background,
      appBar: AppBar(
        title: Text(_t('शिकायत विवरण', 'Complaint Detail'), style: const TextStyle(color: ThemeConfig.textPrimary, fontWeight: FontWeight.bold)),
        backgroundColor: Colors.transparent,
        elevation: 0,
        iconTheme: const IconThemeData(color: ThemeConfig.textPrimary),
        actions: [
          if (isAdmin)
            IconButton(
              icon: const Icon(Icons.edit_note, color: ThemeConfig.primary),
              onPressed: _isUpdatingStatus ? null : _showStatusUpdateDialog,
              tooltip: _t('स्थिति बदलें', 'Change Status'),
            ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header Card
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: ThemeConfig.border)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  OverflowBar(
                    alignment: c.complaintNumber == null
                        ? MainAxisAlignment.end
                        : MainAxisAlignment.spaceBetween,
                    spacing: 8,
                    overflowSpacing: 4,
                    children: [
                      if (c.complaintNumber != null)
                        Text('#${c.complaintNumber}', style: const TextStyle(fontWeight: FontWeight.bold, color: ThemeConfig.primary, fontSize: 16)),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                        decoration: BoxDecoration(color: sColor.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(8)),
                        child: Text(_statusLabel(c.status), style: TextStyle(color: sColor, fontWeight: FontWeight.bold, fontSize: 12)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(c.title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17, color: ThemeConfig.textPrimary)),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      const Icon(Icons.calendar_today_outlined, size: 14, color: ThemeConfig.textHint),
                      const SizedBox(width: 4),
                      Expanded(child: Text(dateStr, style: const TextStyle(color: ThemeConfig.textHint, fontSize: 13))),
                    ],
                  ),
                  if (c.location != null && c.location!.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        const Icon(Icons.location_on_outlined, size: 14, color: ThemeConfig.textHint),
                        const SizedBox(width: 4),
                        Expanded(child: Text(c.location!, style: const TextStyle(color: ThemeConfig.textHint, fontSize: 13))),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Complainant Info (Admin view)
            if (isAdmin && c.userName != null)
              Container(
                padding: const EdgeInsets.all(16),
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: ThemeConfig.border)),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 22,
                      backgroundColor: ThemeConfig.background,
                      foregroundImage: photo == null ? null : NetworkImage(photo),
                      onForegroundImageError: photo == null ? null : (_, _) {},
                      child: const Icon(Icons.person, color: ThemeConfig.textHint),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(_t('शिकायतकर्ता', 'Complainant'), style: const TextStyle(color: ThemeConfig.textHint, fontSize: 11)),
                          Text(c.userName!, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

            // Description
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: ThemeConfig.border)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_t('विवरण', 'Description'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: ThemeConfig.textPrimary)),
                  const SizedBox(height: 8),
                  Text(c.description, style: const TextStyle(fontSize: 14, color: ThemeConfig.textSecondary, height: 1.5)),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Images
            if (photos.isNotEmpty) ...[
              Text(_t('संलग्नक', 'Attachments'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: ThemeConfig.textPrimary)),
              const SizedBox(height: 8),
              SizedBox(
                height: 100,
                child: ListView.builder(
                  scrollDirection: Axis.horizontal,
                  itemCount: photos.length,
                  itemBuilder: (ctx, i) {
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: PhotoButton(
                        radius: 12,
                        label: _t(
                          '${photos.length} में से फ़ोटो ${i + 1} खोलें',
                          'Open photo ${i + 1} of ${photos.length}',
                        ),
                        onPressed: () => _showFullImage(photos[i]),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: Image.network(
                            photos[i],
                            width: 100,
                            height: 100,
                            fit: BoxFit.cover,
                            errorBuilder: (context, error, stackTrace) => SizedBox(
                              width: 100,
                              height: 100,
                              child: Icon(
                                Icons.broken_image_outlined,
                                color: ThemeConfig.textSecondary,
                                semanticLabel: _t('फ़ोटो लोड नहीं हुई', 'Photo could not load'),
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 16),
            ],

            if (statusNote.isNotEmpty) ...[
              Text(
                _t('स्थिति पर टिप्पणी', 'Status note'),
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: ThemeConfig.textPrimary),
              ),
              const SizedBox(height: 8),
              SelectableText(statusNote, style: const TextStyle(color: ThemeConfig.textSecondary)),
              const SizedBox(height: 16),
            ],

            if (c.statusHistory.isNotEmpty) ...[
              Text(
                _t('स्थिति अपडेट', 'Status Updates'),
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: ThemeConfig.textPrimary),
              ),
              const SizedBox(height: 12),
            ],
            ...c.statusHistory.asMap().entries.map((entry) {
              final h = entry.value;
              final isLast = entry.key == c.statusHistory.length - 1;
              final hColor = _statusColor(h.newStatus);
              final hDate = h.createdAt != null
                  ? dateFormat.format(h.createdAt!.toLocal())
                  : '';
              return IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Timeline line + dot
                    SizedBox(
                      width: 32,
                      child: Column(
                        children: [
                          Container(
                            width: 12,
                            height: 12,
                            decoration: BoxDecoration(color: hColor, shape: BoxShape.circle),
                          ),
                          if (!isLast)
                            Expanded(child: Container(width: 2, color: ThemeConfig.border)),
                        ],
                      ),
                    ),
                    // Content
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(_statusLabel(h.newStatus), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: hColor)),
                            const SizedBox(height: 4),
                            Text(hDate, style: const TextStyle(color: ThemeConfig.textHint, fontSize: 12)),
                            if (h.note != null && h.note!.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(h.note!, style: const TextStyle(color: ThemeConfig.textSecondary, fontSize: 13)),
                            ],
                            if (h.changedByName != null) ...[
                              const SizedBox(height: 2),
                              Text('${_t('द्वारा', 'By')}: ${h.changedByName}', style: const TextStyle(color: ThemeConfig.textHint, fontSize: 11)),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }),

            const SizedBox(height: 16),

            if (canCancel)
              ConstrainedBox(
                constraints: const BoxConstraints(minWidth: double.infinity, minHeight: 48),
                child: OutlinedButton(
                  onPressed: _isCancelling ? null : _showCancelDialog,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: ThemeConfig.error,
                    side: const BorderSide(color: ThemeConfig.error),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: Text(
                    _isCancelling
                        ? _t('शिकायत रद्द की जा रही है…', 'Cancelling complaint…')
                        : _t('शिकायत रद्द करें', 'Cancel Complaint'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }

  void _showFullImage(String url) {
    showDialog(
      context: context,
      builder: (ctx) => !_watchOwner(ctx) ? const SizedBox.shrink() : Dialog(
        backgroundColor: Colors.transparent,
        child: Stack(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.network(
                url,
                fit: BoxFit.contain,
                errorBuilder: (context, error, stackTrace) => Container(
                  color: Colors.black87,
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(24, 64, 24, 24),
                  child: Text(
                    _t('फ़ोटो लोड नहीं हुई', 'Photo could not load'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white),
                  ),
                ),
              ),
            ),
            Positioned(
              top: 8,
              right: 8,
              child: IconButton(
                tooltip: _t('बंद करें', 'Close'),
                icon: const Icon(Icons.close, color: Colors.white, size: 28),
                onPressed: () => Navigator.pop(ctx),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
