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
    this.referralCommissionPercent = 0,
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
  final double referralCommissionPercent;
  final String? description;
  final bool isActive;
  final int? createdBy;
  final String? createdAt;
  final String? updatedAt;

  String get formattedReferralCommission =>
      formatPercent(referralCommissionPercent);

  int calculateReferralCommission(int totalAmount) {
    if (referralCommissionPercent <= 0 || totalAmount <= 0) return 0;
    return ((totalAmount * referralCommissionPercent) / 100).round();
  }

  factory ProductModel.fromMap(Map<String, dynamic> map) {
    final rawActive = map['is_active'];
    final active = rawActive == true || rawActive == 1 || rawActive == '1';

    final rawSku = map['sku']?.toString().trim();
    final rawCategory = map['category']?.toString().trim();
    final rawUnit = map['unit']?.toString().trim();
    final rawDesc = map['description']?.toString().trim();

    return ProductModel(
      id: _parseInt(map['id']),
      sku: rawSku == null || rawSku.isEmpty ? null : rawSku,
      name: (map['name'] ?? '').toString(),
      type: ProductType.fromString((map['type'] ?? 'goods').toString()),
      category:
          rawCategory == null || rawCategory.isEmpty ? null : rawCategory,
      price: _parseInt(map['price']),
      costPrice: _parseInt(map['cost_price']),
      stock: _parseInt(map['stock']),
      unit: rawUnit != null && rawUnit.isNotEmpty ? rawUnit : 'pcs',
      referralCommissionPercent:
          _parseDouble(map['referral_commission_percent']),
      description: rawDesc == null || rawDesc.isEmpty ? null : rawDesc,
      isActive: active,
      createdBy:
          map['created_by'] == null ? null : _parseInt(map['created_by']),
      createdAt: map['created_at']?.toString(),
      updatedAt: map['updated_at']?.toString(),
    );
  }

  static String formatPercent(double value) {
    if (value == value.roundToDouble()) {
      return '${value.toInt()}%';
    }
    return '${value.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '')}%';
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

  static int _parseInt(Object? value) {
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  static double _parseDouble(Object? value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? 0.0;
  }
}
