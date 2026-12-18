import 'package:firebase_auth/firebase_auth.dart' show FirebaseAuth;
import 'package:flutter/foundation.dart';
import '../models/complaint_model.dart';
import '../services/api_client.dart';
import '../services/api_error.dart';

class ComplaintProvider extends ChangeNotifier {
  List<ComplaintModel> _myComplaints = [];
  List<ComplaintModel> _allComplaints = [];
  bool _isLoading = false;
  bool _listLoadFailed = false;
  Object? _listError;
  int _listRequestId = 0;
  String? _loadedListUrl;
  int _page = 0;
  int _totalPages = 0;
  bool _isLoadingMore = false;
  bool _loadMoreFailed = false;
  String? _error;
  Map<String, int> _stats = {};

  List<ComplaintModel> get myComplaints => _myComplaints;
  List<ComplaintModel> get allComplaints => _allComplaints;
  bool get isLoading => _isLoading;
  bool get listLoadFailed => _listLoadFailed;
  Object? get listError => _listError;
  String? get error => _error;

  /// Server error message from the last failed complaint action, or null.
  String? _actionError;
  String? get actionError => _actionError;

  Map<String, int> get stats => _stats;

  bool get hasMore => _loadedListUrl != null && _page < _totalPages;
  bool get isLoadingMore => _isLoadingMore;
  bool get loadMoreFailed => _loadMoreFailed;

  @override
  void dispose() {
    _listRequestId++;
    super.dispose();
  }

  Future<void> fetchMyComplaints({
    required String uid,
    String? status,
    bool loadMore = false,
  }) {
    String url = '/api/v1/complaints/my?per_page=50';
    if (status != null) url += '&status=$status';
    return _fetchComplaints(url, uid: uid, all: false, loadMore: loadMore);
  }

  Future<void> fetchAllComplaints({
    required String uid,
    String? status,
    String? category,
    bool loadMore = false,
  }) {
    String url = '/api/v1/complaints/?per_page=50';
    if (status != null) url += '&status=$status';
    if (category != null) url += '&category=$category';
    return _fetchComplaints(url, uid: uid, all: true, loadMore: loadMore);
  }

  Future<void> _fetchComplaints(
    String url, {
    required String uid,
    required bool all,
    required bool loadMore,
  }) async {
    if (loadMore &&
        (_isLoading || _isLoadingMore || !hasMore || _loadedListUrl != url)) {
      return;
    }

    final requestId = ++_listRequestId;
    final page = loadMore ? _page + 1 : 1;
    _isLoading = !loadMore;
    _isLoadingMore = loadMore;
    _listLoadFailed = false;
    _loadMoreFailed = false;
    _listError = null;
    _error = null;
    if (!loadMore) _loadedListUrl = null;
    notifyListeners();
    try {
      final r = await ApiClient().dio.get(
        '$url&page=$page',
        options: ApiClient.forUser(uid),
      );
      if (requestId != _listRequestId ||
          FirebaseAuth.instance.currentUser?.uid != uid) {
        return;
      }
      if (r.statusCode != 200) {
        throw StateError('Unexpected complaint list status: ${r.statusCode}');
      }

      final items = (r.data['items'] as List?) ?? [];
      final totalPages = r.data['total_pages'] as int;
      final complaints = items.map((e) => ComplaintModel.fromJson(e)).toList();
      var updated = complaints;
      if (loadMore) {
        final existing = all ? _allComplaints : _myComplaints;
        final seen = existing.map((complaint) => complaint.id).toSet();
        updated = [...existing, ...complaints.where((item) => seen.add(item.id))];
      }
      if (all) {
        _allComplaints = updated;
      } else {
        _myComplaints = updated;
      }
      _loadedListUrl = url;
      _page = page;
      _totalPages = totalPages;
    } catch (e) {
      if (requestId != _listRequestId ||
          FirebaseAuth.instance.currentUser?.uid != uid) {
        return;
      }
      _listLoadFailed = !loadMore;
      _loadMoreFailed = loadMore;
      _listError = e;
      _error = e.toString();
    }
    _isLoading = false;
    _isLoadingMore = false;
    notifyListeners();
  }

  Future<ComplaintModel?> fetchDetail(int id, {required String uid}) async {
    final dio = ApiClient().dio;
    final response = await dio.get('/api/v1/complaints/$id', options: ApiClient.forUser(uid));
    if (response.statusCode != 200) return null;

    return ComplaintModel.fromJson(response.data);
  }

  Future<ComplaintModel?> submitComplaint({
    required String uid,
    required String title,
    required String description,
    required String category,
    String? location,
    List<String>? imageUrls,
  }) async {
    try {
      final dio = ApiClient().dio;
      final r = await dio.post('/api/v1/complaints/', options: ApiClient.forUser(uid), data: {
        'title': title,
        'description': description,
        'category': category,
        'location': location,
        'image_urls': imageUrls,
      });
      if (r.statusCode == 201) {
        final c = ComplaintModel.fromJson(r.data);
        if (FirebaseAuth.instance.currentUser?.uid != uid) return null;
        return c;
      }
    } catch (e) {
      rethrow;
    }
    return null;
  }

  Future<bool> cancelComplaint(int id, String reason, {required String uid}) async {
    _actionError = null;
    try {
      final dio = ApiClient().dio;
      final r = await dio.post('/api/v1/complaints/$id/cancel', options: ApiClient.forUser(uid), data: {'reason': reason});
      return r.statusCode == 200;
    } catch (e) {
      if (FirebaseAuth.instance.currentUser?.uid != uid) return false;
      _actionError = apiServerErrorText(e);
    }
    return false;
  }

  Future<bool> confirmComplaint(int id, {required String uid}) async {
    _actionError = null;
    try {
      final dio = ApiClient().dio;
      final r = await dio.post('/api/v1/complaints/$id/confirm', options: ApiClient.forUser(uid));
      return r.statusCode == 200;
    } catch (e) {
      if (FirebaseAuth.instance.currentUser?.uid != uid) return false;
      _actionError = apiServerErrorText(e);
    }
    return false;
  }

  Future<bool> reopenComplaint(int id, String reason, {required String uid}) async {
    _actionError = null;
    try {
      final dio = ApiClient().dio;
      final r = await dio.post('/api/v1/complaints/$id/reopen', options: ApiClient.forUser(uid), data: {'reason': reason});
      return r.statusCode == 200;
    } catch (e) {
      if (FirebaseAuth.instance.currentUser?.uid != uid) return false;
      _actionError = apiServerErrorText(e);
    }
    return false;
  }

  Future<bool> updateStatus(int id, String status, {required String uid, String? note}) async {
    _actionError = null;
    try {
      final dio = ApiClient().dio;
      final r = await dio.patch('/api/v1/complaints/$id/status', options: ApiClient.forUser(uid), data: {
        'status': status,
        'resolution_note': note,
      });
      return r.statusCode == 200;
    } catch (e) {
      if (FirebaseAuth.instance.currentUser?.uid != uid) return false;
      _actionError = apiServerErrorText(e);
    }
    return false;
  }

  Future<void> fetchStats() async {
    try {
      final dio = ApiClient().dio;
      final r = await dio.get('/api/v1/complaints/stats/summary');
      if (r.statusCode == 200) {
        _stats = Map<String, int>.from(r.data.map((k, v) => MapEntry(k, v as int)));
        notifyListeners();
      }
    } catch (_) {}
  }
}
