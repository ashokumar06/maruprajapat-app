import 'package:flutter/material.dart';
import '../services/api_client.dart';
import '../models/business_model.dart';

class ExploreProvider extends ChangeNotifier {
  List<BusinessModel> _businesses = [];
  bool _isLoading = false;
  String? _error;

  List<BusinessModel> get businesses => _businesses;
  bool get isLoading => _isLoading;
  String? get error => _error;

  Future<void> fetchBusinesses() async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final client = ApiClient().dio;
      final response = await client.get('/api/v1/businesses?page=1&per_page=20');

      final data = response.data;
      if (response.statusCode != 200 || data is! Map || data['success'] != true) {
        throw const FormatException('Invalid business list response');
      }
      _businesses = (data['items'] as List)
          .map((item) => BusinessModel.fromJson(item))
          .toList();
    } catch (_) {
      _error = 'व्यवसाय लोड नहीं हो सके।';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }
}
