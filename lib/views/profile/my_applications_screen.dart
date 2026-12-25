import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../config/theme_config.dart';
import '../../providers/auth_provider.dart';
import '../../providers/membership_provider.dart';
import '../../providers/scholarship_provider.dart';
import '../../services/api_client.dart';
import '../../services/api_error.dart';
import '../forms/form_responses_screen.dart';
import '../widgets/route_owner.dart';
import 'apply_membership_screen.dart';

class MyApplicationsScreen extends StatefulWidget {
  const MyApplicationsScreen({super.key});

  @override
  State<MyApplicationsScreen> createState() => _MyApplicationsScreenState();
}

class _MyApplicationsScreenState extends State<MyApplicationsScreen> with SingleTickerProviderStateMixin, RouteOwner<MyApplicationsScreen> {
  String _label(String english, String hindi) =>
      Localizations.localeOf(context).languageCode == 'en' ? english : hindi;

  late TabController _tabController;
  List<Map<String, dynamic>> _forms = [];
  bool _formsLoading = true;
  Object? _formsError;
  bool _formsLoadingMore = false;
  Object? _formsLoadMoreError;
  int _formsPage = 1;
  int _formsTotalPages = 1;
  int _formsRequest = 0;
  static const int _formsPerPage = 20;
  List<Map<String, dynamic>> _honours = [];
  bool _honoursLoading = true;
  Object? _honoursError;
  int _honoursRequest = 0;
  bool _membershipRefreshing = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!isOwner) return;
      final user = context.read<AuthProvider>().currentUserModel;
      if (user != null) {
        context.read<MembershipProvider>().fetchMyRequests();
        _loadForms();
        _loadHonours();
        context.read<ScholarshipProvider>().fetchMyApplications();
      } else {
        setState(() {
          _formsLoading = false;
          _honoursLoading = false;
        });
      }
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget buildOwnerView(BuildContext context) {
    final membershipProvider = Provider.of<MembershipProvider>(context);
    final authProvider = Provider.of<AuthProvider>(context);
    final user = authProvider.currentUserModel;
    final title = _label('My applications', 'मेरे आवेदन');
    final scaler = MediaQuery.textScalerOf(context);
    final headerHeight = scaler.scale(22) * 1.5 + 24;
    final labelHeight = scaler.scale(16) * 1.6 + 16;
    final tabHeight = labelHeight < 48 ? 48.0 : labelHeight;

    return Scaffold(
      backgroundColor: ThemeConfig.background,
      appBar: AppBar(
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
            ),
          ),
        ),
        backgroundColor: Colors.white,
        elevation: 0,
        iconTheme: const IconThemeData(color: ThemeConfig.textPrimary),
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          labelColor: ThemeConfig.primary,
          unselectedLabelColor: ThemeConfig.textSecondary,
          indicatorColor: ThemeConfig.primary,
          tabs: [
            Tab(height: tabHeight, text: _label('Membership', 'सदस्यता')),
            Tab(height: tabHeight, text: _label('Forms', 'फ़ॉर्म')),
            Tab(height: tabHeight, text: _label('Honours', 'सम्मान')),
            Tab(height: tabHeight, text: _label('Scholarships', 'छात्रवृत्ति')),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildMembershipTab(context, user != null, membershipProvider),
          _buildFormsTab(user != null),
          _buildHonoursTab(user != null),
          _buildScholarshipsTab(context, user != null),
        ],
      ),
    );
  }

  Widget _buildMembershipTab(
    BuildContext context,
    bool loggedIn,
    MembershipProvider membershipProvider,
  ) {
    final content = _buildMembershipContent(context, loggedIn, membershipProvider);
    if (!loggedIn) return content;

    return RefreshIndicator(
      onRefresh: () async {
        setState(() => _membershipRefreshing = true);
        try {
          await membershipProvider.fetchMyRequests();
        } finally {
          if (mounted) setState(() => _membershipRefreshing = false);
        }
      },
      child: content,
    );
  }

  Widget _buildMembershipContent(
    BuildContext context,
    bool loggedIn,
    MembershipProvider membershipProvider,
  ) {
    if (loggedIn && membershipProvider.isLoading && !_membershipRefreshing) {
      return const Center(child: CircularProgressIndicator());
    }

    if (loggedIn && membershipProvider.hasLoadError) {
      return _buildRetry(
        _label('Could not load membership applications.', 'सदस्यता आवेदन लोड नहीं हो सके।'),
        membershipProvider.fetchMyRequests,
      );
    }

    final request = loggedIn ? membershipProvider.latestRequest : null;

    if (request == null) {
      final empty = Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: ThemeConfig.primary.withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.card_membership, size: 64, color: ThemeConfig.primary),
              ),
              const SizedBox(height: 24),
              Text(
                _label('No membership application found', 'कोई सदस्यता आवेदन नहीं मिला'),
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: ThemeConfig.textPrimary),
              ),
              const SizedBox(height: 8),
              Text(
                _label('You are not yet a verified member of this community. Apply for membership to get verified.', 'आप अभी इस समाज के सत्यापित सदस्य नहीं हैं। सदस्यता के लिए आवेदन करें।'),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 14, color: ThemeConfig.textSecondary),
              ),
              const SizedBox(height: 24),
              ElevatedButton.icon(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const ApplyMembershipScreen()),
                  );
                },
                icon: const Icon(Icons.add, color: Colors.white),
                label: Text(_label('Apply', 'आवेदन करें'), style: const TextStyle(color: Colors.white)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: ThemeConfig.primary,
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                ),
              ),
            ],
          ),
        ),
      );
      return CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [SliverFillRemaining(hasScrollBody: false, child: empty)],
      );
    }

    // Determine status text, color, and icons
    String statusText = _label('Pending', 'लंबित');
    Color statusColor = ThemeConfig.warning;
    IconData statusIcon = Icons.hourglass_empty;
    String remarks = _label('An administrator is reviewing your details.', 'आपके विवरण की व्यवस्थापक द्वारा जाँच की जा रही है।');

    if (request.status == 'approved') {
      statusText = _label('Approved', 'स्वीकृत');
      statusColor = ThemeConfig.success;
      statusIcon = Icons.check_circle_outline;
      remarks = _label('Congratulations! Your membership application has been approved.', 'बधाई हो! आपका सदस्यता आवेदन स्वीकृत हो गया है।');
    } else if (request.status == 'correction_needed') {
      statusText = _label('Correction required', 'सुधार आवश्यक');
      statusColor = ThemeConfig.error;
      statusIcon = Icons.edit_note;
      remarks = request.adminNote ?? _label('Please update your details.', 'कृपया विवरण अपडेट करें।');
    } else if (request.status == 'rejected') {
      statusText = _label('Rejected', 'अस्वीकृत');
      statusColor = ThemeConfig.error;
      statusIcon = Icons.cancel_outlined;
      remarks = request.adminNote ?? _label('Your application was rejected.', 'आवेदन अस्वीकृत कर दिया गया है।');
    }

    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Card(
            color: ThemeConfig.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: statusColor.withOpacity(0.3)),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(statusIcon, color: statusColor, size: 28),
                      const SizedBox(width: 12),
                      Flexible(
                        child: Text(
                          statusText,
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: statusColor),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  const Divider(color: ThemeConfig.divider),
                  const SizedBox(height: 8),
                  _buildDetailRow(_label('Applicant name', 'आवेदक का नाम'), request.fullName),
                  _buildDetailRow(_label('Village', 'गाँव'), request.village),
                  _buildDetailRow(_label('District', 'जिला'), request.district),
                  if (request.submittedAt?.toLocal() case final date?)
                    _buildDetailRow(
                      _label('Submission date', 'जमा तिथि'),
                      '${date.day}/${date.month}/${date.year}',
                    ),
                  const SizedBox(height: 8),
                  const Divider(color: ThemeConfig.divider),
                  const SizedBox(height: 8),
                  Text(_label('Admin remarks', 'व्यवस्थापक की टिप्पणी:'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                  const SizedBox(height: 4),
                  Text(
                    remarks,
                    style: const TextStyle(color: ThemeConfig.textSecondary, fontSize: 13, height: 1.4),
                  ),
                ],
              ),
            ),
          ),
          if (request.status == 'correction_needed' || request.status == 'rejected') ...[
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const ApplyMembershipScreen()),
                );
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: ThemeConfig.primary,
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
              child: Text(
                request.status == 'correction_needed' ? _label('Correct application', 'आवेदन में सुधार करें') : _label('Apply again', 'पुनः आवेदन करें'),
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
              ),
            )
          ]
        ],
      ),
    );
  }

  Future<void> _loadForms() async {
    if (!isOwner) return;
    final request = ++_formsRequest;
    setState(() {
      _formsLoading = true;
      _formsLoadingMore = false;
      _formsError = null;
      _formsLoadMoreError = null;
    });
    try {
      final r = await ApiClient().dio.get('/api/v1/forms/responses/my',
          options: ApiClient.forUser(ownerUid!),
          queryParameters: {'page': 1, 'per_page': _formsPerPage});
      final items = (r.data['items'] as List? ?? []).cast<Map<String, dynamic>>();
      if (!isOwner || request != _formsRequest) return;
      setState(() {
        _forms = items;
        _formsPage = 1;
        _formsTotalPages = (r.data['total_pages'] as num?)?.toInt() ?? 1;
        _formsLoading = false;
      });
    } catch (error) {
      if (!isOwner || request != _formsRequest) return;
      setState(() {
        _formsError = error;
        _formsLoading = false;
      });
    }
  }

  String? _failureText(Object? error) =>
      error == null ? null : apiFailureText(context, error);

  String _moreFormsLabel() {
    if (_formsLoadMoreError == null) return _label('Load more', 'और देखें');
    final reason = _failureText(_formsLoadMoreError) ??
        _label('Could not load more forms.', 'और फ़ॉर्म लोड नहीं हो सके।');
    final retry = _label('Try again', 'फिर से कोशिश करें');
    return '$reason\n$retry';
  }

  Future<void> _loadMoreForms() async {
    if (!isOwner) return;
    if (_formsLoading || _formsLoadingMore || _formsPage >= _formsTotalPages) return;
    final request = _formsRequest;
    setState(() {
      _formsLoadingMore = true;
      _formsLoadMoreError = null;
    });
    try {
      final r = await ApiClient().dio.get('/api/v1/forms/responses/my',
          options: ApiClient.forUser(ownerUid!),
          queryParameters: {'page': _formsPage + 1, 'per_page': _formsPerPage});
      final items = (r.data['items'] as List? ?? []).cast<Map<String, dynamic>>();
      if (!isOwner || request != _formsRequest) return;
      final seen = _forms.map((f) => f['id']).toSet();
      setState(() {
        _forms = [..._forms, ...items.where((f) => !seen.contains(f['id']))];
        _formsPage += 1;
        _formsTotalPages = (r.data['total_pages'] as num?)?.toInt() ?? _formsTotalPages;
        _formsLoadingMore = false;
      });
    } catch (error) {
      if (!mounted || !isOwner || request != _formsRequest) return;
      setState(() {
        _formsLoadingMore = false;
        _formsLoadMoreError = error;
      });
    }
  }

  Future<void> _loadHonours() async {
    if (!isOwner) return;
    final request = ++_honoursRequest;
    setState(() {
      _honoursLoading = true;
      _honoursError = null;
    });
    try {
      final r = await ApiClient().dio.get('/api/v1/honours/my',
          options: ApiClient.forUser(ownerUid!));
      final items = (r.data as List? ?? []).cast<Map<String, dynamic>>();
      if (!isOwner || request != _honoursRequest) return;
      setState(() {
        _honours = items;
        _honoursLoading = false;
      });
    } catch (error) {
      if (!isOwner || request != _honoursRequest) return;
      setState(() {
        _honoursError = error;
        _honoursLoading = false;
      });
    }
  }

  String _formatDate(dynamic raw) {
    final d = raw is String ? DateTime.tryParse(raw)?.toLocal() : null;
    return d == null ? '-' : '${d.day}/${d.month}/${d.year}';
  }

  Widget _buildRetry(String message, VoidCallback onRetry) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: _retryContent(message, onRetry),
      ),
    );
  }

  Widget _retryContent(String message, VoidCallback onRetry) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(message, textAlign: TextAlign.center),
        TextButton(onPressed: onRetry, child: Text(_label('Try again', 'फिर से कोशिश करें'))),
      ],
    );
  }

  Widget _buildEmpty(String message, {Future<void> Function()? onRefresh}) {
    final empty = Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          message,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 15, color: ThemeConfig.textSecondary),
        ),
      ),
    );
    if (onRefresh == null) return empty;
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [SliverFillRemaining(hasScrollBody: false, child: empty)],
      ),
    );
  }

  Widget _buildSubmissionCard({
    required String title,
    VoidCallback? onTap,
    String? desc,
    required String date,
    required String status,
    required Color color,
  }) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      color: ThemeConfig.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: ThemeConfig.divider),
      ),
      child: ListTile(
        onTap: onTap,
        contentPadding: const EdgeInsets.all(16),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (desc != null) ...[
              const SizedBox(height: 4),
              Text(desc, style: const TextStyle(color: ThemeConfig.textSecondary, fontSize: 12)),
            ],
            const SizedBox(height: 8),
            Text(_label('Submitted on $date', 'जमा तिथि: $date'), style: const TextStyle(color: ThemeConfig.textHint, fontSize: 11)),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: color.withOpacity(0.1),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                status,
                style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFormsTab(bool loggedIn) {
    final loadError = _failureText(_formsError) ??
        _label('Could not load form submissions.', 'फ़ॉर्म आवेदन लोड नहीं हो सके।');
    if (_forms.isEmpty) {
      if (_formsLoading) return const Center(child: CircularProgressIndicator());
      if (_formsError != null) return _buildRetry(loadError, _loadForms);
      return _buildEmpty(
        _label('No form submissions yet.', 'आपने अभी तक कोई फ़ॉर्म जमा नहीं किया है।'),
        onRefresh: loggedIn ? _loadForms : null,
      );
    }
    final errorRows = _formsError != null ? 1 : 0;
    return RefreshIndicator(
      onRefresh: _loadForms,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        itemCount: errorRows + _forms.length + (_formsPage < _formsTotalPages ? 1 : 0),
        itemBuilder: (context, index) {
          if (index < errorRows) return _retryContent(loadError, _loadForms);
          final itemIndex = index - errorRows;
          if (itemIndex == _forms.length) {
            return Center(
              child: _formsLoadingMore
                  ? const Padding(
                      padding: EdgeInsets.all(12),
                      child: CircularProgressIndicator(),
                    )
                  : TextButton(
                      onPressed: _formsLoading ? null : _loadMoreForms,
                      child: Text(
                        _moreFormsLabel(),
                        textAlign: TextAlign.center,
                      ),
                    ),
            );
          }
          final form = _forms[itemIndex];
          final title = form['form_title']?.toString() ?? '-';
          final id = int.tryParse('${form['id']}');
          return _buildSubmissionCard(
            title: title,
            onTap: id == null ? null : () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => FormResponsesScreen.mine(responseId: id, title: title),
              ),
            ),
            date: _formatDate(form['submitted_at']),
            status: _label('Received', 'प्राप्त हुआ'),
            color: ThemeConfig.info,
          );
        },
      ),
    );
  }

  Widget _buildHonoursTab(bool loggedIn) {
    final loadError = _failureText(_honoursError) ??
        _label('Could not load honour applications.', 'सम्मान आवेदन लोड नहीं हो सके।');
    if (_honours.isEmpty) {
      if (_honoursLoading) return const Center(child: CircularProgressIndicator());
      if (_honoursError != null) return _buildRetry(loadError, _loadHonours);
      return _buildEmpty(
        _label('No honour applications yet.', 'आपका कोई सम्मान आवेदन नहीं है।'),
        onRefresh: loggedIn ? _loadHonours : null,
      );
    }
    final errorRows = _honoursError != null ? 1 : 0;
    return RefreshIndicator(
      onRefresh: _loadHonours,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        itemCount: errorRows + _honours.length,
        itemBuilder: (context, index) {
          if (index < errorRows) return _retryContent(loadError, _loadHonours);
          final itemIndex = index - errorRows;
          final honour = _honours[itemIndex];
          final isBhamashah = honour['type'] == 'bhamashah';
          final status = honour['status']?.toString() ?? 'pending';
          final (label, color) = switch (status) {
            'approved' => (_label('Approved', 'स्वीकृत'), ThemeConfig.success),
            'rejected' => (_label('Rejected', 'अस्वीकृत'), ThemeConfig.error),
            _ => (_label('Pending', 'लंबित'), ThemeConfig.warning),
          };
          return _buildSubmissionCard(
            title: isBhamashah ? _label('Bhamashah honour application', 'भामाशाह सम्मान आवेदन') : _label('Pratibha honour application', 'प्रतिभा सम्मान आवेदन'),
            desc: honour['name']?.toString(),
            date: _formatDate(honour['created_at']),
            status: label,
            color: color,
          );
        },
      ),
    );
  }

  Widget _buildScholarshipsTab(BuildContext context, bool loggedIn) {
    final provider = context.watch<ScholarshipProvider>();
    if (loggedIn && provider.applicationsLoading && provider.applications.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    final applicationError = provider.applicationsError;
    final moreError = provider.applicationsLoadMoreError;
    final loadError = _failureText(applicationError) ??
        _label('Could not load scholarship applications.', 'छात्रवृत्ति आवेदन लोड नहीं हो सके।');
    if (!loggedIn || provider.applications.isEmpty) {
      if (loggedIn && applicationError != null) {
        return _buildRetry(loadError, provider.fetchMyApplications);
      }
      return _buildEmpty(
        _label('No scholarship applications yet.', 'आपका कोई छात्रवृत्ति आवेदन नहीं है।'),
        onRefresh: loggedIn ? provider.fetchMyApplications : null,
      );
    }
    final apps = provider.applications;
    final errorRows = applicationError != null ? 1 : 0;
    final showLoadMore = provider.hasMoreApplications && applicationError == null;
    return RefreshIndicator(
      onRefresh: provider.fetchMyApplications,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        itemCount: errorRows + apps.length + (showLoadMore ? 1 : 0),
        itemBuilder: (context, index) {
          if (index < errorRows) {
            return _retryContent(loadError, provider.fetchMyApplications);
          }
          final appIndex = index - errorRows;
          if (appIndex == apps.length) {
            if (provider.applicationsLoadingMore) {
              return const Center(
                child: Padding(
                  padding: EdgeInsets.all(12),
                  child: CircularProgressIndicator(),
                ),
              );
            }
            if (moreError != null) {
              return _retryContent(
                _failureText(moreError) ??
                    _label('Could not load more applications.', 'और आवेदन लोड नहीं हो सके।'),
                provider.loadMoreApplications,
              );
            }
            return Center(
              child: TextButton(
                onPressed: provider.applicationsLoading
                    ? null
                    : provider.loadMoreApplications,
                child: Text(_label('Load more', 'और देखें')),
              ),
            );
          }
          final app = apps[appIndex];
          final (label, color) = switch (app.status) {
            'approved' => (_label('Approved', 'स्वीकृत'), ThemeConfig.success),
            'rejected' => (_label('Rejected', 'अस्वीकृत'), ThemeConfig.error),
            _ => (_label('Pending', 'लंबित'), ThemeConfig.warning),
          };
          return _buildSubmissionCard(
            title: app.scholarshipTitle ?? _label('Scholarship #${app.scholarshipId}', 'छात्रवृत्ति #${app.scholarshipId}'),
            date: _formatDate(app.appliedAt),
            status: label,
            color: color,
          );
        },
      ),
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 4.0),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        spacing: 8,
        runSpacing: 2,
        children: [
          Text(label, style: const TextStyle(color: ThemeConfig.textSecondary, fontSize: 13)),
          Text(value, style: const TextStyle(fontWeight: FontWeight.bold, color: ThemeConfig.textPrimary, fontSize: 13)),
        ],
      ),
    );
  }
}
