import '../models/product_model.dart';
import 'd1_service.dart';

class ProductException implements Exception {
  ProductException(this.message);

  final String message;

  @override
  String toString() => message;
}

class ProductService {
  ProductService({D1Service? d1Service})
      : _d1Service = d1Service ?? D1Service();

  final D1Service _d1Service;

  Future<List<ProductModel>> getProducts({
    ProductType? type,
    String? search,
  }) async {
    final where = <String>[];
    final params = <Object?>[];

    if (type != null) {
      where.add('type = ?');
      params.add(type.dbValue);
    }

    final cleanSearch = search?.trim() ?? '';
    if (cleanSearch.isNotEmpty) {
      where.add(
        '(LOWER(name) LIKE LOWER(?) OR LOWER(COALESCE(sku, \'\')) LIKE LOWER(?) '
        'OR LOWER(COALESCE(category, \'\')) LIKE LOWER(?))',
      );
      final pattern = '%$cleanSearch%';
      params.addAll([pattern, pattern, pattern]);
    }

    final whereClause = where.isEmpty ? '' : 'WHERE ${where.join(' AND ')}';
    final sql =
        'SELECT id, sku, name, type, category, price, cost_price, stock, unit, '
        'description, is_active, created_by, created_at, updated_at '
        'FROM products $whereClause ORDER BY updated_at DESC, id DESC;';

    try {
      final rows = await _d1Service.query(sql, params: params);
      return rows.map(ProductModel.fromMap).toList(growable: false);
    } on D1Exception catch (e) {
      throw ProductException(e.message);
    }
  }

  Future<void> createProduct({
    required String name,
    required ProductType type,
    String? sku,
    String? category,
    required int price,
    int costPrice = 0,
    int stock = 0,
    required String unit,
    String? description,
    bool isActive = true,
    int? createdBy,
  }) async {
    final cleanName = name.trim();
    if (cleanName.isEmpty) {
      throw ProductException('Nama produk wajib diisi.');
    }

    final cleanSku = sku?.trim();
    final cleanCategory = category?.trim();
    final cleanUnit =
        unit.trim().isEmpty ? type.defaultUnit : unit.trim();
    final cleanDesc = description?.trim();
    final normalizedStock = type.isService ? 0 : stock;

    try {
      await _d1Service.query(
        'INSERT INTO products '
        '(sku, name, type, category, price, cost_price, stock, unit, description, is_active, created_by) '
        'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?);',
        params: [
          cleanSku == null || cleanSku.isEmpty ? null : cleanSku,
          cleanName,
          type.dbValue,
          cleanCategory == null || cleanCategory.isEmpty ? null : cleanCategory,
          price,
          costPrice,
          normalizedStock,
          cleanUnit,
          cleanDesc == null || cleanDesc.isEmpty ? null : cleanDesc,
          isActive ? 1 : 0,
          createdBy,
        ],
      );
    } on D1Exception catch (e) {
      if (e.message.toLowerCase().contains('unique') &&
          e.message.toLowerCase().contains('sku')) {
        throw ProductException('SKU sudah digunakan oleh produk lain.');
      }
      throw ProductException(e.message);
    }
  }

  Future<void> updateProduct({
    required int id,
    required String name,
    required ProductType type,
    String? sku,
    String? category,
    required int price,
    int costPrice = 0,
    int stock = 0,
    required String unit,
    String? description,
    required bool isActive,
  }) async {
    final cleanName = name.trim();
    if (cleanName.isEmpty) {
      throw ProductException('Nama produk wajib diisi.');
    }

    final cleanSku = sku?.trim();
    final cleanCategory = category?.trim();
    final cleanUnit =
        unit.trim().isEmpty ? type.defaultUnit : unit.trim();
    final cleanDesc = description?.trim();
    final normalizedStock = type.isService ? 0 : stock;

    try {
      await _d1Service.query(
        'UPDATE products SET '
        'sku = ?, name = ?, type = ?, category = ?, price = ?, cost_price = ?, '
        'stock = ?, unit = ?, description = ?, is_active = ?, '
        'updated_at = datetime(\'now\') '
        'WHERE id = ?;',
        params: [
          cleanSku == null || cleanSku.isEmpty ? null : cleanSku,
          cleanName,
          type.dbValue,
          cleanCategory == null || cleanCategory.isEmpty ? null : cleanCategory,
          price,
          costPrice,
          normalizedStock,
          cleanUnit,
          cleanDesc == null || cleanDesc.isEmpty ? null : cleanDesc,
          isActive ? 1 : 0,
          id,
        ],
      );
    } on D1Exception catch (e) {
      if (e.message.toLowerCase().contains('unique') &&
          e.message.toLowerCase().contains('sku')) {
        throw ProductException('SKU sudah digunakan oleh produk lain.');
      }
      throw ProductException(e.message);
    }
  }

  Future<void> toggleActive(int id, bool isActive) async {
    try {
      await _d1Service.query(
        'UPDATE products SET is_active = ?, updated_at = datetime(\'now\') '
        'WHERE id = ?;',
        params: [isActive ? 1 : 0, id],
      );
    } on D1Exception catch (e) {
      throw ProductException(e.message);
    }
  }

  Future<void> deleteProduct(int id) async {
    try {
      await _d1Service.query(
        'DELETE FROM products WHERE id = ?;',
        params: [id],
      );
    } on D1Exception catch (e) {
      throw ProductException(e.message);
    }
  }
}
