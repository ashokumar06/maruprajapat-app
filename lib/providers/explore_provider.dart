import 'dart:async';

import 'package:flutter/material.dart';
import '../services/api_client.dart';
import '../services/api_error.dart';
import '../models/business_model.dart';

class ExploreProvider extends ChangeNotifier {
  static const int _perPage = 20;

  List<BusinessModel> _businesses = [];
  bool _isLoading = false;
  bool _isLoadingMore = false;
  ({String hi, String en})? _error;
  ({String hi, String en})? _loadMoreError;
  int _page = 0;
  int _totalPages = 1;
  int _requestId = 0;
  String? _category;
  String? _search;

  List<BusinessModel> get businesses => _businesses;
  bool get isLoading => _isLoading;
  bool get isLoadingMore => _isLoadingMore;
  bool get hasLoadMoreError => _loadMoreError != null;
  bool get hasMore => _page < _totalPages;
  bool get hasError => _error != null;
  String? errorFor(bool english) => english ? _error?.en : _error?.hi;
  String? loadMoreErrorFor(bool english) =>
      english ? _loadMoreError?.en : _loadMoreError?.hi;
  String? get search => _search;
  String? get category => _category;

  /// Loads page 1. Changing [category]/[search] resets the list.
  Future<void> fetchBusinesses({String? category, String? search}) async {
    final nextCategory = category?.trim();
    final nextSearch = search?.trim();
    final normalizedCategory = nextCategory == '' ? null : nextCategory;
    final normalizedSearch = nextSearch == '' ? null : nextSearch;
    if (_category != normalizedCategory || _search != normalizedSearch) {
      _businesses = [];
      _page = 0;
      _totalPages = 1;
    }
    _category = normalizedCategory;
    _search = normalizedSearch;
    final requestId = ++_requestId;
    _isLoading = true;
    _isLoadingMore = false;
    _error = null;
    _loadMoreError = null;
    notifyListeners();

    try {
      final data = await _fetchPage(1);
      if (requestId != _requestId) return;
      _businesses = _parseItems(data);
      _page = 1;
      _totalPages = (data['total_pages'] as num?)?.toInt() ?? 1;
    } catch (e) {
      if (requestId != _requestId) return;
      _error = (
        hi: apiFailureReason(e, false) ?? 'व्यवसाय लोड नहीं हो सके।',
        en: apiFailureReason(e, true) ?? 'Could not load businesses.',
      );
    } finally {
      if (requestId == _requestId) {
        _isLoading = false;
        notifyListeners();
      }
    }
  }

  /// Loads the next page; no-op while a load is in flight or at the end.
  Future<void> loadMore() async {
    if (_isLoading || _isLoadingMore || !hasMore || _page == 0) return;
    final requestId = _requestId;
    _isLoadingMore = true;
    _loadMoreError = null;
    notifyListeners();

    try {
      final data = await _fetchPage(_page + 1);
      if (requestId != _requestId) return;
      final totalPages = (data['total_pages'] as num?)?.toInt() ?? _totalPages;
      final existing = _businesses.map((b) => b.id).toSet();
      _businesses = [
        ..._businesses,
        ..._parseItems(data).where((b) => existing.add(b.id)),
      ];
      _page += 1;
      _totalPages = totalPages;
    } catch (e) {
      if (requestId != _requestId) return;
      _loadMoreError = (
        hi: apiFailureReason(e, false) ?? 'और व्यवसाय लोड नहीं हो सके।',
        en: apiFailureReason(e, true) ?? 'Could not load more businesses.',
      );
    } finally {
      if (requestId == _requestId) {
        _isLoadingMore = false;
        notifyListeners();
      }
    }
  }

  Future<Map> _fetchPage(int page) async {
    final response = await ApiClient().dio.get(
      '/api/v1/businesses/',
      queryParameters: {
        'page': page,
        'per_page': _perPage,
        if (_category != null) 'category': _category,
        if (_search != null) 'search': _search,
      },
    );
    final data = response.data;
    if (response.statusCode != 200 || data is! Map || data['success'] != true) {
      throw const FormatException('Invalid business list response');
    }
    return data;
  }

  List<BusinessModel> _parseItems(Map data) => (data['items'] as List)
      .map((item) => BusinessModel.fromJson(item))
      .toList();

  /// Submits a business for admin approval. Returns null on success, else an error message.
  Future<String?> createBusiness(Map<String, dynamic> payload, {required String uid, bool isEnglish = false}) async {
    try {
      final response = await ApiClient().dio.post('/api/v1/businesses/',
        data: payload,
        options: ApiClient.forUser(uid),
      );
      if (response.statusCode == 201 || response.statusCode == 200) return null;
      return isEnglish ? 'Could not submit business.' : 'व्यवसाय जमा नहीं हो सका।';
    } catch (error) {
      return apiErrorText(error, isEnglish: isEnglish);
    }
  }

  void refreshAfterOwnerChange(int id) {
    if (_requestId == 0) return;
    // Keep stale cards out even if the public list refresh fails.
    _businesses = _businesses.where((b) => b.id != id).toList();
    _page = 0;
    _totalPages = 1;
    unawaited(fetchBusinesses(category: _category, search: _search));
  }

  Future<String?> updateBusiness(
    int id,
    Map<String, dynamic> payload, {
    required String uid,
    bool isEnglish = false,
    ValueChanged<BusinessModel>? onUpdated,
  }) async {
    try {
      final response = await ApiClient().dio.put('/api/v1/businesses/$id',
        data: payload,
        options: ApiClient.forUser(uid),
      );
      if (response.statusCode == 200) {
        refreshAfterOwnerChange(id);
        BusinessModel? saved;
        try {
          saved = BusinessModel.fromJson(response.data);
        } catch (_) {
          // PUT succeeded. Caller can reload instead of resubmitting.
          return null;
        }
        if (saved.id == id) onUpdated?.call(saved);
        return null;
      }
      return isEnglish ? 'Could not update business.' : 'व्यवसाय अपडेट नहीं हो सका।';
    } catch (error) {
      return apiErrorText(error, isEnglish: isEnglish);
    }
  }
}
