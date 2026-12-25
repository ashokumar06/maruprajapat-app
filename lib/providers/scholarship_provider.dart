import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import '../services/api_client.dart';

class ScholarshipModel {
  final int id;
  final String title;
  final String? description;
  final String scholarshipType;
  final String? eligibility;
  final String? applicationDeadline;
  final String? externalLink;
  final bool isActive;

  ScholarshipModel({
    required this.id,
    required this.title,
    this.description,
    required this.scholarshipType,
    this.eligibility,
    this.applicationDeadline,
    this.externalLink,
    this.isActive = true,
  });

  factory ScholarshipModel.fromJson(Map<String, dynamic> json) {
    return ScholarshipModel(
      id: json['id'],
      title: json['title'] ?? '',
      description: json['description'],
      scholarshipType: json['scholarship_type']?.toString() ?? '',
      eligibility: json['eligibility'],
      applicationDeadline: json['application_deadline'],
      externalLink: json['external_link'],
      isActive: json['is_active'] as bool? ?? true,
    );
  }
}

class ScholarshipApplicationModel {
  final int id;
  final int scholarshipId;
  final String? scholarshipTitle;
  final String status;
  final String? appliedAt;

  ScholarshipApplicationModel({
    required this.id,
    required this.scholarshipId,
    this.scholarshipTitle,
    required this.status,
    this.appliedAt,
  });

  factory ScholarshipApplicationModel.fromJson(Map<String, dynamic> json) {
    return ScholarshipApplicationModel(
      id: json['id'],
      scholarshipId: json['scholarship_id'],
      scholarshipTitle: json['scholarship_title'],
      status: json['status']?.toString() ?? 'pending',
      appliedAt: json['applied_at'],
    );
  }
}

/// Result of an apply call: [success] true on 201; [message] is user-facing text.
class ScholarshipApplyResult {
  final bool success;
  final bool alreadyApplied;
  final String message;

  const ScholarshipApplyResult(this.success, this.message, {this.alreadyApplied = false});
}

class ScholarshipProvider with ChangeNotifier {
  static const int _perPage = 20;

  List<ScholarshipModel> _scholarships = [];
  bool _isLoading = false;
  bool _isLoadingMore = false;
  Object? _loadError;
  Object? _loadMoreError;
  int _page = 1;
  int _totalPages = 1;
  int _listRequest = 0;
  bool _activeOnly = true;

  List<ScholarshipApplicationModel> _applications = [];
  bool _applicationsLoading = false;
  Object? _applicationsError;
  bool _applicationsLoadingMore = false;
  Object? _applicationsLoadMoreError;
  int _applicationsPage = 1;
  int _applicationsTotalPages = 1;
  int _appsRequest = 0;

  final Set<int> _appliedIds = {};
  int _sessionGeneration = 0;

  List<ScholarshipModel> get scholarships => _scholarships;
  bool get isLoading => _isLoading;
  bool get isLoadingMore => _isLoadingMore;
  bool get hasLoadError => _loadError != null;
  Object? get loadError => _loadError;
  bool get hasLoadMoreError => _loadMoreError != null;
  Object? get loadMoreError => _loadMoreError;
  bool get hasMore => _page < _totalPages;
  List<ScholarshipApplicationModel> get applications => _applications;
  bool get applicationsLoading => _applicationsLoading;
  Object? get applicationsError => _applicationsError;
  bool get applicationsLoadingMore => _applicationsLoadingMore;
  Object? get applicationsLoadMoreError => _applicationsLoadMoreError;
  bool get hasMoreApplications => _applicationsPage < _applicationsTotalPages;
  bool isApplied(int id) => _appliedIds.contains(id);

  String? _uid;

  void bindUser(String? uid) {
    if (_uid == uid) return;
    _uid = uid;
    reset();
  }

  /// Clears all per-user state (call on logout).
  void reset() {
    _sessionGeneration++;
    _listRequest++;
    _appsRequest++;
    _scholarships = [];
    _isLoading = false;
    _isLoadingMore = false;
    _loadError = null;
    _loadMoreError = null;
    _page = 1;
    _totalPages = 1;
    _applications = [];
    _applicationsLoading = false;
    _applicationsError = null;
    _applicationsLoadingMore = false;
    _applicationsLoadMoreError = null;
    _applicationsPage = 1;
    _applicationsTotalPages = 1;
    _appliedIds.clear();
    notifyListeners();
  }

