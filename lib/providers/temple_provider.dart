import 'package:flutter/foundation.dart';
import '../services/api_client.dart';
import '../services/api_error.dart';
import '../models/temple_model.dart';

class TempleProvider extends ChangeNotifier {
  List<TempleModel> _temples = [];
  bool _isLoading = false;
  ({String en, String hi})? _error;
  int? _nextPage;
  int? _failedPage;
  int _requestToken = 0;
  bool _showHidden = false;

  List<TempleModel> get temples => _temples;
  bool get isLoading => _isLoading;
  String? errorFor(bool isEnglish) =>
      isEnglish ? _error?.en : _error?.hi;
  String? refreshErrorFor(bool isEnglish) =>
      _failedPage == 1 ? errorFor(isEnglish) : null;
  bool get hasMore => _nextPage != null;
  bool get showHidden => _showHidden;

  /// Admin only. Toggles including hidden temples and reloads the list.
  Future<void> setShowHidden(bool value) {
    if (_showHidden == value) return Future.value();
    _showHidden = value;
    _requestToken++;
    _isLoading = false;
    _temples = [];
    _nextPage = null;
    _failedPage = null;
    return _fetchPage(1);
  }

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
        queryParameters: {
          'page': page,
          'per_page': 20,
          if (_showHidden) 'include_inactive': true,
        },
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
    } catch (error) {
      if (token != _requestToken) return;
      _error = (en: apiErrorText(error, isEnglish: true), hi: apiErrorText(error));
      _failedPage = page;
    } finally {
      if (token == _requestToken) {
        _isLoading = false;
        notifyListeners();
      }
    }
  }

  /// Admin only. Returns null on success, else an error message.
  Future<String?> createTemple({
    required String uid,
    required String name,
    required String city,
    String? address,
    String? description,
    String? photoUrl,
    String? contact,
    bool isEnglish = false,
  }) async {
    String? opt(String? v) => (v == null || v.trim().isEmpty) ? null : v.trim();
    try {
      final response = await ApiClient().dio.post('/api/v1/temples/', options: ApiClient.forUser(uid), data: {
        'name': name.trim(),
        'city': city.trim(),
        if (opt(address) != null) 'address': opt(address),
        if (opt(description) != null) 'description': opt(description),
        if (opt(photoUrl) != null) 'photo_url': opt(photoUrl),
        if (opt(contact) != null) 'contact': opt(contact),
      });
      if (response.statusCode != 201) {
        return isEnglish ? 'Could not add temple.' : 'मन्दिर जोड़ा नहीं जा सका।';
      }
      return null;
    } catch (error) {
      return apiErrorText(error, isEnglish: isEnglish);
    }
  }

  /// Admin only. Full replace: empty optional fields are cleared. Returns null on success.
  Future<String?> updateTemple(
    int id, {
    required String uid,
    required String name,
    required String city,
    String? address,
    String? description,
    String? photoUrl,
    String? contact,
    bool isEnglish = false,
  }) async {
    String? opt(String? v) => (v == null || v.trim().isEmpty) ? null : v.trim();
    try {
      final response = await ApiClient().dio.put('/api/v1/temples/$id', options: ApiClient.forUser(uid), data: {
        'name': name.trim(),
        'city': city.trim(),
        'address': opt(address),
        'description': opt(description),
        'photo_url': opt(photoUrl),
        'contact': opt(contact),
      });
      if (response.statusCode != 200) {
        return isEnglish ? 'Could not update temple.' : 'मन्दिर अपडेट नहीं हो सका।';
      }
      return null;
    } catch (error) {
      return apiErrorText(error, isEnglish: isEnglish);
    }
  }

  /// Admin only. Hides the temple from the directory. Returns null on success.
  Future<String?> hideTemple(int id, {required String uid, bool isEnglish = false}) async {
    try {
      final response = await ApiClient().dio.delete('/api/v1/temples/$id', options: ApiClient.forUser(uid));
      if (response.statusCode != 204 && response.statusCode != 200) {
        return isEnglish ? 'Could not hide temple.' : 'मन्दिर छिपाया नहीं जा सका।';
      }
      return null;
    } catch (error) {
      return apiErrorText(error, isEnglish: isEnglish);
    }
  }

  /// Admin only. Restores a hidden temple. Returns null on success.
  Future<String?> unhideTemple(int id, {required String uid, bool isEnglish = false}) async {
    try {
      final response = await ApiClient().dio.patch('/api/v1/temples/$id/unhide', options: ApiClient.forUser(uid));
      if (response.statusCode != 200) return isEnglish ? 'Could not restore temple.' : 'मन्दिर वापस नहीं दिखाया जा सका।';
      return null;
    } catch (error) {
      return apiErrorText(error, isEnglish: isEnglish);
    }
  }
}
