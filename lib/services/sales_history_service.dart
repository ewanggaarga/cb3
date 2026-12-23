import '../models/product_model.dart';
import '../models/sales_history_model.dart';
import 'api_service.dart';

class SalesHistoryException implements Exception {
  SalesHistoryException(this.message);

  final String message;

  @override
  String toString() => message;
}

class SalesHistoryService {
  SalesHistoryService({ApiService? apiService})
      : _apiService = apiService ?? ApiService();

  final ApiService _apiService;

  Future<List<SalesHistoryModel>> getHistory({
    HistoryEntryType? entryType,
    String? search,
    int? createdByUserId,
    bool onlyReferral = false,
  }) async {
    final where = <String>[];
    final params = <Object?>[];

    if (entryType != null) {
      where.add('s.entry_type = ?');
      params.add(entryType.dbValue);
    }

    if (createdByUserId != null) {
      where.add('s.created_by = ?');
      params.add(createdByUserId);
    }

    if (onlyReferral) {
      where.add('(s.created_by_role = \'referral\' OR u.role = \'referral\')');
    }

    final cleanSearch = search?.trim() ?? '';
    if (cleanSearch.isNotEmpty) {
      where.add(
        '(LOWER(COALESCE(s.product_name, \'\')) LIKE LOWER(?) '
        'OR LOWER(COALESCE(s.customer_name, \'\')) LIKE LOWER(?) '
        'OR LOWER(COALESCE(s.customer_phone, \'\')) LIKE LOWER(?) '
        'OR LOWER(COALESCE(s.notes, \'\')) LIKE LOWER(?))',
      );
      final pattern = '%$cleanSearch%';
      params.addAll([pattern, pattern, pattern, pattern]);
    }

    final whereClause = where.isEmpty ? '' : 'WHERE ${where.join(' AND ')}';
    final sql =
        'SELECT s.id, s.entry_type, s.product_id, s.product_name, s.product_type, '
        's.quantity, s.unit, s.unit_price, s.total_amount, s.customer_name, '
        's.customer_phone, s.notes, s.attachment_url, s.attachment_name, '
        's.referral_commission_percent, s.referral_commission_amount, '
        's.referral_payout_status, s.referral_paid_at, s.referral_paid_by_name, '
        's.referral_payout_wd_id, '
        's.created_by, COALESCE(s.created_by_name, u.full_name) AS created_by_name, '
        'COALESCE(u.role, s.created_by_role) AS created_by_role, '
        's.transaction_date, s.created_at '
        'FROM sales_history s '
        'LEFT JOIN users u ON u.id = s.created_by '
        '$whereClause '
        'ORDER BY s.transaction_date DESC, s.id DESC;';

    try {
      final rows = await _apiService.query(sql, params: params);
      return rows.map(SalesHistoryModel.fromMap).toList(growable: false);
    } on ApiException catch (e) {
      throw SalesHistoryException(e.message);
    }
  }

