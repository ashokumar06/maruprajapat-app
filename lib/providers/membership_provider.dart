import 'package:flutter/material.dart';
import '../services/api_client.dart';
import '../models/membership_model.dart';
import '../services/api_error.dart';

class MembershipProvider extends ChangeNotifier {
  List<MembershipRequestModel> _myRequests = [];
  bool _isLoading = false;
  String? _error;
  bool _hasLoadError = false;
  int _loadRequestId = 0;

  String? _uid;
  int _session = 0;

  void bindUser(String? uid) {
    if (_uid == uid) return;
    _uid = uid;
    _session++;
    _loadRequestId++;
    _myRequests = [];
    _isLoading = false;
    _error = null;
    _hasLoadError = false;
    notifyListeners();
  }

  List<MembershipRequestModel> get myRequests => _myRequests;
  bool get isLoading => _isLoading;
  String? get error => _error;
  bool get hasLoadError => _hasLoadError;

  MembershipRequestModel? latestFor(String? uid) => uid == _uid ? latestRequest : null;

  MembershipRequestModel? get latestRequest {
    if (_myRequests.isEmpty) return null;
    return _myRequests.first;
  }

  Future<void> fetchMyRequests() async {
    final uid = _uid;
    if (uid == null) return;
    final requestId = ++_loadRequestId;
    _isLoading = true;
    _error = null;
    _hasLoadError = false;
    notifyListeners();

    try {
      final client = ApiClient().dio;
      final response = await client.get('/api/v1/memberships/my?page=1&per_page=5', options: ApiClient.forUser(uid));
      if (requestId != _loadRequestId) return;

      final data = response.data;
      if (response.statusCode != 200 || data is! Map || data['success'] != true) {
        throw const FormatException('Invalid membership list response');
      }
      _myRequests = (data['items'] as List)
          .map((e) => MembershipRequestModel.fromJson(e))
          .toList();
    } catch (e) {
      if (requestId != _loadRequestId) return;
      _hasLoadError = true;
      _error = apiErrorText(e);
    } finally {
      if (requestId == _loadRequestId) {
        _isLoading = false;
        notifyListeners();
      }
    }
  }

  Future<bool> applyForMembership(
    Map<String, dynamic> data, {
    required String uid,
    bool isEnglish = false,
  }) async {
    if (_uid != uid) return false;
    final session = _session;
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final client = ApiClient().dio;
      final response = await client.post('/api/v1/memberships/apply', data: data, options: ApiClient.forUser(uid));
      if (session != _session) return false;

      if (response.statusCode == 201) {
        await fetchMyRequests();
        return session == _session;
      }
    } catch (e) {
      if (session != _session) return false;
      _error = apiErrorText(e, isEnglish: isEnglish);
    } finally {
      if (session == _session) {
        _isLoading = false;
        notifyListeners();
      }
    }
    return false;
  }
}
