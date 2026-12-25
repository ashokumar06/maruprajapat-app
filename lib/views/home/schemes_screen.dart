import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../config/theme_config.dart';
import '../../providers/auth_provider.dart';
import '../../providers/scholarship_provider.dart';
import '../../services/api_error.dart';
import '../widgets/directory_app_bar.dart';
import 'add_scholarship_screen.dart';
import 'scheme_link.dart';
import 'scholarship_applications_screen.dart';

mixin _SchemeLabels<T extends StatefulWidget> on State<T> {
  bool get _isEnglish => Localizations.localeOf(context).languageCode == 'en';

  String _label(String english, String hindi) => _isEnglish ? english : hindi;
}

class SchemesScreen extends StatefulWidget {
  const SchemesScreen({super.key, this.focusScholarshipId});

  /// Scholarship to open in the detail sheet after load (push tap); null opens the list only.
  final int? focusScholarshipId;

  @override
  State<SchemesScreen> createState() => _SchemesScreenState();
}

class _SchemesScreenState extends State<SchemesScreen> with _SchemeLabels<SchemesScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_refreshAndFocus());
    });
  }

  Future<void> _refreshAndFocus() async {
    final auth = context.read<AuthProvider>();
    final uid = auth.firebaseUser?.uid;
    bool canOpen() => mounted && ModalRoute.of(context)?.isCurrent == true &&
        uid == auth.firebaseUser?.uid;

    await _refreshSchemes();
    final focusId = widget.focusScholarshipId;
    if (focusId == null || !mounted || !canOpen()) return;
    final provider = context.read<ScholarshipProvider>();
    ScholarshipModel? item;
    try {
      if (!provider.hasLoadError) {
        item = provider.scholarships.where((e) => e.id == focusId).firstOrNull;
      }
      item ??= await provider.fetchScholarship(focusId);
    } catch (error) {
      if (!mounted || !canOpen()) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(apiFailureText(context, error) ??
            _label('Could not load scheme.', 'योजना लोड नहीं हो सकी।')),
        action: SnackBarAction(
          label: _label('Retry', 'फिर से कोशिश करें'),
          onPressed: () {
            if (canOpen()) unawaited(_refreshAndFocus());
          },
        ),
      ));
      return;
    }
    if (!mounted || !canOpen()) return;
    if (item == null || (!item.isActive && !_isAdmin)) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(_label('Scheme unavailable.', 'योजना उपलब्ध नहीं है।')),
      ));
      return;
    }
    await _showDetail(item);
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<ScholarshipProvider>();
    final auth = context.watch<AuthProvider>();
    final adminUid = schemeAdminUid(auth);
    final isAdmin = adminUid != null;

    return Scaffold(
      backgroundColor: ThemeConfig.background,
      appBar: directoryAppBar(
        context,
        _label('Community schemes', 'समाज योजनाएं'),
        backgroundColor: Colors.transparent,
      ),
      body: _buildBody(provider, auth.isAuthenticated),
      floatingActionButton: isAdmin
          ? FloatingActionButton(
              tooltip: _label('Add scheme', 'योजना जोड़ें'),
              onPressed: () => _openAddScholarship(adminUid),
              child: const Icon(Icons.add),
            )
          : null,
    );
  }

  bool get _isAdmin {
    final role = (context.read<AuthProvider>().currentUserModel?.role ?? '').toLowerCase();
    return role == 'admin' || role == 'superadmin';
  }

  Future<void> _refreshSchemes() async {
    final provider = context.read<ScholarshipProvider>();
    await Future.wait([
      provider.fetchScholarships(activeOnly: !_isAdmin),
      if (context.read<AuthProvider>().isAuthenticated)
        provider.fetchMyApplications(),
    ]);
  }

  Future<void> _openAddScholarship(String uid) async {
    if (schemeAdminUid(context.read<AuthProvider>()) != uid) return;
    final provider = context.read<ScholarshipProvider>();
    final added = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => AddScholarshipScreen(uid: uid)),
    );
    if (added == true && mounted) await provider.fetchScholarships(activeOnly: !_isAdmin);
  }

  Widget _buildBody(ScholarshipProvider provider, bool isAuthenticated) {
    if (provider.isLoading && provider.scholarships.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (provider.hasLoadError && provider.scholarships.isEmpty) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(apiFailureText(context, provider.loadError!) ??
                    _label('Could not load schemes.', 'योजनाएं लोड नहीं हो सकीं।'), textAlign: TextAlign.center),
              TextButton(onPressed: _refreshSchemes, child: Text(_label('Retry', 'फिर से कोशिश करें'))),
            ],
          ),
        ),
      );
    }
    if (provider.scholarships.isEmpty) {
      return RefreshIndicator(
        onRefresh: _refreshSchemes,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            const SizedBox(height: 160),
            Center(
              child: Text(
                _label('No schemes available.', 'अभी कोई योजना उपलब्ध नहीं है।'),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 15, color: ThemeConfig.textSecondary),
              ),
            ),
          ],
        ),
      );
    }

    final items = provider.scholarships;
    final refreshError = provider.loadError;
    final applicationError = isAuthenticated ? provider.applicationsError : null;
    final headerCount = (refreshError != null ? 1 : 0) + (applicationError != null ? 1 : 0);
    return RefreshIndicator(
      onRefresh: _refreshSchemes,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        itemCount: headerCount + items.length + (provider.hasMore ? 1 : 0),
        itemBuilder: (context, index) {
          if (refreshError != null && index == 0) {
            return _buildRetry(
              apiFailureText(context, refreshError) ??
                  _label('Could not refresh schemes.', 'योजनाएं रीफ़्रेश नहीं हो सकीं।'),
              _refreshSchemes,
            );
          }
          if (applicationError != null && index < headerCount) {
            return _buildRetry(
              apiFailureText(context, applicationError) ??
                  _label('Could not load application status.', 'आवेदन की स्थिति लोड नहीं हो सकी।'),
              provider.fetchMyApplications,
            );
          }
          final itemIndex = index - headerCount;
          if (itemIndex >= items.length) {
            if (provider.hasLoadMoreError) {
              return _buildRetry(
                apiFailureText(context, provider.loadMoreError!) ??
                    _label('Could not load more schemes.', 'और योजनाएं लोड नहीं हो सकीं।'),
                provider.loadMore,
              );
            }
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Center(
                child: provider.isLoadingMore
                    ? const CircularProgressIndicator()
                    : TextButton(
                        onPressed: provider.isLoading ? null : provider.loadMore,
                        child: Text(_label('Show more', 'और देखें')),
                      ),
              ),
            );
          }
          return _buildCard(items[itemIndex], provider);
        },
      ),
    );
  }

  Widget _buildRetry(String message, VoidCallback onRetry) {
    return Column(
      children: [
        Text(message, textAlign: TextAlign.center),
        TextButton(
          onPressed: onRetry,
          child: Text(_label('Retry', 'फिर से कोशिश करें')),
        ),
      ],
    );
  }

  Widget _buildCard(ScholarshipModel item, ScholarshipProvider provider) {
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      color: ThemeConfig.surface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: ThemeConfig.border),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _showDetail(item),
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item.title,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: ThemeConfig.textPrimary),
              ),
              const SizedBox(height: 12),
              if (item.scholarshipType.isNotEmpty) ...[
                _buildMetaRow(_label('Type:', 'प्रकार:'), item.scholarshipType, ThemeConfig.primary),
                const SizedBox(height: 6),
              ],
              if (item.eligibility != null && item.eligibility!.isNotEmpty) ...[
                _buildMetaRow(_label('Eligibility:', 'पात्रता:'), item.eligibility!, ThemeConfig.textSecondary),
                const SizedBox(height: 6),
              ],
              _buildMetaRow(_label('Deadline:', 'अंतिम तिथि:'), _formatDate(item.applicationDeadline), ThemeConfig.textSecondary),
              if (!item.isActive) ...[
                const SizedBox(height: 8),
                Text(_label('Closed', 'बंद'), style: const TextStyle(fontSize: 12, color: ThemeConfig.error, fontWeight: FontWeight.bold)),
              ],
              if (provider.isApplied(item.id)) ...[
                const SizedBox(height: 8),
                Text(_label('Applied', 'आवेदन किया गया'), style: const TextStyle(fontSize: 12, color: ThemeConfig.success, fontWeight: FontWeight.bold)),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showDetail(ScholarshipModel item) async {
    final provider = context.read<ScholarshipProvider>();
    final changed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: ThemeConfig.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => _ScholarshipDetailSheet(item: item, formattedDeadline: _formatDate(item.applicationDeadline)),
    );
    if (changed == true && mounted) await provider.fetchScholarships(activeOnly: !_isAdmin);
  }

  static String _formatDate(String? raw) {
    final d = raw == null ? null : DateTime.tryParse(raw);
    return d == null ? '-' : '${d.day}/${d.month}/${d.year}';
  }

  static Widget _buildMetaRow(String label, String value, Color valColor) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 13, color: ThemeConfig.textHint, fontWeight: FontWeight.w600)),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            value,
            style: TextStyle(fontSize: 13, color: valColor, fontWeight: FontWeight.bold),
          ),
        ),
      ],
    );
  }
}

