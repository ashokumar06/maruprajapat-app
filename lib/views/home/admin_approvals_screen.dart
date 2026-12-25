import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../config/theme_config.dart';
import '../../services/api_client.dart';
import '../../services/api_error.dart';
import '../widgets/directory_app_bar.dart';
import '../widgets/route_owner.dart';
import 'photo_url.dart';

class AdminApprovalsScreen extends StatefulWidget {
  const AdminApprovalsScreen({super.key});

  @override
  State<AdminApprovalsScreen> createState() => _AdminApprovalsScreenState();
}

class _AdminApprovalsScreenState extends State<AdminApprovalsScreen> with SingleTickerProviderStateMixin, RouteOwner<AdminApprovalsScreen> {
  late TabController _tabController;
  final List<dynamic> _pendingList = [];
  final List<dynamic> _correctionList = [];
  final List<dynamic> _approvedList = [];
  final List<dynamic> _rejectedList = [];
  final Set<int> _expandedCardIds = {};
  final Set<int> _loadedRequestIds = {};
  bool _isLoading = false;
  bool _isReviewing = false;
  Object? _loadError;
  bool _isLoadingMore = false;
  Object? _loadMoreError;
  int _page = 0;
  int _totalPages = 0;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    _fetchRequests();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _fetchRequests({int page = 1}) async {
    if (!isOwner || _isLoadingMore) return;

    final isFirstPage = page == 1;
    setState(() {
      if (isFirstPage) {
        _isLoading = true;
        _loadError = null;
        _loadMoreError = null;
        _page = 0;
        _totalPages = 0;
        _loadedRequestIds.clear();
        _pendingList.clear();
        _correctionList.clear();
        _approvedList.clear();
        _rejectedList.clear();
      } else {
        _isLoadingMore = true;
        _loadMoreError = null;
      }
    });

    try {
      final response = await ApiClient().dio.get(
        '/api/v1/memberships/',
        options: ApiClient.forUser(ownerUid!),
        queryParameters: {'page': page, 'per_page': 50},
      );
      if (!mounted || !isOwner) return;

      final data = response.data;
      if (response.statusCode != 200 || data is! Map || data['success'] != true) {
        throw const FormatException('Invalid membership response');
      }
      final items = data['items'];
      final totalPages = data['total_pages'];
      if (totalPages is! int || items is! List ||
          items.any((item) => item is! Map || item['id'] is! int)) {
        throw const FormatException('Invalid membership page');
      }

      for (final item in items) {
        if (!_loadedRequestIds.add(item['id'] as int)) continue;
        final status = item['status'];
        if (status == 'pending') {
          _pendingList.add(item);
        } else if (status == 'correction_needed') {
          _correctionList.add(item);
        } else if (status == 'approved') {
          _approvedList.add(item);
        } else {
          _rejectedList.add(item);
        }
      }
      _page = page;
      _totalPages = totalPages;
    } catch (error) {
      if (!mounted || !isOwner) return;
      _loadError = isFirstPage ? error : null;
      _loadMoreError = isFirstPage ? null : error;
    } finally {
      if (isOwner) {
        setState(() {
          _isLoading = false;
          _isLoadingMore = false;
        });
      }
    }
  }

