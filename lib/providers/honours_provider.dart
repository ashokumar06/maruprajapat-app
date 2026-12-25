import 'package:flutter/material.dart';
import '../services/api_client.dart';
import '../services/api_error.dart';

class BhamashahModel {
  final int id;
  final String name;
  final String? fatherHusbandName;
  final String? dob;
  final String? address;
  final String? district;
  final String? mobileNumber;
  final String? email;
  final String? photoUrl;
  final String? details;
  final double? donationAmount;
  final String status;

  BhamashahModel({
    required this.id,
    required this.name,
    this.fatherHusbandName,
    this.dob,
    this.address,
    this.district,
    this.mobileNumber,
    this.email,
    this.photoUrl,
    this.details,
    this.donationAmount,
    required this.status,
  });

  factory BhamashahModel.fromJson(Map<String, dynamic> json) {
    return BhamashahModel(
      id: json['id'],
      name: json['name'],
      fatherHusbandName: json['father_husband_name'],
      dob: json['dob'],
      address: json['address'],
      district: json['district'],
      mobileNumber: json['mobile_number'],
      email: json['email'],
      photoUrl: json['photo_url'],
      details: json['details'],
      donationAmount: json['donation_amount'] != null ? double.tryParse(json['donation_amount'].toString()) : null,
      status: json['status'] ?? 'pending',
    );
  }
}

class PratibhaModel {
  final int id;
  final String name;
  final String? fatherHusbandName;
  final String? dob;
  final String? address;
  final String? district;
  final String? mobileNumber;
  final String? email;
  final String category;
  final String? photoUrl;
  final String achievement;
  final String? year;
  final String? instituteDept;
  final String? rankPlace;
  final String? location;
  final String? details;
  final String status;

  PratibhaModel({
    required this.id,
    required this.name,
    this.fatherHusbandName,
    this.dob,
    this.address,
    this.district,
    this.mobileNumber,
    this.email,
    required this.category,
    this.photoUrl,
    required this.achievement,
    this.year,
    this.instituteDept,
    this.rankPlace,
    this.location,
    this.details,
    required this.status,
  });

  factory PratibhaModel.fromJson(Map<String, dynamic> json) {
    return PratibhaModel(
      id: json['id'],
      name: json['name'],
      fatherHusbandName: json['father_husband_name'],
      dob: json['dob'],
      address: json['address'],
      district: json['district'],
      mobileNumber: json['mobile_number'],
      email: json['email'],
      category: json['category'] ?? 'Anya',
      photoUrl: json['photo_url'],
      achievement: json['achievement'] ?? '',
      year: json['year'],
      instituteDept: json['institute_dept'],
      rankPlace: json['rank_place'],
      location: json['location'],
      details: json['details'],
      status: json['status'] ?? 'pending',
    );
  }
}

class HonourPages<T> {
  final String _path;
  final T Function(Map<String, dynamic>) _fromJson;
  List<T> _items = [];
  int _page = 0;
  int _totalPages = 0;
  bool _isLoading = false;
  Object? _loadError;
  int _request = 0;
  bool get isLoading => _isLoading;
  bool get hasLoadError => _loadError != null;
  String? loadFailureReason(bool english) =>
      _loadError == null ? null : apiFailureReason(_loadError!, english);

  bool _loadingMore = false;
  Object? _moreError;

  /// Optional status filter (honoured by the backend for admins only).
  final String? _status;

  final int Function(T) _idOf;

  HonourPages(this._path, this._fromJson, this._idOf, [this._status]);

  List<T> _mergePage(List<T> rows) => <int, T>{
    for (final item in _items) _idOf(item): item,
    for (final item in rows) _idOf(item): item,
  }.values.toList();

  List<T> get items => _items;
  bool get hasMore => _page < _totalPages;
  bool get loadingMore => _loadingMore;
  bool get hasMoreError => _moreError != null;
  String? moreFailureReason(bool english) =>
      _moreError == null ? null : apiFailureReason(_moreError!, english);