  /// Mengambil daftar customer unik dari riwayat order sebelumnya
  /// berdasarkan Master Barang / Layanan yang dipilih untuk auto-fill.
  /// Jika [createdByUserId] diisi (khusus role referral), hanya mengambil
  /// riwayat customer milik user referral ybs.
  Future<List<CustomerSuggestion>> getCustomerSuggestionsByProduct({
    int? productId,
    String? productName,
    int? createdByUserId,
  }) async {
    final hasId = productId != null && productId > 0;
    final cleanName = productName?.trim() ?? '';
    if (!hasId && cleanName.isEmpty) {
      return const [];
    }

    final whereProduct = hasId
        ? '(product_id = ? OR (product_id IS NULL AND LOWER(TRIM(COALESCE(product_name, \'\'))) = LOWER(TRIM(?))))'
        : 'LOWER(TRIM(COALESCE(product_name, \'\'))) = LOWER(TRIM(?))';
    final params =
        hasId ? <Object?>[productId, cleanName] : <Object?>[cleanName];

    var userFilter = '';
    if (createdByUserId != null) {
      userFilter = 'AND created_by = ? ';
      params.add(createdByUserId);
    }

    final sql =
        'SELECT MAX(TRIM(customer_name)) AS customer_name, '
        'MAX(NULLIF(TRIM(COALESCE(customer_phone, \'\')), \'\')) AS customer_phone, '
        'COUNT(*) AS order_count, '
        'MAX(transaction_date) AS last_order_date '
        'FROM sales_history '
        'WHERE entry_type = \'order\' '
        'AND TRIM(COALESCE(customer_name, \'\')) != \'\' '
        'AND $whereProduct '
        '$userFilter'
        'GROUP BY LOWER(TRIM(customer_name)), TRIM(COALESCE(customer_phone, \'\')) '
        'ORDER BY last_order_date DESC, order_count DESC '
        'LIMIT 50;';

    try {
      final rows = await _apiService.query(sql, params: params);
      return rows
          .map(CustomerSuggestion.fromMap)
          .where((c) => c.name.isNotEmpty)
          .toList(growable: false);
    } on ApiException catch (e) {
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
    String createdByRole = 'member',
    double? referralCommissionPercent,
    int? referralCommissionAmount,
  }) async {
    if (totalAmount <= 0) {
      throw SalesHistoryException('Nominal transaksi harus lebih dari Rp 0.');
    }

    final cleanCustomerName = customerName?.trim();
    final cleanCustomerPhone = customerPhone?.trim();
    final cleanNotes = notes?.trim();
    final cleanUnit = unit?.trim();
    final sqlDate =
        SalesHistoryModel.toSqlUtc(transactionDate ?? DateTime.now());

    final isReferralOrder =
        entryType.isOrder && createdByRole.toLowerCase().trim() == 'referral';
    final resolvedPct = isReferralOrder
        ? (referralCommissionPercent ?? product?.referralCommissionPercent ?? 0)
        : 0.0;
    final resolvedCommAmt = isReferralOrder
        ? (referralCommissionAmount ??
            ((totalAmount * resolvedPct) / 100).round())
        : 0;

    try {
      await _apiService.query(
        'INSERT INTO sales_history '
        '(entry_type, product_id, product_name, product_type, quantity, unit, '
        'unit_price, total_amount, customer_name, customer_phone, notes, '
        'attachment_url, attachment_name, referral_commission_percent, '
        'referral_commission_amount, transaction_date, created_by, '
        'created_by_name, created_by_role) '
        'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?);',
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
          resolvedPct,
          resolvedCommAmt,
          sqlDate,
          createdBy,
          createdByName,
          createdByRole,
        ],
      );

      // Kurangi stok otomatis jika order produk fisik (Barang)
      if (entryType.isOrder &&
          product != null &&
          product.type.isGoods &&
          quantity > 0) {
        await _apiService.query(
          'UPDATE products SET stock = GREATEST(0, stock - ?), '
          'updated_at = UTC_TIMESTAMP() WHERE id = ?;',
          params: [quantity, product.id],
        );
      }
    } on ApiException catch (e) {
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
    double? referralCommissionPercent,
    int? referralCommissionAmount,
  }) async {
    if (totalAmount <= 0) {
      throw SalesHistoryException('Nominal transaksi harus lebih dari Rp 0.');
    }

    final cleanCustomerName = customerName?.trim();
    final cleanCustomerPhone = customerPhone?.trim();
    final cleanNotes = notes?.trim();
    final cleanUnit = unit?.trim();
    final sqlDate = transactionDate != null
        ? SalesHistoryModel.toSqlUtc(transactionDate)
        : (previous.transactionDate ??
            SalesHistoryModel.toSqlUtc(DateTime.now()));

    final resolvedProductId =
        entryType.isOrder ? (product?.id ?? previous.productId) : null;
    final resolvedProductName =
        entryType.isOrder ? (product?.name ?? previous.productName) : null;
    final resolvedProductType = entryType.isOrder
        ? (product?.type ?? previous.productType)?.dbValue
        : null;
    final resolvedQty = entryType.isOrder ? quantity : 1;

    final isReferralOrder = entryType.isOrder && previous.isReferralEntry;
    final resolvedPct = isReferralOrder
        ? (referralCommissionPercent ??
            product?.referralCommissionPercent ??
            previous.referralCommissionPercent)
        : 0.0;
    final resolvedCommAmt = isReferralOrder
        ? (referralCommissionAmount ??
            ((totalAmount * resolvedPct) / 100).round())
        : 0;

    try {
      await _apiService.query(
        'UPDATE sales_history SET '
        'entry_type = ?, product_id = ?, product_name = ?, product_type = ?, '
        'quantity = ?, unit = ?, unit_price = ?, total_amount = ?, '
        'customer_name = ?, customer_phone = ?, notes = ?, '
        'attachment_url = ?, attachment_name = ?, '
        'referral_commission_percent = ?, referral_commission_amount = ?, '
        'transaction_date = ?, updated_at = UTC_TIMESTAMP() '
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
          resolvedPct,
          resolvedCommAmt,
          sqlDate,
          previous.id,
        ],
      );

      // Kembalikan stok lama jika sebelumnya adalah order barang
      if (previous.entryType.isOrder &&
          previous.productId != null &&
          previous.productType == ProductType.goods &&
          previous.quantity > 0) {
        await _apiService.query(
          'UPDATE products SET stock = stock + ?, '
          'updated_at = UTC_TIMESTAMP() WHERE id = ?;',
          params: [previous.quantity, previous.productId],
        );
      }

      // Kurangi stok baru jika hasil edit adalah order barang
      if (entryType.isOrder &&
          resolvedProductId != null &&
          resolvedProductType == ProductType.goods.dbValue &&
          resolvedQty > 0) {
        await _apiService.query(
          'UPDATE products SET stock = GREATEST(0, stock - ?), '
          'updated_at = UTC_TIMESTAMP() WHERE id = ?;',
          params: [resolvedQty, resolvedProductId],
        );
      }
    } on ApiException catch (e) {
      throw SalesHistoryException(e.message);
    }
  }

  /// Menandai 1 atau beberapa closing referral sebagai Sudah Dibayar / Belum Dibayar.
  /// Saat ditandai `paid` dengan [entries] yang memiliki total komisi > 0,
  /// otomatis membuat 1 catatan WD / Tarik Dana kumulatif di `sales_history`
  /// lengkap dengan rincian setiap closing agar 100% tertelusur.
  /// Mengembalikan ID catatan WD yang dibuat (jika ada).
  Future<int?> updateReferralPayoutStatus({
    required List<SalesHistoryModel> entries,
    required ReferralPayoutStatus status,
    required int updatedByUserId,
    required String updatedByName,
    required String updatedByRole,
    String? extraNotes,
    String? attachmentUrl,
    String? attachmentName,
  }) async {
    if (entries.isEmpty) return null;

    final entryIds = entries.map((e) => e.id).toList(growable: false);
    final placeholders = List.filled(entryIds.length, '?').join(', ');

    try {
      if (status.isPaid) {
        final totalCommission = entries.fold<int>(
          0,
          (sum, e) => sum + e.referralCommissionAmount,
        );

        int? wdId;
        if (totalCommission > 0) {
          final referralNames = entries
              .map((e) => (e.createdByName ?? 'Referral').trim())
              .where((n) => n.isNotEmpty)
              .toSet();
          final customerLabel = referralNames.length == 1
              ? 'Komisi Referral - ${referralNames.first}'
              : 'Komisi Referral (${referralNames.length} akun)';

          final detailNotes = buildReferralPayoutNotes(
            entries: entries,
            totalCommission: totalCommission,
            extraNotes: extraNotes,
          );

          final sqlDate = SalesHistoryModel.toSqlUtc(DateTime.now());
          wdId = await _apiService.executeAndReturnId(
            'INSERT INTO sales_history '
            '(entry_type, product_id, product_name, product_type, quantity, unit, '
            'unit_price, total_amount, customer_name, customer_phone, notes, '
            'attachment_url, attachment_name, referral_commission_percent, '
            'referral_commission_amount, transaction_date, created_by, '
            'created_by_name, created_by_role) '
            'VALUES (?, NULL, NULL, NULL, 1, NULL, ?, ?, ?, NULL, ?, ?, ?, 0, 0, ?, ?, ?, ?);',
            params: [
              HistoryEntryType.withdrawal.dbValue,
              totalCommission,
              totalCommission,
              customerLabel,
              detailNotes,
              attachmentUrl,
              attachmentName,
              sqlDate,
              updatedByUserId,
              updatedByName,
              updatedByRole,
            ],
          );
        }

        await _apiService.query(
          'UPDATE sales_history SET '
          'referral_payout_status = ?, '
          'referral_paid_at = UTC_TIMESTAMP(), '
          'referral_paid_by_name = ?, '
          'referral_payout_wd_id = ?, '
          'updated_at = UTC_TIMESTAMP() '
          'WHERE id IN ($placeholders);',
          params: <Object?>[status.dbValue, updatedByName, wdId, ...entryIds],
        );

        return wdId;
      } else {
        await _apiService.query(
          'UPDATE sales_history SET '
          'referral_payout_status = ?, '
          'referral_paid_at = NULL, '
          'referral_paid_by_name = NULL, '
          'referral_payout_wd_id = NULL, '
          'updated_at = UTC_TIMESTAMP() '
          'WHERE id IN ($placeholders);',
          params: <Object?>[status.dbValue, ...entryIds],
        );
        return null;
      }
    } on ApiException catch (e) {
      throw SalesHistoryException(e.message);
    }
  }

  static String buildReferralPayoutNotes({
    required List<SalesHistoryModel> entries,
    required int totalCommission,
    String? extraNotes,
  }) {
    final buf = StringBuffer()
      ..writeln('Pembayaran Komisi Referral (${entries.length} closing)')
      ..writeln('Total Komisi: ${ProductModel.formatRupiah(totalCommission)}')
      ..writeln('--------------------------------');

    for (var i = 0; i < entries.length; i++) {
      final e = entries[i];
      final refName = e.createdByName ?? 'Referral';
      final prodName = e.productName ?? 'Order Produk';
      final cstPart = e.customerName != null ? ' • Cst: ${e.customerName}' : '';
      buf
        ..writeln('${i + 1}. #${e.id} | ${e.formattedDate} | $refName')
        ..writeln('   $prodName$cstPart')
        ..writeln(
          '   Omzet: ${ProductModel.formatRupiah(e.totalAmount)} • '
          'Komisi (${ProductModel.formatPercent(e.referralCommissionPercent)}): '
          '${ProductModel.formatRupiah(e.referralCommissionAmount)}',
        );
    }

    final cleanExtra = extraNotes?.trim();
    if (cleanExtra != null && cleanExtra.isNotEmpty) {
      buf
        ..writeln('--------------------------------')
        ..writeln('Catatan: $cleanExtra');
    }

    return buf.toString().trim();
  }

  Future<void> deleteEntry(int id) async {
    try {
      await _apiService.query(
        'DELETE FROM sales_history WHERE id = ?;',
        params: [id],
      );
    } on ApiException catch (e) {
      throw SalesHistoryException(e.message);
    }
  }
}
