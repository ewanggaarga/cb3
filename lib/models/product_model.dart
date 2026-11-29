enum ProductType {
  goods,
  service;

  static ProductType fromString(String value) {
    return switch (value.toLowerCase().trim()) {
      'service' => ProductType.service,
      _ => ProductType.goods,
    };
  }

  String get dbValue => switch (this) {
        ProductType.goods => 'goods',
        ProductType.service => 'service',
      };

  String get label => switch (this) {
        ProductType.goods => 'Barang',
        ProductType.service => 'Layanan',
      };

  String get defaultUnit => switch (this) {
        ProductType.goods => 'pcs',
        ProductType.service => 'jasa',
      };

  bool get isGoods => this == ProductType.goods;
  bool get isService => this == ProductType.service;
}

class ProductModel {
  const ProductModel({
    required this.id,
    this.sku,
    required this.name,
    required this.type,
    this.category,
    required this.price,
    required this.costPrice,
    required this.stock,
    required this.unit,
    this.description,
    required this.isActive,
    this.createdBy,
    this.createdAt,
    this.updatedAt,
  });

  final int id;
  final String? sku;
  final String name;
  final ProductType type;
  final String? category;
  final int price;
  final int costPrice;
  final int stock;
  final String unit;
  final String? description;
  final bool isActive;
  final int? createdBy;
  final String? createdAt;
  final String? updatedAt;

  factory ProductModel.fromMap(Map<String, dynamic> map) {
    final rawActive = map['is_active'];
    final active = rawActive == true || rawActive == 1 || rawActive == '1';

    return ProductModel(
      id: (map['id'] as num).toInt(),
      sku: (map['sku'] as String?)?.trim().isEmpty == true
          ? null
          : map['sku'] as String?,
      name: (map['name'] as String?) ?? '',
      type: ProductType.fromString((map['type'] as String?) ?? 'goods'),
      category: (map['category'] as String?)?.trim().isEmpty == true
          ? null
          : map['category'] as String?,
      price: (map['price'] as num?)?.toInt() ?? 0,
      costPrice: (map['cost_price'] as num?)?.toInt() ?? 0,
      stock: (map['stock'] as num?)?.toInt() ?? 0,
      unit: (map['unit'] as String?)?.trim().isNotEmpty == true
          ? (map['unit'] as String).trim()
          : 'pcs',
      description: (map['description'] as String?)?.trim().isEmpty == true
          ? null
          : map['description'] as String?,
      isActive: active,
      createdBy: (map['created_by'] as num?)?.toInt(),
      createdAt: map['created_at'] as String?,
      updatedAt: map['updated_at'] as String?,
    );
  }

  static String formatRupiah(int amount) {
    final isNegative = amount < 0;
    final digits = amount.abs().toString();
    final buffer = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      final reverseIndex = digits.length - i;
      buffer.write(digits[i]);
      if (reverseIndex > 1 && reverseIndex % 3 == 1) {
        buffer.write('.');
      }
    }
    return '${isNegative ? '-' : ''}Rp $buffer';
  }
}
