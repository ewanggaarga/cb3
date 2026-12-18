import '../models/product_model.dart';
import '../models/sales_history_model.dart';
import 'd1_service.dart';

class SalesHistoryException implements Exception {
  SalesHistoryException(this.message);

  final String message;

  @override
  String toString() => message;
}

class SalesHistoryService {
  SalesHistoryService({D1Service? d1Service})
      : _d1Service = d1Service ?? D1Service();

  final D1Service _d1Service;

  Future<List<SalesHistoryModel>> getHistory({
    HistoryEntryType? entryType,
    String? search,
  }) async {
    final where = <String>[];
    final params = <Object?>[];

    if (entryType != null) {
      where.add('entry_type = ?');
      params.add(entryType.dbValue);
    }

    final cleanSearch = search?.trim() ?? '';
    if (cleanSearch.isNotEmpty) {
      where.add(
        '(LOWER(COALESCE(product_name, \'\')) LIKE LOWER(?) '
        'OR LOWER(COALESCE(customer_name, \'\')) LIKE LOWER(?) '
        'OR LOWER(COALESCE(customer_phone, \'\')) LIKE LOWER(?) '
        'OR LOWER(COALESCE(notes, \'\')) LIKE LOWER(?))',
      );
      final pattern = '%$cleanSearch%';
      params.addAll([pattern, pattern, pattern, pattern]);
    }

    final whereClause = where.isEmpty ? '' : 'WHERE ${where.join(' AND ')}';
    final sql =
        'SELECT id, entry_type, product_id, product_name, product_type, '
        'quantity, unit, unit_price, total_amount, customer_name, '
        'customer_phone, notes, attachment_url, attachment_name, '
        'created_by, created_by_name, transaction_date, created_at '
        'FROM sales_history $whereClause '
        'ORDER BY transaction_date DESC, id DESC;';

    try {
      final rows = await _d1Service.query(sql, params: params);
      return rows.map(SalesHistoryModel.fromMap).toList(growable: false);
    } on D1Exception catch (e) {
      throw SalesHistoryException(e.message);
    }
  }

  /// Mengambil daftar customer unik dari riwayat order sebelumnya
  /// berdasarkan Master Barang / Layanan yang dipilih untuk auto-fill.
  Future<List<CustomerSuggestion>> getCustomerSuggestionsByProduct({
    int? productId,
    String? productName,
  }) async {
    final hasId = productId != null && productId > 0;
    final cleanName = productName?.trim() ?? '';
    if (!hasId && cleanName.isEmpty) {
      return const [];
    }

    final whereProduct = hasId
        ? '(product_id = ? OR (product_id IS NULL AND LOWER(TRIM(COALESCE(product_name, \'\'))) = LOWER(TRIM(?))))'
        : 'LOWER(TRIM(COALESCE(product_name, \'\'))) = LOWER(TRIM(?))';
    final params = hasId ? <Object?>[productId, cleanName] : <Object?>[cleanName];

    final sql =
        'SELECT MAX(TRIM(customer_name)) AS customer_name, '
        'NULLIF(TRIM(COALESCE(customer_phone, \'\')), \'\') AS customer_phone, '
        'COUNT(*) AS order_count, '
        'MAX(transaction_date) AS last_order_date '
        'FROM sales_history '
        'WHERE entry_type = \'order\' '
        'AND TRIM(COALESCE(customer_name, \'\')) != \'\' '
        'AND $whereProduct '
        'GROUP BY LOWER(TRIM(customer_name)), TRIM(COALESCE(customer_phone, \'\')) '
        'ORDER BY last_order_date DESC, order_count DESC '
        'LIMIT 50;';

    try {
      final rows = await _d1Service.query(sql, params: params);
      return rows
          .map(CustomerSuggestion.fromMap)
          .where((c) => c.name.isNotEmpty)
          .toList(growable: false);
    } on D1Exception catch (e) {
      throw SalesHistoryException(e.message);
    }
  }