class _ScholarshipDetailSheet extends StatefulWidget {
  final ScholarshipModel item;
  final String formattedDeadline;

  const _ScholarshipDetailSheet({required this.item, required this.formattedDeadline});

  @override
  State<_ScholarshipDetailSheet> createState() => _ScholarshipDetailSheetState();
}

class _ScholarshipDetailSheetState extends State<_ScholarshipDetailSheet> with _SchemeLabels<_ScholarshipDetailSheet> {
  bool _submitting = false;
  ScholarshipApplyResult? _result;
  String? _updateError;
  bool _linkFailed = false;

  Widget _inlineError(String message) => Semantics(
        liveRegion: true,
        child: Text(message, style: const TextStyle(color: ThemeConfig.error)),
      );

  late final DateTime? _expiresAt;
  late final AppLifecycleListener _lifecycle;
  Timer? _expiryTimer;

  bool get _expired {
    final expiry = _expiresAt;
    return expiry != null && !DateTime.now().isBefore(expiry);
  }

  @override
  void initState() {
    super.initState();
    final date = DateTime.tryParse(widget.item.applicationDeadline ?? '');
    // Applications close at midnight IST following the inclusive deadline.
    _expiresAt = date == null
        ? null
        : DateTime.utc(date.year, date.month, date.day + 1)
            .subtract(const Duration(hours: 5, minutes: 30));
    _lifecycle = AppLifecycleListener(onResume: _refreshExpiry);
    _scheduleExpiry();
  }

