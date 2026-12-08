import 'package:flutter/material.dart';
import '../services/api_client.dart';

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

class HonoursProvider with ChangeNotifier {
  List<BhamashahModel> _bhamashahs = [];
  List<PratibhaModel> _pratibhas = [];
  Map<String, dynamic>? _adminDashboard;
  bool _hasAdminDashboardError = false;
  int _adminDashboardRequest = 0;
  bool _isLoading = false;
  bool _hasLoadError = false;
  int _honoursRequest = 0;

  List<BhamashahModel> get bhamashahs => _bhamashahs;
  List<PratibhaModel> get pratibhas => _pratibhas;
  Map<String, dynamic>? get adminDashboard => _adminDashboard;
  bool get hasAdminDashboardError => _hasAdminDashboardError;
  bool get isLoading => _isLoading;
  bool get hasLoadError => _hasLoadError;

  Future<void> fetchHonours({String? category}) async {
    final request = ++_honoursRequest;
    _isLoading = true;
    _hasLoadError = false;
    notifyListeners();

    try {
      final client = ApiClient().dio;
      final bhamashah = await client.get('/api/v1/honours/bhamashah');
      if (request != _honoursRequest) return;
      if (bhamashah.statusCode != 200 || bhamashah.data['success'] != true) {
        throw StateError('Bhamashah list request failed');
      }

      final pratibha = await client.get(
        '/api/v1/honours/pratibha',
        queryParameters: {
          if (category != null && category.isNotEmpty && category != 'सभी')
            'category': category,
        },
      );
      if (request != _honoursRequest) return;
      if (pratibha.statusCode != 200 || pratibha.data['success'] != true) {
        throw StateError('Pratibha list request failed');
      }

      final bhamashahs = (bhamashah.data['items'] as List)
          .map((item) => BhamashahModel.fromJson(item))
          .toList();
      final pratibhas = (pratibha.data['items'] as List)
          .map((item) => PratibhaModel.fromJson(item))
          .toList();
      _bhamashahs = bhamashahs;
      _pratibhas = pratibhas;
    } catch (_) {
      if (request == _honoursRequest) _hasLoadError = true;
    } finally {
      if (request == _honoursRequest) {
        _isLoading = false;
        notifyListeners();
      }
    }
  }

  Future<void> fetchAdminDashboard() async {
    final request = ++_adminDashboardRequest;
    _hasAdminDashboardError = false;
    notifyListeners();
    try {
      final client = ApiClient().dio;
      final res = await client.get('/api/v1/honours/admin/dashboard');
      if (request != _adminDashboardRequest) return;
      if (res.statusCode == 200 && res.data['success'] == true) {
        _adminDashboard = res.data;
      } else {
        _hasAdminDashboardError = true;
      }
    } catch (_) {
      if (request == _adminDashboardRequest) _hasAdminDashboardError = true;
    } finally {
      if (request == _adminDashboardRequest) notifyListeners();
    }
  }

  Future<bool> applyBhamashah(Map<String, dynamic> data) async {
    try {
      final client = ApiClient().dio;
      final res = await client.post(
        '/api/v1/honours/bhamashah',
        data: data,
      );
      if (res.statusCode == 201) {
        await fetchHonours();
        return true;
      }
    } catch (e) {
      debugPrint('Error applying bhamashah: $e');
    }
    return false;
  }

  Future<bool> applyPratibha(Map<String, dynamic> data) async {
    try {
      final client = ApiClient().dio;
      final res = await client.post(
        '/api/v1/honours/pratibha',
        data: data,
      );
      if (res.statusCode == 201) {
        await fetchHonours();
        return true;
      }
    } catch (e) {
      debugPrint('Error applying pratibha: $e');
    }
    return false;
  }

  Future<bool> updateBhamashah(int id, Map<String, dynamic> data) async {
    try {
      final client = ApiClient().dio;
      final res = await client.put(
        '/api/v1/honours/bhamashah/$id',
        data: data,
      );
      if (res.statusCode == 200) {
        await fetchHonours();
        return true;
      }
    } catch (e) {
      debugPrint('Error updating bhamashah: $e');
    }
    return false;
  }

  Future<bool> deleteBhamashah(int id) async {
    try {
      final client = ApiClient().dio;
      final res = await client.delete('/api/v1/honours/bhamashah/$id');
      if (res.statusCode == 200) {
        await fetchHonours();
        return true;
      }
    } catch (e) {
      debugPrint('Error deleting bhamashah: $e');
    }
    return false;
  }

  Future<bool> updatePratibha(int id, Map<String, dynamic> data) async {
    try {
      final client = ApiClient().dio;
      final res = await client.put(
        '/api/v1/honours/pratibha/$id',
        data: data,
      );
      if (res.statusCode == 200) {
        await fetchHonours();
        return true;
      }
    } catch (e) {
      debugPrint('Error updating pratibha: $e');
    }
    return false;
  }

  Future<bool> deletePratibha(int id) async {
    try {
      final client = ApiClient().dio;
      final res = await client.delete('/api/v1/honours/pratibha/$id');
      if (res.statusCode == 200) {
        await fetchHonours();
        return true;
      }
    } catch (e) {
      debugPrint('Error deleting pratibha: $e');
    }
    return false;
  }
}
