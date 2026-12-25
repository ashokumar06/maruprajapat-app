import 'package:firebase_auth/firebase_auth.dart' show FirebaseAuth;
import '../services/api_error.dart';
import 'package:flutter/foundation.dart';
import '../services/api_client.dart';
import '../models/form_model.dart';

class FormsProvider extends ChangeNotifier {
  List<FormModel> _forms = [];
  bool _isLoading = false;
  ({String en, String hi})? _error;
  int? _nextPage;
  int? _failedPage;
  int _requestGeneration = 0;

  List<FormModel> get forms => _forms;
  bool get isLoading => _isLoading;
  String? get error => _error?.hi;
  String? errorText(bool isEnglish) => isEnglish ? _error?.en : _error?.hi;
  bool get hasMore => _nextPage != null;

  Future<void> fetchForms() => _fetchPage(1);

  /// Admin only (PATCH /forms/{id}): close or reopen a form.
  /// Returns null on success, else an error message.
  Future<String?> setFormActive(int id, bool isActive, {required String uid, bool isEnglish = false}) async {
    try {
      await ApiClient().dio.patch(
        '/api/v1/forms/$id',
        options: ApiClient.forUser(uid),
        data: {'is_active': isActive},
      );
    } catch (error) {
      return apiFailureReason(error, isEnglish) ??
          (isEnglish ? 'Could not update form.' : 'फॉर्म अपडेट नहीं हो सका।');
    }
    if (FirebaseAuth.instance.currentUser?.uid == uid) await fetchForms();
    return null;
  }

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
      _forms = <int, FormModel>{
        if (page != 1) for (final form in _forms) form.id: form,
        for (final form in rows) form.id: form,
      }.values.toList();
      _nextPage = page < totalPages ? page + 1 : null;
      _failedPage = null;
    } catch (error) {
      if (generation == _requestGeneration) {
        _error = (
          en: apiFailureReason(error, true) ?? 'Could not load forms.',
          hi: apiFailureReason(error, false) ?? 'फॉर्म लोड नहीं हो सके।',
        );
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