  Future<void> _reviewApplication(int id, String status, String? note, bool isEnglish) async {
    if (!isOwner || _isLoading || _isLoadingMore || _isReviewing) return;

    setState(() {
      _isLoading = true;
      _isReviewing = true;
    });
    try {
      final client = ApiClient().dio;
      final response = await client.patch(
        '/api/v1/memberships/$id/review',
        options: ApiClient.forUser(ownerUid!),
        data: {
          'status': status,
          'admin_note': note,
        },
      );

      if (response.statusCode == 200) {
        if (!mounted || !isOwner) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(isEnglish ? 'Application updated successfully' : 'आवेदन सफलतापूर्वक अपडेट कर दिया गया'),
            backgroundColor: ThemeConfig.success,
          ),
        );
        await _fetchRequests();
      }
    } catch (e) {
      if (!mounted || !isOwner) return;
      final alreadyReviewed = e is DioException && e.response?.statusCode == 409;
      final message = alreadyReviewed
          ? (isEnglish ? 'This application has already been reviewed' : 'इस आवेदन की समीक्षा पहले ही हो चुकी है')
          : apiFailureReason(e, isEnglish) ??
              (isEnglish ? 'Failed to update application' : 'आवेदन अपडेट करने में विफल');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: ThemeConfig.error,
        ),
      );
      if (alreadyReviewed) {
        await _fetchRequests();
      }
    } finally {
      if (isOwner) {
        setState(() {
          _isLoading = false;
          _isReviewing = false;
        });
      }
    }
  }

  void _showReviewDialog(int id, String status, bool isEnglish) {
    if (!isOwner || _isLoadingMore) return;

    final noteController = TextEditingController();
    Widget buildDialog(BuildContext context) {
      String title = '';
      if (status == 'approved') {
        title = isEnglish ? 'Approve Application' : 'आवेदन स्वीकार करें';
      } else if (status == 'rejected') {
        title = isEnglish ? 'Reject Application' : 'आवेदन अस्वीकार करें';
      } else {
        title = isEnglish ? 'Request Correction' : 'सुधार के लिए भेजें';
      }

      return AlertDialog(
        scrollable: true,
        title: Text(title),
        content: TextField(
          controller: noteController,
          decoration: InputDecoration(
            hintText: isEnglish ? 'Enter note (optional)...' : 'टिप्पणी दर्ज करें (वैकल्पिक)...',
            border: const OutlineInputBorder(),
          ),
          maxLines: 3,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(isEnglish ? 'Cancel' : 'रद्द करें'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              _reviewApplication(
                id,
                status,
                noteController.text.trim().isNotEmpty ? noteController.text.trim() : null,
                isEnglish
              );
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: status == 'approved' ? ThemeConfig.success : ThemeConfig.error,
            ),
            child: Text(isEnglish ? 'Confirm' : 'पुष्टि करें', style: const TextStyle(color: Colors.white)),
          ),
        ],
      );
    }

    showDialog(
      context: context,
      builder: (_) => StreamBuilder<User?>(
        stream: FirebaseAuth.instance.authStateChanges(),
        initialData: FirebaseAuth.instance.currentUser,
        builder: (context, snapshot) {
          if (!isOwner || snapshot.data?.uid != ownerUid) {
            return AlertDialog(
              scrollable: true,
              content: Text(isEnglish
                  ? 'Account changed. Reopen this screen.'
                  : 'खाता बदल गया है। यह स्क्रीन फिर से खोलें।'),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(isEnglish ? 'Close' : 'बंद करें'),
                ),
              ],
            );
          }
          return buildDialog(context);
        },
      ),
    );
  }

  Widget _buildDetailRow(String label, String? value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 140,
            child: Text(
              '$label:',
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 13,
                color: ThemeConfig.textSecondary,
              ),
            ),
          ),
          Expanded(
            child: Text(
              (value == null || value.isEmpty) ? '-' : value,
              style: const TextStyle(
                fontSize: 13,
                color: ThemeConfig.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDocumentButton(String label, String? url, bool isEnglish) {
    if (url == null || url.isEmpty) return const SizedBox.shrink();
    return OutlinedButton.icon(
      icon: const Icon(Icons.file_present, size: 14),
      label: Text(
        label,
        style: const TextStyle(fontSize: 11),
      ),
      onPressed: () async {
        if (!isOwner) return;
        final uri = Uri.tryParse(url);
        try {
          if (uri != null &&
              uri.hasScheme &&
              await launchUrl(uri, mode: LaunchMode.externalApplication)) {
            return;
          }
        } on PlatformException {
          // Some platforms throw instead of returning false.
        }
        if (!mounted || !isOwner) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(isEnglish
                ? 'Could not open document'
                : 'दस्तावेज़ खोलने में असमर्थ'),
            backgroundColor: ThemeConfig.error,
          ),
        );
      },
      style: OutlinedButton.styleFrom(
        foregroundColor: ThemeConfig.primary,
        side: const BorderSide(color: ThemeConfig.primary, width: 1),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        minimumSize: const Size(100, 30),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      ),
    );
  }

  Widget _buildList(List<dynamic> list, bool isEnglish) {
    if (list.isEmpty) {
      return Center(
        child: Text(
          _page < _totalPages
                ? (isEnglish
                    ? 'No applications in the loaded pages.'
                    : 'लोड किए गए पेजों में कोई आवेदन नहीं मिला।')
                : (isEnglish ? 'No applications found.' : 'कोई आवेदन नहीं मिला।'),
          style: const TextStyle(color: ThemeConfig.textSecondary),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: list.length,
      itemBuilder: (context, index) {
        final req = list[index];
        final rawPhoto = req['profile_photo_url'];
        final photo = rawPhoto is String ? validatedPhotoUrl(rawPhoto) : null;
        final id = req['id'];
        final isExpanded = _expandedCardIds.contains(id);

        return Card(
          margin: const EdgeInsets.only(bottom: 16),
          color: ThemeConfig.surface,
          elevation: 2,
          shadowColor: Colors.black.withOpacity(0.05),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: ThemeConfig.border.withOpacity(0.5)),
          ),
          child: Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              key: PageStorageKey(id),
              initiallyExpanded: isExpanded,
              onExpansionChanged: (expanded) {
                setState(() {
                  if (expanded) {
                    _expandedCardIds.add(id);
                  } else {
                    _expandedCardIds.remove(id);
                  }
                });
              },
              leading: CircleAvatar(
                radius: 22,
                backgroundColor: ThemeConfig.primaryLight.withOpacity(0.3),
                foregroundImage: photo == null ? null : NetworkImage(photo),
                onForegroundImageError: photo == null ? null : (_, _) {},
                child: const Icon(Icons.person, color: ThemeConfig.primary),
              ),
              title: Text(
                req['full_name'] ?? (isEnglish ? 'Unknown' : 'अज्ञात'),
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: ThemeConfig.textPrimary,
                ),
              ),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${isEnglish ? "Location" : "स्थान"}: ${req['village'] ?? ''}, ${req['district'] ?? ''}',
                    style: const TextStyle(fontSize: 12, color: ThemeConfig.textSecondary),
                  ),
                  const SizedBox(height: 4),
                  _buildStatusBadge(req['status'], isEnglish),
                ],
              ),
              trailing: Icon(
                isExpanded ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
                color: ThemeConfig.textSecondary,
              ),
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Divider(height: 1, color: ThemeConfig.divider),
                      const SizedBox(height: 12),
                      
                      // User Details Grid
                      _buildDetailRow(isEnglish ? "Father's Name" : "पिता का नाम", req['father_name']),
                      _buildDetailRow(isEnglish ? "Mother's Name" : "माता का नाम", req['mother_name']),
                      _buildDetailRow(isEnglish ? "Gotra" : "गोत्र", req['gotra']),
                      _buildDetailRow(isEnglish ? "Phone Number" : "मोबाइल नंबर", req['contact_number']),
                      _buildDetailRow(isEnglish ? "Occupation" : "व्यवसाय", req['occupation']),
                      _buildDetailRow(isEnglish ? "Education" : "शिक्षा", req['education']),
                      _buildDetailRow(isEnglish ? "Reference Person" : "संदर्भ व्यक्ति", req['reference_person']),

                      // Documents Row
                      if ((req['aadhaar_front_url'] != null && req['aadhaar_front_url'].toString().isNotEmpty) ||
                          (req['aadhaar_back_url'] != null && req['aadhaar_back_url'].toString().isNotEmpty)) ...[
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            _buildDocumentButton(
                              isEnglish ? "Aadhaar Front" : "आधार फ्रंट", 
                              req['aadhaar_front_url'], 
                              isEnglish
                            ),
                            _buildDocumentButton(
                              isEnglish ? "Aadhaar Back" : "आधार बैक", 
                              req['aadhaar_back_url'], 
                              isEnglish
                            ),
                          ],
                        ),
                      ],

                      if (req['admin_note'] != null) ...[
                        const SizedBox(height: 12),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: ThemeConfig.error.withOpacity(0.05),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: ThemeConfig.error.withOpacity(0.15)),
                          ),
                          child: Text(
                            '${isEnglish ? "Admin Note" : "एडमिन टिप्पणी"}: ${req['admin_note']}',
                            style: const TextStyle(
                              fontSize: 13,
                              color: ThemeConfig.error,
                              fontStyle: FontStyle.italic,
                            ),
                          ),
                        ),
                      ],

                      if (req['status'] == 'pending' ||
                          req['status'] == 'correction_needed') ...[
                        const SizedBox(height: 16),
                        const Divider(height: 1, color: ThemeConfig.divider),
                        const SizedBox(height: 12),
                        
                        // Smaller, Clean Buttons
                        Wrap(
                          alignment: WrapAlignment.end,
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            if (req['status'] == 'pending')
                              OutlinedButton(
                                onPressed: _isLoadingMore
                                    ? null
                                    : () => _showReviewDialog(id, 'correction_needed', isEnglish),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: ThemeConfig.primary,
                                  side: const BorderSide(color: ThemeConfig.primary, width: 1.2),
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                  minimumSize: const Size(80, 32),
                                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                  textStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                ),
                                child: Text(isEnglish ? 'Correction' : 'सुधार आवश्यक'),
                              ),
                            OutlinedButton(
                              onPressed: _isLoadingMore
                                  ? null
                                  : () => _showReviewDialog(id, 'rejected', isEnglish),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: ThemeConfig.error,
                                side: const BorderSide(color: ThemeConfig.error, width: 1.2),
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                minimumSize: const Size(80, 32),
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                textStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                              ),
                              child: Text(isEnglish ? 'Reject' : 'अस्वीकार करें'),
                            ),
                            ElevatedButton(
                              onPressed: _isLoadingMore
                                  ? null
                                  : () => _showReviewDialog(id, 'approved', isEnglish),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: ThemeConfig.success,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                minimumSize: const Size(80, 32),
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                textStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                                elevation: 1,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                              ),
                              child: Text(isEnglish ? 'Approve' : 'स्वीकार करें'),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildStatusBadge(String status, bool isEnglish) {
    Color color = Colors.orange;
    String label = isEnglish ? "Pending" : "लंबित";
    if (status == 'approved') {
      color = ThemeConfig.success;
      label = isEnglish ? "Approved" : "स्वीकृत";
    } else if (status == 'rejected') {
      color = ThemeConfig.error;
      label = isEnglish ? "Rejected" : "अस्वीकृत";
    } else if (status == 'correction_needed') {
      color = Colors.blue;
      label = isEnglish ? "Correction" : "सुधार आवश्यक";
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(label, style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.bold)),
    );
  }

  @override
  Widget buildOwnerView(BuildContext context) {
    final isEnglish = Localizations.localeOf(context).languageCode == 'en';
    final labelHeight = MediaQuery.textScalerOf(context).scale(16) * 1.6 + 16;
    final tabHeight = labelHeight < 48 ? 48.0 : labelHeight;

    final scaffold = Scaffold(
      backgroundColor: ThemeConfig.background,
      appBar: directoryAppBar(
        context,
        isEnglish ? 'Membership Approvals' : 'सदस्यता अनुमोदन',
        backgroundColor: Colors.transparent,
        actions: [
          IconButton(
            tooltip: isEnglish ? 'Refresh applications' : 'आवेदन रीफ़्रेश करें',
            onPressed: _isLoading || _isLoadingMore ? null : _fetchRequests,
            icon: const Icon(Icons.refresh),
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          labelColor: ThemeConfig.primary,
          unselectedLabelColor: ThemeConfig.textSecondary,
          indicatorColor: ThemeConfig.primary,
          tabs: [
            Tab(height: tabHeight, text: isEnglish ? 'Pending' : 'लंबित'),
            Tab(height: tabHeight, text: isEnglish ? 'Needs correction' : 'सुधार आवश्यक'),
            Tab(height: tabHeight, text: isEnglish ? 'Approved' : 'स्वीकृत'),
            Tab(height: tabHeight, text: isEnglish ? 'Rejected' : 'अस्वीकृत'),
          ],
        ),
      ),
      body: _buildBody(isEnglish),
    );
    return PopScope(canPop: !_isReviewing, child: scaffold);
  }

  Widget _buildBody(bool isEnglish) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator(color: ThemeConfig.primary));
    }

    if (_loadError != null) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                apiFailureReason(_loadError!, isEnglish) ??
                    (isEnglish ? 'Failed to load approval list' : 'अनुमोदन सूची लोड करने में विफल'),
                textAlign: TextAlign.center,
              ),
              TextButton(
                onPressed: _fetchRequests,
                child: Text(isEnglish ? 'Retry' : 'फिर से कोशिश करें'),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      children: [
        Expanded(
          child: TabBarView(
            controller: _tabController,
            children: [
              _buildList(_pendingList, isEnglish),
              _buildList(_correctionList, isEnglish),
              _buildList(_approvedList, isEnglish),
              _buildList(_rejectedList, isEnglish),
            ],
          ),
        ),
        if (_page < _totalPages)
          SafeArea(
            top: false,
            child: Column(
              children: [
                if (_loadMoreError != null)
                  Text(
                    apiFailureReason(_loadMoreError!, isEnglish) ??
                        (isEnglish
                            ? 'Failed to load more applications'
                            : 'और आवेदन लोड करने में विफल'),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                  ),
                TextButton(
                  onPressed: _isLoadingMore
                      ? null
                      : () => _fetchRequests(page: _page + 1),
                  child: Text(_isLoadingMore
                      ? (isEnglish ? 'Loading…' : 'लोड हो रहा है…')
                      : _loadMoreError != null
                          ? (isEnglish ? 'Retry' : 'फिर से कोशिश करें')
                          : (isEnglish ? 'Load more' : 'और लोड करें')),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