  Future<ScholarshipModel?> fetchScholarship(int id) async {
    try {
      final res = await ApiClient().dio.get('/api/v1/scholarships/$id');
      return ScholarshipModel.fromJson(res.data as Map<String, dynamic>);
    } on DioException catch (error) {
      if (error.response?.statusCode == 404) return null;
      rethrow;
    }
  }

  /// Admin screens pass [activeOnly] false to also see closed scholarships.
  Future<void> fetchScholarships({bool activeOnly = true}) async {
    _activeOnly = activeOnly;
    final request = ++_listRequest;
    _isLoading = true;
    _isLoadingMore = false;
    _loadError = null;
    _loadMoreError = null;
    notifyListeners();
    try {
      final res = await ApiClient().dio.get(
        '/api/v1/scholarships/',
        queryParameters: {'page': 1, 'per_page': _perPage, 'active_only': _activeOnly},
      );
      if (request != _listRequest) return;
      final totalPages = res.data['total_pages'] as int? ?? 1;
      _scholarships = (res.data['items'] as List)
          .map((item) => ScholarshipModel.fromJson(item))
          .toList();
      _page = 1;
      _totalPages = totalPages;
    } catch (error) {
      if (request == _listRequest) _loadError = error;
    } finally {
      if (request == _listRequest) {
        _isLoading = false;
        notifyListeners();
      }
    }
  }

  Future<void> loadMore() async {
    if (_isLoading || _isLoadingMore || !hasMore) return;
    final request = _listRequest;
    _isLoadingMore = true;
    _loadMoreError = null;
    notifyListeners();
    try {
      final res = await ApiClient().dio.get(
        '/api/v1/scholarships/',
        queryParameters: {
          'page': _page + 1,
          'per_page': _perPage,
          'active_only': _activeOnly,
        },
      );
      if (request != _listRequest) return;
      final totalPages = res.data['total_pages'] as int? ?? _totalPages;
      final known = _scholarships.map((s) => s.id).toSet();
      _scholarships = [
        ..._scholarships,
        ...(res.data['items'] as List)
            .map((item) => ScholarshipModel.fromJson(item))
            .where((s) => !known.contains(s.id)),
      ];
      _page += 1;
      _totalPages = totalPages;
    } catch (error) {
      if (request == _listRequest) _loadMoreError = error;
    } finally {
      if (request == _listRequest) {
        _isLoadingMore = false;
        notifyListeners();
      }
    }
  }

  Future<ScholarshipApplyResult> apply(int id, {bool isEnglish = false}) async {
    final uid = _uid;
    if (uid == null) {
      return ScholarshipApplyResult(false, isEnglish ? 'Please sign in.' : 'कृपया लॉग इन करें।');
    }
    final sessionGeneration = _sessionGeneration;
    try {
      final res = await ApiClient().dio.post(
        '/api/v1/scholarships/$id/apply',
        options: ApiClient.forUser(uid),
        data: {'document_urls': null},
      );
      if (sessionGeneration == _sessionGeneration) {
        _appliedIds.add(id);
        notifyListeners();
      }
      return ScholarshipApplyResult(
        true,
        isEnglish ? 'Application submitted.' : res.data['message']?.toString() ?? 'आवेदन सफलतापूर्वक जमा हो गया',
      );
    } on DioException catch (e) {
      final code = e.response?.statusCode;
      final data = e.response?.data;
      final detail = data is Map && data['detail'] is String ? data['detail'] as String : null;
      if (code == 409) {
        if (sessionGeneration == _sessionGeneration) {
          _appliedIds.add(id);
          notifyListeners();
        }
        return ScholarshipApplyResult(false, isEnglish ? 'You have already applied.' : detail ?? 'आपने पहले से आवेदन किया है', alreadyApplied: true);
      }
      if (code == 400) {
        return ScholarshipApplyResult(false, isEnglish ? 'The application deadline has passed.' : detail ?? 'आवेदन की अंतिम तिथि निकल चुकी है');
      }
      if (code == 404) {
        return ScholarshipApplyResult(false, isEnglish ? 'Scholarship unavailable.' : detail ?? 'छात्रवृत्ति उपलब्ध नहीं है');
      }
      return ScholarshipApplyResult(false, isEnglish ? 'Could not submit application. Try again.' : 'आवेदन जमा नहीं हो सका। फिर से कोशिश करें।');
    } catch (_) {
      return ScholarshipApplyResult(false, isEnglish ? 'Could not submit application. Try again.' : 'आवेदन जमा नहीं हो सका। फिर से कोशिश करें।');
    }
  }

