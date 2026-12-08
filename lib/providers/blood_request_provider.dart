import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import '../services/api_client.dart';
import '../models/blood_request_model.dart';

const bloodGroups = ['A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-'];

class BloodRequestProvider extends ChangeNotifier {
  List<BloodRequestModel> _requests = [];
  bool _isLoading = false;
  String? _error;
  int? _nextPage;
  int? _failedPage;
  String? _bloodGroup;
  int _requestToken = 0;

  List<BloodRequestModel> get requests => _requests;
  bool get isLoading => _isLoading;
  String? get error => _error;
  bool get refreshFailed => _error != null && _failedPage == 1;
  bool get hasMore => _nextPage != null;
  String? get bloodGroup => _bloodGroup;

  Future<void> fetchRequests() {
    _isLoading = false;
    return _fetchPage(1);
  }

  Future<void> setBloodGroup(String? group) {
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
    if (_isLoading) return;
    final token = ++_requestToken;

    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final response = await ApiClient().dio.get(
        '/api/v1/blood-requests/',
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
    } catch (_) {
      if (token != _requestToken) return;
      _error = 'रक्तदान अनुरोध लोड नहीं हो सके।';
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
    required String bloodGroup,
    required String city,
    required String hospital,
    required String contactPhone,
    DateTime? neededBy,
  }) async {
    try {
      final response = await ApiClient().dio.post('/api/v1/blood-requests/', data: {
        'blood_group': bloodGroup,
        'city': city.trim(),
        'hospital': hospital.trim(),
        'contact_phone': contactPhone.trim(),
        if (neededBy != null)
          'needed_by':
              '${neededBy.year.toString().padLeft(4, '0')}-${neededBy.month.toString().padLeft(2, '0')}-${neededBy.day.toString().padLeft(2, '0')}',
      });
      if (response.statusCode != 201) return 'अनुरोध सहेजा नहीं जा सका।';
      await setBloodGroup(_bloodGroup);
      return null;
    } on DioException catch (e) {
      return _detail(e) ?? 'अनुरोध सहेजा नहीं जा सका।';
    } catch (_) {
      return 'अनुरोध सहेजा नहीं जा सका।';
    }
  }

  /// Returns null on success, else an error message.
  Future<String?> closeRequest(int id) async {
    try {
      final response = await ApiClient().dio.patch('/api/v1/blood-requests/$id/close');
      if (response.statusCode != 200) return 'अनुरोध बंद नहीं हो सका।';
      _requests = _requests.where((r) => r.id != id).toList();
      // Closing a request shifts the offsets of the remaining open requests.
      await fetchRequests();
      return null;
    } on DioException catch (e) {
      return _detail(e) ?? 'अनुरोध बंद नहीं हो सका।';
    } catch (_) {
      return 'अनुरोध बंद नहीं हो सका।';
    }
  }

  String? _detail(DioException e) {
    final data = e.response?.data;
    if (data is Map && data['detail'] is String) return data['detail'] as String;
    return null;
  }
}
