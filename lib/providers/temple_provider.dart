import 'package:flutter/material.dart';
import '../services/api_client.dart';
import '../models/temple_model.dart';

class TempleProvider extends ChangeNotifier {
  List<TempleModel> _temples = [];
  bool _isLoading = false;
  String? _error;
  int? _nextPage;
  int? _failedPage;
  int _requestToken = 0;

  List<TempleModel> get temples => _temples;
  bool get isLoading => _isLoading;
  String? get error => _error;
  bool get hasMore => _nextPage != null;

  Future<void> fetchTemples() {
    _isLoading = false;
    return _fetchPage(1);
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
        '/api/v1/temples/',
        queryParameters: {'page': page, 'per_page': 20},
      );
      if (token != _requestToken) return;
      final data = response.data;
      if (response.statusCode != 200 || data is! Map || data['success'] != true) {
        throw const FormatException('Invalid temples response');
      }
      final rows = (data['items'] as List)
          .map((item) => TempleModel.fromJson(item as Map<String, dynamic>))
          .toList();
      final totalPages = data['total_pages'] as int;
      if (page == 1) {
        _temples = rows;
      } else {
        final ids = _temples.map((t) => t.id).toSet();
        _temples = [..._temples, ...rows.where((t) => !ids.contains(t.id))];
      }
      _nextPage = page < totalPages ? page + 1 : null;
      _failedPage = null;
    } catch (_) {
      if (token != _requestToken) return;
      _error = 'मन्दिर सूची लोड नहीं हो सकी।';
      _failedPage = page;
    } finally {
      if (token == _requestToken) {
        _isLoading = false;
        notifyListeners();
      }
    }
  }
}
