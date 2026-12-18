import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart' show FirebaseAuth;
import 'package:flutter/material.dart';
import '../models/blood_request_model.dart';
import '../services/api_client.dart';
import '../services/api_error.dart';

const bloodGroups = ['A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-'];

/// Paging state of one blood request list.
class BloodRequestFeed {
  BloodRequestFeed(this._path);

  final String _path;
  List<BloodRequestModel> _requests = [];
  bool _isLoading = false;
  Object? _error;
  int? _nextPage;
  int? _failedPage;
  int _requestToken = 0;

  List<BloodRequestModel> get requests => _requests;
  bool get isLoading => _isLoading;
  bool get refreshFailed => _error != null && _failedPage == 1;
  bool get hasMore => _nextPage != null;

  String? errorMessage({bool isEnglish = false}) {
    if (_error == null) return null;
    if (_error is DioException) return apiErrorText(_error!, isEnglish: isEnglish);
    return isEnglish ? 'Could not load blood donation requests.' : 'रक्तदान अनुरोध लोड नहीं हो सके।';
  }

  void _reset() {
    _requestToken++;
    _requests = [];
    _isLoading = false;
    _error = null;
    _nextPage = _failedPage = null;
  }
}

class BloodRequestProvider extends ChangeNotifier {
  /// Open, non-expired requests of all members.
  final open = BloodRequestFeed('/api/v1/blood-requests/');

  /// The signed-in member's own requests, including expired and closed ones.
  final mine = BloodRequestFeed('/api/v1/blood-requests/mine');

  String? _bloodGroup;
  String? _uid;

  void bindUser(String? uid) {
    if (_uid == uid) return;
    _uid = uid;
    open._reset();
    mine._reset();
    _bloodGroup = null;
    notifyListeners();
  }

  String? get bloodGroup => _bloodGroup;

  Future<void> fetchRequests() => refresh(open);

  Future<void> refreshAll() => Future.wait([refresh(open), refresh(mine)]);

  Future<void> refresh(BloodRequestFeed feed) {
    feed._isLoading = false;
    return _fetchPage(feed, 1);
  }

  Future<void> setBloodGroup(String? group) {
    if (group == _bloodGroup) return fetchRequests();
    _bloodGroup = group;
    open._requests = [];
    open._nextPage = null;
    open._failedPage = null;
    return fetchRequests();
  }

  Future<void> loadMore(BloodRequestFeed feed) async {
    final page = feed._failedPage ?? feed._nextPage;
    if (page != null) await _fetchPage(feed, page);
  }

  Future<void> _fetchPage(BloodRequestFeed feed, int page) async {
    final uid = _uid;
    if (feed._isLoading || uid == null) return;
    final token = ++feed._requestToken;

    feed._isLoading = true;
    feed._error = null;
    notifyListeners();

    try {
      final response = await ApiClient().dio.get(
        feed._path,
        options: ApiClient.forUser(uid),
        queryParameters: {
          'page': page,
          'per_page': 20,
          if (feed == open && _bloodGroup != null) 'blood_group': _bloodGroup,
        },
      );
      if (token != feed._requestToken) return;
      final data = response.data;
      if (response.statusCode != 200 || data is! Map || data['success'] != true) {
        throw const FormatException('Invalid blood requests response');
      }
      final rows = (data['items'] as List)
          .map((item) => BloodRequestModel.fromJson(item))
          .toList();
      final totalPages = data['total_pages'] as int;
      if (page == 1) {
        feed._requests = rows;
      } else {
        final ids = feed._requests.map((r) => r.id).toSet();
        feed._requests = [...feed._requests, ...rows.where((r) => !ids.contains(r.id))];
      }
      feed._nextPage = page < totalPages ? page + 1 : null;
      feed._failedPage = null;
    } catch (error) {
      if (token != feed._requestToken) return;
      feed._error = error;
      feed._failedPage = page;
    } finally {
      if (token == feed._requestToken) {
        feed._isLoading = false;
        notifyListeners();
      }
    }
  }

  /// Show a saved change at once, then reload: it can shift page offsets.
  Future<void> _applySaved(BloodRequestModel saved) {
    mine._requests = [for (final r in mine._requests) r.id == saved.id ? saved : r];
    open._requests = [
      for (final r in open._requests)
        if (r.id != saved.id) r else if (!saved.isClosed && !saved.isExpired) saved,
    ];
    return refreshAll();
  }

  static String _apiDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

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
        if (neededBy != null) 'needed_by': _apiDate(neededBy),
      });
      if (response.statusCode != 201 || _uid != uid || FirebaseAuth.instance.currentUser?.uid != uid) return failure;
      // Keep the all-groups view, but never filter out the new request.
      await Future.wait([
        setBloodGroup(_bloodGroup == null ? null : bloodGroup),
        refresh(mine),
      ]);
      return null;
    } on DioException catch (error) {
      return apiErrorText(error, isEnglish: isEnglish);
    } catch (_) {
      return failure;
    }
  }

  /// Returns null on success, else an error message. [neededBy] is sent only
  /// when [dateChanged]; null then clears the date.
  Future<String?> updateRequest(
    int id, {
    required String uid,
    required String city,
    required String hospital,
    required String contactPhone,
    required bool dateChanged,
    DateTime? neededBy,
    bool isEnglish = false,
  }) async {
    final failure = isEnglish ? 'Could not save the request.' : 'अनुरोध सहेजा नहीं जा सका।';
    try {
      if (_uid != uid) return failure;
      final response = await ApiClient().dio.patch('/api/v1/blood-requests/$id', options: ApiClient.forUser(uid), data: {
        'city': city.trim(),
        'hospital': hospital.trim(),
        'contact_phone': contactPhone.trim(),
        if (dateChanged) 'needed_by': neededBy == null ? null : _apiDate(neededBy),
      });
      if (response.statusCode != 200 || _uid != uid || FirebaseAuth.instance.currentUser?.uid != uid) return failure;
      await _applySaved(BloodRequestModel.fromJson(response.data));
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
      await _applySaved(BloodRequestModel.fromJson(response.data));
      return null;
    } on DioException catch (error) {
      return apiErrorText(error, isEnglish: isEnglish);
    } catch (_) {
      return failure;
    }
  }
}
