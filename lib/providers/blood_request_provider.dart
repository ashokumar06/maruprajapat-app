import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart' show FirebaseAuth;
import 'package:flutter/material.dart';
import '../models/blood_request_model.dart';
import '../services/api_client.dart';
import '../services/api_error.dart';

const bloodGroups = ['A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-'];

class BloodRequestProvider extends ChangeNotifier {
  List<BloodRequestModel> _requests = [];
  bool _isLoading = false;
  Object? _error;
  int? _nextPage;
  int? _failedPage;
  String? _bloodGroup;
  int _requestToken = 0;

  String? _uid;

  void bindUser(String? uid) {
    if (_uid == uid) return;
    _uid = uid;
    _requestToken++;
    _requests = [];
    _isLoading = false;
    _error = null;
    _nextPage = _failedPage = null;
    _bloodGroup = null;
    notifyListeners();
  }

  List<BloodRequestModel> get requests => _requests;
  bool get isLoading => _isLoading;
  String? get error => errorMessage();

  String? errorMessage({bool isEnglish = false}) {
    if (_error == null) return null;
    if (_error is DioException) return apiErrorText(_error!, isEnglish: isEnglish);
    return isEnglish ? 'Could not load blood donation requests.' : 'रक्तदान अनुरोध लोड नहीं हो सके।';
  }

  bool get refreshFailed => _error != null && _failedPage == 1;
  bool get hasMore => _nextPage != null;
  String? get bloodGroup => _bloodGroup;

  Future<void> fetchRequests() {
    _isLoading = false;
    return _fetchPage(1);
  }

  Future<void> setBloodGroup(String? group) {
    if (group == _bloodGroup) return fetchRequests();
    _bloodGroup = group;
    _requests = [];
    _nextPage = null;
    _failedPage = null;
    return fetchRequests();
  }

  Future<void> loadMore() async {
    final page = _failedPage ?? _nextPage;
    if (page != null) await _fetchPage(page);
  }

  Future<void> _fetchPage(int page) async {
    final uid = _uid;
    if (_isLoading || uid == null) return;
    final token = ++_requestToken;

    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final response = await ApiClient().dio.get(
        '/api/v1/blood-requests/',
        options: ApiClient.forUser(uid),
        queryParameters: {
          'page': page,
          'per_page': 20,
          if (_bloodGroup != null) 'blood_group': _bloodGroup,
        },
      );
      if (token != _requestToken) return;
      final data = response.data;
      if (response.statusCode != 200 || data is! Map || data['success'] != true) {
        throw const FormatException('Invalid blood requests response');
      }
      final rows = (data['items'] as List)
          .map((item) => BloodRequestModel.fromJson(item))
          .toList();
      final totalPages = data['total_pages'] as int;
      if (page == 1) {
        _requests = rows;
      } else {
        final ids = _requests.map((r) => r.id).toSet();
        _requests = [..._requests, ...rows.where((r) => !ids.contains(r.id))];
      }
      _nextPage = page < totalPages ? page + 1 : null;
      _failedPage = null;
    } catch (error) {
      if (token != _requestToken) return;
      _error = error;
      _failedPage = page;
    } finally {
      if (token == _requestToken) {
        _isLoading = false;
        notifyListeners();
      }
    }
  }

  /// Returns null on success, else an error message.
  Future<String?> createRequest({
    required String uid,
    required String bloodGroup,
    required String city,
    required String hospital,
    required String contactPhone,
    DateTime? neededBy,
    bool isEnglish = false,
  }) async {
    final failure = isEnglish ? 'Could not save the request.' : 'अनुरोध सहेजा नहीं जा सका।';
    try {
      final response = await ApiClient().dio.post('/api/v1/blood-requests/', options: ApiClient.forUser(uid), data: {
        'blood_group': bloodGroup,
        'city': city.trim(),
        'hospital': hospital.trim(),
        'contact_phone': contactPhone.trim(),
        if (neededBy != null)
          'needed_by':
              '${neededBy.year.toString().padLeft(4, '0')}-${neededBy.month.toString().padLeft(2, '0')}-${neededBy.day.toString().padLeft(2, '0')}',
      });
      if (response.statusCode != 201 || _uid != uid || FirebaseAuth.instance.currentUser?.uid != uid) return failure;
      // Keep the all-groups view, but never filter out the new request.
      await setBloodGroup(_bloodGroup == null ? null : bloodGroup);
      return null;
    } on DioException catch (error) {
      return apiErrorText(error, isEnglish: isEnglish);
    } catch (_) {
      return failure;
    }
  }

  /// Returns null on success, else an error message.
  Future<String?> closeRequest(int id, {required String uid, bool isEnglish = false}) async {
    final failure = isEnglish ? 'Could not close the request.' : 'अनुरोध बंद नहीं हो सका।';
    try {
      if (_uid != uid) return failure;
      final response = await ApiClient().dio.patch(
        '/api/v1/blood-requests/$id/close',
        options: ApiClient.forUser(uid),
      );
      if (response.statusCode != 200 || _uid != uid ||
          FirebaseAuth.instance.currentUser?.uid != uid) {
        return failure;
      }
      _requests = _requests.where((r) => r.id != id).toList();
      // Closing a request shifts the offsets of the remaining open requests.
      await fetchRequests();
      return null;
    } on DioException catch (error) {
      return apiErrorText(error, isEnglish: isEnglish);
    } catch (_) {
      return failure;
    }
  }
}