  Future<({List<T> items, int totalPages})> _fetch(
    int page, {
    String? category,
    String? expectedUid,
  }) async {
    final response = await ApiClient().dio.get(
      '/api/v1/honours/$_path',
      options: expectedUid == null ? null : ApiClient.forUser(expectedUid),
      queryParameters: {
        'page': page,
        'status': ?_status,
        if (category != null && category.isNotEmpty && category != 'सभी')
          'category': category,
      },
    );
    if (response.statusCode != 200 || response.data['success'] != true) {
      throw StateError('Honours list request failed');
    }
    return (
      items: (response.data['items'] as List)
          .map((item) => _fromJson(item))
          .toList(),
      totalPages: response.data['total_pages'] as int,
    );
  }
}

class AdminHonoursProvider with ChangeNotifier {
  AdminHonoursProvider(this.uid, this.honours);

  final String uid;
  final HonoursProvider honours;
  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    _pendingRequest++;
    _adminDashboardRequest++;
    super.dispose();
  }

  final pendingBhamashahPages =
      HonourPages('bhamashah', BhamashahModel.fromJson, (BhamashahModel item) => item.id, 'pending');
  final pendingPratibhaPages =
      HonourPages('pratibha', PratibhaModel.fromJson, (PratibhaModel item) => item.id, 'pending');
  final _decisions = <(bool, int)>{};

  bool isDeciding(bool isBhamashah, int id) =>
      _decisions.contains((isBhamashah, id));

  bool _pendingLoading = false;
  bool _hasPendingError = false;
  int _pendingRequest = 0;
  Map<String, dynamic>? _adminDashboard;
  Object? _adminDashboardError;
  int _adminDashboardRequest = 0;
  Map<String, dynamic>? get adminDashboard => _adminDashboard;
  Object? get adminDashboardError => _adminDashboardError;
  bool get pendingLoading => _pendingLoading;
  bool get hasPendingError => _hasPendingError;

  /// Loads page 1 of pending Bhamashah + Pratibha applications (admin review).
  Future<void> fetchPending() async {
    final request = ++_pendingRequest;
    _pendingLoading = true;
    _hasPendingError = false;
    notifyListeners();
    try {
      final b = await pendingBhamashahPages._fetch(1, expectedUid: uid);
      if (request != _pendingRequest) return;
      final p = await pendingPratibhaPages._fetch(1, expectedUid: uid);
      if (request != _pendingRequest) return;
      pendingBhamashahPages
        .._items = b.items
        .._page = 1
        .._totalPages = b.totalPages
        .._moreError = null;
      pendingPratibhaPages
        .._items = p.items
        .._page = 1
        .._totalPages = p.totalPages
        .._moreError = null;
    } catch (_) {
      if (request == _pendingRequest) _hasPendingError = true;
    } finally {
      if (request == _pendingRequest) {
        _pendingLoading = false;
        notifyListeners();
      }
    }
  }

  Future<void> loadMorePending<T>(HonourPages<T> pages) async {
    if (_pendingLoading || pages.loadingMore || !pages.hasMore) return;
    final request = _pendingRequest;
    final nextPage = pages._page + 1;
    pages
      .._loadingMore = true
      .._moreError = null;
    notifyListeners();
    try {
      final result = await pages._fetch(nextPage, expectedUid: uid);
      if (request != _pendingRequest) return;
      pages
        .._items = pages._mergePage(result.items)
        .._page = nextPage
        .._totalPages = result.totalPages;
    } catch (error) {
      if (request == _pendingRequest) pages._moreError = error;
    } finally {
      pages._loadingMore = false;
      if (request == _pendingRequest) notifyListeners();
    }
  }

  /// Admin approve/reject; refreshes pending lists, dashboard counts and public lists.
  Future<String?> setHonourStatus(
    bool isBhamashah,
    int id,
    String status, {
    required bool isEnglish,
  }) async {
    final key = (isBhamashah, id);
    if (_pendingLoading || _hasPendingError) {
      return isEnglish ? 'Try again after the application list refreshes.' : 'आवेदन सूची अपडेट होने के बाद फिर प्रयास करें।';
    }
    final pending = isBhamashah
        ? pendingBhamashahPages.items.any((item) => item.id == id)
        : pendingPratibhaPages.items.any((item) => item.id == id);
    if (!pending) return isEnglish ? 'This application is no longer on the list.' : 'आवेदन अब इस सूची में नहीं है।';
    if (!_decisions.add(key)) return isEnglish ? 'This application is already being processed.' : 'इस आवेदन पर कार्रवाई जारी है।';

    try {
      notifyListeners();
      final error = isBhamashah
          ? await honours.updateBhamashah(id, {'status': status}, expectedUid: uid, isEnglish: isEnglish)
          : await honours.updatePratibha(id, {'status': status}, expectedUid: uid, isEnglish: isEnglish);
      if (!_disposed && error == null) {
        await Future.wait([fetchPending(), fetchAdminDashboard()]);
      }
      return error;
    } finally {
      _decisions.remove(key);
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> fetchAdminDashboard() async {
    final request = ++_adminDashboardRequest;
    _adminDashboardError = null;
    notifyListeners();
    try {
      final client = ApiClient().dio;
      final res = await client.get('/api/v1/honours/admin/dashboard',
          options: ApiClient.forUser(uid));
      if (request != _adminDashboardRequest) return;
      if (res.statusCode == 200 && res.data['success'] == true) {
        _adminDashboard = res.data;
      } else {
        _adminDashboardError = StateError('Honours dashboard request failed');
      }
    } catch (error) {
      if (request == _adminDashboardRequest) _adminDashboardError = error;
    } finally {
      if (request == _adminDashboardRequest) notifyListeners();
    }
  }
}

class HonoursProvider with ChangeNotifier {
  final bhamashahPages = HonourPages('bhamashah', BhamashahModel.fromJson, (BhamashahModel item) => item.id);
  final pratibhaPages = HonourPages('pratibha', PratibhaModel.fromJson, (PratibhaModel item) => item.id);
  String? _category;

  List<BhamashahModel> get bhamashahs => bhamashahPages.items;
  List<PratibhaModel> get pratibhas => pratibhaPages.items;
  Future<void> refreshHonours() => fetchHonours(category: _category);

  Future<void> fetchHonours({String? category}) async {
    await Future.wait([fetchBhamashahs(), fetchPratibhas(category)]);
  }

  Future<void> fetchBhamashahs() => _firstPage(bhamashahPages);

  Future<void> fetchPratibhas(String? category) {
    _category = category;
    return _firstPage(pratibhaPages, category: category);
  }

  Future<void> _firstPage<T>(HonourPages<T> pages, {String? category}) async {
    final request = ++pages._request;
    pages
      .._isLoading = true
      .._loadError = null
      .._loadingMore = false
      .._moreError = null;
    notifyListeners();

    try {
      final result = await pages._fetch(1, category: category);
      if (request != pages._request) return;
      pages
        .._items = result.items
        .._page = 1
        .._totalPages = result.totalPages;
    } catch (error) {
      if (request == pages._request) pages._loadError = error;
    } finally {
      if (request == pages._request) {
        pages._isLoading = false;
        notifyListeners();
      }
    }
  }

  Future<void> loadMoreBhamashahs() => _loadMore(bhamashahPages);

  Future<void> loadMorePratibhas() => _loadMore(pratibhaPages, category: _category);

  Future<void> _loadMore<T>(HonourPages<T> pages, {String? category}) async {
    if (pages.isLoading || pages.hasLoadError || pages.loadingMore || !pages.hasMore) {
      return;
    }

    final request = pages._request;
    final nextPage = pages._page + 1;
    pages._loadingMore = true;
    pages._moreError = null;
    notifyListeners();

    try {
      final result = await pages._fetch(nextPage, category: category);
      if (request != pages._request) return;
      pages
        .._items = pages._mergePage(result.items)
        .._page = nextPage
        .._totalPages = result.totalPages;
    } catch (error) {
      if (request == pages._request) pages._moreError = error;
    } finally {
      if (request == pages._request) {
        pages._loadingMore = false;
        notifyListeners();
      }
    }
  }

  Future<String?> applyBhamashah(Map<String, dynamic> data, {
    required String expectedUid,
    required bool isEnglish,
  }) async {
    try {
      final client = ApiClient().dio;
      final res = await client.post(
        '/api/v1/honours/bhamashah',
        options: ApiClient.forUser(expectedUid),
        data: data,
      );
      if (res.statusCode == 201) {
        await refreshHonours();
        return null;
      }
    } catch (e) {
      return apiErrorText(e, isEnglish: isEnglish);
    }
    return isEnglish ? 'Could not save changes. Please try again.' : 'विफल रहा। पुनः प्रयास करें।';
  }

  Future<String?> applyPratibha(Map<String, dynamic> data, {
    required String expectedUid,
    required bool isEnglish,
  }) async {
    try {
      final client = ApiClient().dio;
      final res = await client.post(
        '/api/v1/honours/pratibha',
        options: ApiClient.forUser(expectedUid),
        data: data,
      );
      if (res.statusCode == 201) {
        await refreshHonours();
        return null;
      }
    } catch (e) {
      return apiErrorText(e, isEnglish: isEnglish);
    }
    return isEnglish ? 'Could not save changes. Please try again.' : 'विफल रहा। पुनः प्रयास करें।';
  }

  Future<String?> updateBhamashah(int id, Map<String, dynamic> data, {
    String? expectedUid,
    required bool isEnglish,
  }) async {
    try {
      final client = ApiClient().dio;
      final res = await client.put(
        '/api/v1/honours/bhamashah/$id',
        options: expectedUid == null ? null : ApiClient.forUser(expectedUid),
        data: data,
      );
      if (res.statusCode == 200) {
        await refreshHonours();
        return null;
      }
    } catch (e) {
      return apiErrorText(e, isEnglish: isEnglish);
    }
    return isEnglish ? 'Could not save changes. Please try again.' : 'विफल रहा। पुनः प्रयास करें।';
  }

  Future<String?> deleteBhamashah(int id, {
    required String expectedUid,
    required bool isEnglish,
  }) async {
    try {
      final client = ApiClient().dio;
      final res = await client.delete(
        '/api/v1/honours/bhamashah/$id',
        options: ApiClient.forUser(expectedUid),
      );
      if (res.statusCode == 200) {
        await refreshHonours();
        return null;
      }
    } catch (e) {
      return apiErrorText(e, isEnglish: isEnglish);
    }
    return isEnglish
        ? 'Could not delete this entry. Please try again.'
        : 'भामाशाह को हटा नहीं सके। फिर कोशिश करें।';
  }

  Future<String?> updatePratibha(int id, Map<String, dynamic> data, {
    String? expectedUid,
    required bool isEnglish,
  }) async {
    try {
      final client = ApiClient().dio;
      final res = await client.put(
        '/api/v1/honours/pratibha/$id',
        options: expectedUid == null ? null : ApiClient.forUser(expectedUid),
        data: data,
      );
      if (res.statusCode == 200) {
        await refreshHonours();
        return null;
      }
    } catch (e) {
      return apiErrorText(e, isEnglish: isEnglish);
    }
    return isEnglish ? 'Could not save changes. Please try again.' : 'विफल रहा। पुनः प्रयास करें।';
  }

  Future<String?> deletePratibha(int id, {
    required String expectedUid,
    required bool isEnglish,
  }) async {
    try {
      final client = ApiClient().dio;
      final res = await client.delete(
        '/api/v1/honours/pratibha/$id',
        options: ApiClient.forUser(expectedUid),
      );
      if (res.statusCode == 200) {
        await refreshHonours();
        return null;
      }
    } catch (e) {
      return apiErrorText(e, isEnglish: isEnglish);
    }
    return isEnglish
        ? 'Could not delete this entry. Please try again.'
        : 'प्रतिभा को हटा नहीं सके। फिर कोशिश करें।';
  }
}
