class BloodRequestModel {
  final int id;
  final int userId;
  final String? requesterName;
  final String bloodGroup;
  final String city;
  final String hospital;
  final String contactPhone;
  final DateTime? neededBy;
  final String status;
  final DateTime? createdAt;
  final bool isOwner;

  /// Server-side (IST) expiry; false when an older backend omits it.
  final bool isExpired;

  BloodRequestModel({
    required this.id,
    required this.userId,
    this.requesterName,
    required this.bloodGroup,
    required this.city,
    required this.hospital,
    required this.contactPhone,
    this.neededBy,
    required this.status,
    this.createdAt,
    required this.isOwner,
    this.isExpired = false,
  });

  bool get isClosed => status == 'closed';

  factory BloodRequestModel.fromJson(Map<String, dynamic> json) {
    return BloodRequestModel(
      id: json['id'] ?? 0,
      userId: json['user_id'] ?? 0,
      requesterName: json['requester_name'],
      bloodGroup: json['blood_group'] ?? '',
      city: json['city'] ?? '',
      hospital: json['hospital'] ?? '',
      contactPhone: json['contact_phone'] ?? '',
      neededBy: json['needed_by'] != null ? DateTime.tryParse(json['needed_by'].toString()) : null,
      status: json['status'] ?? 'open',
      createdAt: json['created_at'] != null ? DateTime.tryParse(json['created_at'].toString()) : null,
      isOwner: json['is_owner'] ?? false,
      isExpired: json['is_expired'] ?? false,
    );
  }
}