  Future<void> createEntry({
    required HistoryEntryType entryType,
    ProductModel? product,
    int quantity = 1,
    String? unit,
    required int unitPrice,
    required int totalAmount,
    String? customerName,
    String? customerPhone,
    String? notes,
    String? attachmentUrl,
    String? attachmentName,
    DateTime? transactionDate,
    required int createdBy,
    required String createdByName,
  }) async {
    if (totalAmount <= 0) {
      throw SalesHistoryException('Nominal transaksi harus lebih dari Rp 0.');
    }

    final cleanCustomerName = customerName?.trim();
    final cleanCustomerPhone = customerPhone?.trim();
    final cleanNotes = notes?.trim();
    final cleanUnit = unit?.trim();
    final sqliteDate =
        SalesHistoryModel.toSqliteUtc(transactionDate ?? DateTime.now());

    try {
      await _d1Service.query(
        'INSERT INTO sales_history '
        '(entry_type, product_id, product_name, product_type, quantity, unit, '
        'unit_price, total_amount, customer_name, customer_phone, notes, '
        'attachment_url, attachment_name, transaction_date, created_by, created_by_name) '
        'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?);',
        params: [
          entryType.dbValue,
          product?.id,
          product?.name,
          product?.type.dbValue,
          entryType.isOrder ? quantity : 1,
          cleanUnit == null || cleanUnit.isEmpty ? product?.unit : cleanUnit,
          entryType.isOrder ? unitPrice : totalAmount,
          totalAmount,
          cleanCustomerName == null || cleanCustomerName.isEmpty
              ? null
              : cleanCustomerName,
          cleanCustomerPhone == null || cleanCustomerPhone.isEmpty
              ? null
              : cleanCustomerPhone,
          cleanNotes == null || cleanNotes.isEmpty ? null : cleanNotes,
          attachmentUrl,
          attachmentName,
          sqliteDate,
          createdBy,
          createdByName,
        ],
      );

      // Kurangi stok otomatis jika order produk fisik (Barang)
      if (entryType.isOrder &&
          product != null &&
          product.type.isGoods &&
          quantity > 0) {
        await _d1Service.query(
          'UPDATE products SET stock = MAX(0, stock - ?), '
          'updated_at = datetime(\'now\') WHERE id = ?;',
          params: [quantity, product.id],
        );
      }
    } on D1Exception catch (e) {
      throw SalesHistoryException(e.message);
    }
  }

  Future<void> updateEntry({
    required SalesHistoryModel previous,
    required HistoryEntryType entryType,
    ProductModel? product,
    int quantity = 1,
    String? unit,
    required int unitPrice,
    required int totalAmount,
    String? customerName,
    String? customerPhone,
    String? notes,
    String? attachmentUrl,
    String? attachmentName,
    DateTime? transactionDate,
  }) async {
    if (totalAmount <= 0) {
      throw SalesHistoryException('Nominal transaksi harus lebih dari Rp 0.');
    }

    final cleanCustomerName = customerName?.trim();
    final cleanCustomerPhone = customerPhone?.trim();
    final cleanNotes = notes?.trim();
    final cleanUnit = unit?.trim();
    final sqliteDate = transactionDate != null
        ? SalesHistoryModel.toSqliteUtc(transactionDate)
        : (previous.transactionDate ??
            SalesHistoryModel.toSqliteUtc(DateTime.now()));

    final resolvedProductId =
        entryType.isOrder ? (product?.id ?? previous.productId) : null;
    final resolvedProductName =
        entryType.isOrder ? (product?.name ?? previous.productName) : null;
    final resolvedProductType = entryType.isOrder
        ? (product?.type ?? previous.productType)?.dbValue
        : null;
    final resolvedQty = entryType.isOrder ? quantity : 1;

    try {
      await _d1Service.query(
        'UPDATE sales_history SET '
        'entry_type = ?, product_id = ?, product_name = ?, product_type = ?, '
        'quantity = ?, unit = ?, unit_price = ?, total_amount = ?, '
        'customer_name = ?, customer_phone = ?, notes = ?, '
        'attachment_url = ?, attachment_name = ?, transaction_date = ?, '
        'updated_at = datetime(\'now\') '
        'WHERE id = ?;',
        params: [
          entryType.dbValue,
          resolvedProductId,
          resolvedProductName,
          resolvedProductType,
          resolvedQty,
          cleanUnit == null || cleanUnit.isEmpty ? product?.unit : cleanUnit,
          entryType.isOrder ? unitPrice : totalAmount,
          totalAmount,
          cleanCustomerName == null || cleanCustomerName.isEmpty
              ? null
              : cleanCustomerName,
          cleanCustomerPhone == null || cleanCustomerPhone.isEmpty
              ? null
              : cleanCustomerPhone,
          cleanNotes == null || cleanNotes.isEmpty ? null : cleanNotes,
          attachmentUrl,
          attachmentName,
          sqliteDate,
          previous.id,
        ],
      );

      // Kembalikan stok lama jika sebelumnya adalah order barang
      if (previous.entryType.isOrder &&
          previous.productId != null &&
          previous.productType == ProductType.goods &&
          previous.quantity > 0) {
        await _d1Service.query(
          'UPDATE products SET stock = stock + ?, '
          'updated_at = datetime(\'now\') WHERE id = ?;',
          params: [previous.quantity, previous.productId],
        );
      }

      // Kurangi stok baru jika hasil edit adalah order barang
      if (entryType.isOrder &&
          resolvedProductId != null &&
          resolvedProductType == ProductType.goods.dbValue &&
          resolvedQty > 0) {
        await _d1Service.query(
          'UPDATE products SET stock = MAX(0, stock - ?), '
          'updated_at = datetime(\'now\') WHERE id = ?;',
          params: [resolvedQty, resolvedProductId],
        );
      }
    } on D1Exception catch (e) {
      throw SalesHistoryException(e.message);
    }
  }

  Future<void> deleteEntry(int id) async {
    try {
      await _d1Service.query(
        'DELETE FROM sales_history WHERE id = ?;',
        params: [id],
      );
    } on D1Exception catch (e) {
      throw SalesHistoryException(e.message);
    }
  }
}
