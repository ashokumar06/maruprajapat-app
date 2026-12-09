import 'package:flutter/foundation.dart';
import '../services/api_client.dart';
import '../models/form_model.dart';

class FormsProvider extends ChangeNotifier {
  List<FormModel> _forms = [];
  bool _isLoading = false;
  String? _error;
  int? _nextPage;
  int? _failedPage;
  int _requestGeneration = 0;

  List<FormModel> get forms => _forms;
  bool get isLoading => _isLoading;
  String? get error => _error;
  bool get hasMore => _nextPage != null;

  Future<void> fetchForms() => _fetchPage(1);

  Future<void> loadMore() async {
    if (_isLoading) return;

    final page = _failedPage ?? _nextPage;
    if (page != null) await _fetchPage(page);
  }

  Future<void> _fetchPage(int page) async {
    final generation = ++_requestGeneration;
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final client = ApiClient().dio;
      final response = await client.get(
        '/api/v1/forms/',
        queryParameters: {'page': page, 'per_page': 20, 'active_only': false},
      );
      if (generation != _requestGeneration) return;

      final data = response.data;
      if (response.statusCode != 200 || data is! Map || data['success'] != true) {
        throw const FormatException('Invalid forms response');
      }

      final rows = (data['items'] as List)
          .map((item) => FormModel.fromJson(item))
          .toList();
      final totalPages = data['total_pages'] as int;
      _forms = page == 1 ? rows : [..._forms, ...rows];
      _nextPage = page < totalPages ? page + 1 : null;
      _failedPage = null;
    } catch (_) {
      if (generation == _requestGeneration) {
        _error = 'फॉर्म लोड नहीं हो सके।';
        _failedPage = page;
      }
    } finally {
      if (generation == _requestGeneration) {
        _isLoading = false;
        notifyListeners();
      }
    }
  }
}
