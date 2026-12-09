class BusinessModel {
  final int id;
  final String businessName;
  final String ownerName;
  final String category;
  final String? description;
  final String? address;
  final String? mobile;
  final List<String>? images;
  final bool isApproved;
  final DateTime? createdAt;
  // Owner-only fields (GET /businesses/mine).
  final bool isRejected;
  final String? rejectionReason;
  final bool isHidden;
  final String? whatsapp;
  final String? email;
  final String? websiteUrl;

  BusinessModel({
    required this.id,
    required this.businessName,
    required this.ownerName,
    required this.category,
    this.description,
    this.address,
    this.mobile,
    this.images,
    required this.isApproved,
    this.createdAt,
    this.isRejected = false,
    this.rejectionReason,
    this.isHidden = false,
    this.whatsapp,
    this.email,
    this.websiteUrl,
  });

  factory BusinessModel.fromJson(Map<String, dynamic> json) {
    return BusinessModel(
      id: json['id'] ?? 0,
      businessName: json['business_name'] ?? '',
      ownerName: json['owner_name'] ?? '',
      category: json['category'] ?? '',
      description: json['description'],
      address: json['address'],
      mobile: json['mobile'],
      images: (json['images'] as List?)?.map((e) => e as String).toList(),
      isApproved: json['is_approved'] ?? false,
      createdAt: json['created_at'] != null ? DateTime.tryParse(json['created_at'].toString()) : null,
      isRejected: json['is_rejected'] ?? false,
      rejectionReason: json['rejection_reason'],
      isHidden: json['is_hidden'] ?? false,
      whatsapp: json['whatsapp'],
      email: json['email'],
      websiteUrl: json['website_url'],
    );
  }
}