  void _scheduleExpiry() {
    _expiryTimer?.cancel();
    final remaining = _expiresAt?.difference(DateTime.now());
    if (remaining != null && remaining > Duration.zero) {
      _expiryTimer = Timer(remaining, _refreshExpiry);
    }
  }

  void _refreshExpiry() {
    _scheduleExpiry();
    setState(() {});
  }

  @override
  void dispose() {
    _expiryTimer?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _apply() async {
    if (_expired) {
      _refreshExpiry();
      return;
    }
    if (_submitting) return;
    final provider = context.read<ScholarshipProvider>();
    setState(() {
      _submitting = true;
      _result = null;
    });
    final result = await provider.apply(widget.item.id, isEnglish: _isEnglish);
    if (!mounted) return;
    setState(() {
      _submitting = false;
      _result = result;
    });
    if (result.success) {
      unawaited(provider.fetchMyApplications());
    }
  }

  Future<void> _edit(String uid) async {
    if (schemeAdminUid(context.read<AuthProvider>()) != uid) return;
    final navigator = Navigator.of(context);
    final saved = await navigator.push<bool>(
      MaterialPageRoute(builder: (_) => AddScholarshipScreen(uid: uid, existing: widget.item)),
    );
    if (saved == true && mounted && schemeAdminUid(context.read<AuthProvider>()) == uid) navigator.pop(true);
  }

  Future<void> _toggleActive(String uid) async {
    if (schemeAdminUid(context.read<AuthProvider>()) != uid) return;
    if (_submitting) return;
    final provider = context.read<ScholarshipProvider>();
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final closing = widget.item.isActive;
    setState(() {
      _submitting = true;
      _updateError = null;
    });
    final error = await provider.updateScholarship(widget.item.id, {'is_active': !closing}, uid: uid, isEnglish: _isEnglish);
    if (!mounted) return;
    if (schemeAdminUid(context.read<AuthProvider>()) != uid) {
      setState(() => _submitting = false);
      return;
    }
    setState(() {
      _submitting = false;
      _updateError = error;
    });
    if (error != null) return;
    messenger.showSnackBar(SnackBar(
      content: Text(closing ? _label('Scheme closed.', 'योजना बंद की गई।') : _label('Scheme reopened.', 'योजना फिर से खोली गई।')),
    ));
    navigator.pop(true);
  }

  Future<void> _openLink(String link) async {
    if (_linkFailed) setState(() => _linkFailed = false);
    final uri = parseSchemeLink(link);
    try {
      if (uri != null &&
          await launchUrl(uri, mode: LaunchMode.externalApplication)) {
        return;
      }
    } on PlatformException {
      // Some platforms throw instead of returning false.
    }
    if (mounted) setState(() => _linkFailed = true);
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final applied = context.watch<ScholarshipProvider>().isApplied(item.id);
    final adminUid = schemeAdminUid(context.watch<AuthProvider>());
    final isAdmin = adminUid != null;
    final result = _result;
    final sheet = SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(item.title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: ThemeConfig.textPrimary)),
            const SizedBox(height: 12),
            if (item.scholarshipType.isNotEmpty)
              _SchemesScreenState._buildMetaRow(_label('Type:', 'प्रकार:'), item.scholarshipType, ThemeConfig.primary),
            const SizedBox(height: 6),
            _SchemesScreenState._buildMetaRow(_label('Deadline:', 'अंतिम तिथि:'), widget.formattedDeadline, ThemeConfig.textSecondary),
            if (item.eligibility != null && item.eligibility!.isNotEmpty) ...[
              const SizedBox(height: 6),
              _SchemesScreenState._buildMetaRow(_label('Eligibility:', 'पात्रता:'), item.eligibility!, ThemeConfig.textSecondary),
            ],
            if (item.description != null && item.description!.isNotEmpty) ...[
              const SizedBox(height: 12),
              const Divider(color: ThemeConfig.divider),
              const SizedBox(height: 8),
              Text(item.description!, style: const TextStyle(fontSize: 13, color: ThemeConfig.textHint, height: 1.45)),
            ],
            if (item.externalLink != null && item.externalLink!.isNotEmpty) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () => _openLink(item.externalLink!),
                icon: const Icon(Icons.open_in_new),
                label: Text(_label('More information', 'अधिक जानकारी')),
              ),
              if (_linkFailed) ...[
                _inlineError(_label('Could not open link.', 'लिंक नहीं खुल सका')),
                if (parseSchemeLink(item.externalLink!) != null)
                  SelectableText(item.externalLink!.trim()),
              ],
            ],
            const SizedBox(height: 16),
            if (result != null) ...[
              Semantics(
                liveRegion: true,
                child: Text(
                  result.message,
                  style: TextStyle(
                    color: result.success ? ThemeConfig.success : ThemeConfig.error,
                  ),
                ),
              ),
              const SizedBox(height: 8),
            ],
            if (!item.isActive)
              Text(
                _label('This scheme is closed.', 'यह योजना बंद है।'),
                textAlign: TextAlign.center,
                style: const TextStyle(color: ThemeConfig.error, fontWeight: FontWeight.bold),
              )
            else if (!applied && !_submitting && _expired)
              _inlineError(_label(
                'The application deadline has passed.',
                'आवेदन की अंतिम तिथि निकल चुकी है।',
              ))
            else
              ElevatedButton(
                onPressed: applied || _submitting ? null : _apply,
                style: ElevatedButton.styleFrom(
                  backgroundColor: ThemeConfig.primary,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                child: _submitting
                    ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : Text(applied ? _label('Applied', 'आवेदन किया गया') : _label('Apply', 'आवेदन करें'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              ),
            if (isAdmin) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _submitting
                    ? null
                    : () => Navigator.of(context).push(MaterialPageRoute(
                          builder: (_) => ScholarshipApplicationsScreen(
                            scholarshipId: item.id,
                            title: item.title,
                          ),
                        )),
                icon: const Icon(Icons.assignment_outlined),
                label: Text(_label('View applications', 'आवेदन देखें')),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _submitting ? null : () => _edit(adminUid),
                icon: const Icon(Icons.edit_outlined),
                label: Text(_label('Edit', 'संपादित करें')),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _submitting ? null : () => _toggleActive(adminUid),
                icon: Icon(item.isActive ? Icons.lock_outline : Icons.lock_open),
                label: Text(item.isActive ? _label('Close scheme', 'योजना बंद करें') : _label('Reopen', 'फिर से खोलें')),
              ),
              if (_updateError != null) _inlineError(_updateError!),
            ],
            TextButton(
              onPressed: _submitting ? null : () => Navigator.pop(context),
              child: Text(_label('Close', 'बंद करें')),
            ),
          ],
        ),
      ),
    );
    return PopScope(canPop: !_submitting, child: sheet);
  }
}
