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

  List<MembershipRequestModel> get myRequests => _myRequests;
  bool get isLoading => _isLoading;
  String? get error => _error;
  bool get hasLoadError => _hasLoadError;

  MembershipRequestModel? get latestRequest {
    if (_myRequests.isEmpty) return null;
    return _myRequests.first;
  }

  Future<void> fetchMyRequests() async {
    final requestId = ++_loadRequestId;
    _isLoading = true;
    _error = null;
    _hasLoadError = false;
    notifyListeners();

    try {
      final client = ApiClient().dio;
      final response = await client.get('/api/v1/memberships/my?page=1&per_page=5');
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
    bool isEnglish = false,
  }) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final client = ApiClient().dio;
      final response = await client.post('/api/v1/memberships/apply', data: data);

      if (response.statusCode == 201) {
        await fetchMyRequests();
        return true;
      }
    } catch (e) {
      _error = apiErrorText(e, isEnglish: isEnglish);
    } finally {
      _isLoading = false;
      notifyListeners();
    }
    return false;
  }
}
