class IDCoverModel {
  final String id;
  final String name;
  final String imageUrl;
  final int price;
  final bool isActive;
  final DateTime? createdAt;

  IDCoverModel({
    required this.id,
    required this.name,
    required this.imageUrl,
    required this.price,
    this.isActive = true,
    this.createdAt,
  });

  factory IDCoverModel.fromFirestore(Map<String, dynamic> data, String id) {
    return IDCoverModel(
      id: id,
      name: data['name'] ?? 'غلاف أيدي',
      imageUrl: data['imageUrl'] ?? '',
      price: (data['price'] ?? 0).toInt(),
      isActive: data['isActive'] ?? true,
      createdAt: data['createdAt']?.toDate(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'imageUrl': imageUrl,
      'price': price,
      'isActive': isActive,
      'createdAt': createdAt,
    };
  }
}
