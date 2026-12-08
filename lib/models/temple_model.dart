class TempleModel {
  final int id;
  final String name;
  final String city;
  final String? address;
  final String? description;
  final String? photoUrl;
  final String? contact;

  const TempleModel({
    required this.id,
    required this.name,
    required this.city,
    this.address,
    this.description,
    this.photoUrl,
    this.contact,
  });

  factory TempleModel.fromJson(Map<String, dynamic> json) => TempleModel(
        id: json['id'] as int,
        name: json['name'] as String? ?? '',
        city: json['city'] as String? ?? '',
        address: json['address'] as String?,
        description: json['description'] as String?,
        photoUrl: json['photo_url'] as String?,
        contact: json['contact'] as String?,
      );
}