  /// Admin only (POST /scholarships/). Returns null on success, else an error message.
  Future<String?> createScholarship({
    required String uid,
    bool isEnglish = false,
    required String title,
    required String scholarshipType,
    String? description,
    String? eligibility,
    String? applicationDeadline,
    String? externalLink,
  }) async {
    String? opt(String? v) => (v == null || v.trim().isEmpty) ? null : v.trim();
    final failed = isEnglish ? 'Could not add scheme.' : 'योजना जोड़ी नहीं जा सकी।';
    try {
      final res = await ApiClient().dio.post('/api/v1/scholarships/', options: ApiClient.forUser(uid), data: {
        'title': title.trim(),
        'scholarship_type': scholarshipType,
        if (opt(description) != null) 'description': opt(description),
        if (opt(eligibility) != null) 'eligibility': opt(eligibility),
        if (opt(applicationDeadline) != null)
          'application_deadline': opt(applicationDeadline),
        if (opt(externalLink) != null) 'external_link': opt(externalLink),
      });
      return res.statusCode == 201 ? null : failed;
    } on DioException catch (e) {
      if (isEnglish) return failed;
      final data = e.response?.data;
      if (data is Map && data['detail'] is String) return data['detail'] as String;
      return failed;
    } catch (_) {
      return failed;
    }
  }

  /// Admin only (PATCH /scholarships/{id}). Sends only the given fields.
  /// Returns null on success, else an error message.
  Future<String?> updateScholarship(int id, Map<String, dynamic> changes, {required String uid, bool isEnglish = false}) async {
    final failed = isEnglish ? 'Could not update scheme.' : 'योजना अपडेट नहीं हो सकी।';
    try {
      final res = await ApiClient().dio.patch('/api/v1/scholarships/$id', options: ApiClient.forUser(uid), data: changes);
      return res.statusCode == 200 ? null : failed;
    } on DioException catch (e) {
      if (isEnglish) {
        return switch (e.response?.statusCode) {
          404 => "Scheme not found.",
          400 => "The deadline has passed.",
          _ => failed,
        };
      }
      final data = e.response?.data;
      if (data is Map && data['detail'] is String) return data['detail'] as String;
      return failed;
    } catch (_) {
      return failed;
    }
  }

  Future<void> fetchMyApplications() => _fetchApplicationsPage(1);

  Future<void> loadMoreApplications() async {
    if (_applicationsLoading ||
        _applicationsLoadingMore ||
        _applicationsError != null ||
        !hasMoreApplications) {
      return;
    }
    await _fetchApplicationsPage(_applicationsPage + 1);
  }

  Future<void> _fetchApplicationsPage(int page) async {
    final uid = _uid;
    if (uid == null) return;
    final firstPage = page == 1;
    final request = firstPage ? ++_appsRequest : _appsRequest;
    _applicationsLoading = firstPage;
    _applicationsLoadingMore = !firstPage;
    _applicationsError = null;
    _applicationsLoadMoreError = null;
    notifyListeners();
    try {
      final res = await ApiClient().dio.get(
        '/api/v1/scholarships/applications/my',
        options: ApiClient.forUser(uid),
        queryParameters: {'page': page, 'per_page': 50},
      );
      if (request != _appsRequest) return;
      final totalPages = res.data['total_pages'] as int;
      final items = (res.data['items'] as List)
          .map((item) => ScholarshipApplicationModel.fromJson(item))
          .toList();
      if (firstPage) {
        _applications = items;
      } else {
        final knownIds = _applications.map((item) => item.id).toSet();
        _applications = [
          ..._applications,
          ...items.where((item) => knownIds.add(item.id)),
        ];
      }
      _applicationsPage = page;
      _applicationsTotalPages = totalPages;
      _appliedIds.addAll(items.map((item) => item.scholarshipId));
    } catch (error) {
      if (request == _appsRequest) {
        if (firstPage) {
          _applicationsError = error;
        } else {
          _applicationsLoadMoreError = error;
        }
      }
    } finally {
      if (request == _appsRequest) {
        _applicationsLoading = false;
        _applicationsLoadingMore = false;
        notifyListeners();
      }
    }
  }
}
