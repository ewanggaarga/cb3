import 'product_model.dart';

enum HistoryEntryType {
  order,
  capitalIn,
  withdrawal;

  static HistoryEntryType fromString(String value) {
    return switch (value.toLowerCase().trim()) {
      'capital_in' => HistoryEntryType.capitalIn,
      'withdrawal' => HistoryEntryType.withdrawal,
      _ => HistoryEntryType.order,
    };
  }

  String get dbValue => switch (this) {
        HistoryEntryType.order => 'order',
        HistoryEntryType.capitalIn => 'capital_in',
        HistoryEntryType.withdrawal => 'withdrawal',
      };

  String get label => switch (this) {
        HistoryEntryType.order => 'Order / Closing',
        HistoryEntryType.capitalIn => 'Tambah Modal',
        HistoryEntryType.withdrawal => 'WD',
      };

  String get shortLabel => switch (this) {
        HistoryEntryType.order => 'CLOSING',
        HistoryEntryType.capitalIn => 'MODAL',
        HistoryEntryType.withdrawal => 'WD',
      };

  bool get isIncome => this != HistoryEntryType.withdrawal;
  bool get isOrder => this == HistoryEntryType.order;
  bool get isWithdrawal => this == HistoryEntryType.withdrawal;
}

class SalesHistoryModel {
  const SalesHistoryModel({
    required this.id,
    required this.entryType,
    this.productId,
    this.productName,
    this.productType,
    required this.quantity,
    this.unit,
    required this.unitPrice,
    required this.totalAmount,
    this.customerName,
    this.customerPhone,
    this.notes,
    this.attachmentUrl,
    this.attachmentName,
    required this.createdBy,
    this.createdByName,
    this.transactionDate,
    this.createdAt,
  });

  final int id;
  final HistoryEntryType entryType;
  final int? productId;
  final String? productName;
  final ProductType? productType;
  final int quantity;
  final String? unit;
  final int unitPrice;
  final int totalAmount;
  final String? customerName;
  final String? customerPhone;
  final String? notes;
  final String? attachmentUrl;
  final String? attachmentName;
  final int createdBy;
  final String? createdByName;
  final String? transactionDate;
  final String? createdAt;

  bool get hasAttachment =>
      attachmentUrl != null && attachmentUrl!.trim().isNotEmpty;

  factory SalesHistoryModel.fromMap(Map<String, dynamic> map) {
    final rawProductType = map['product_type'] as String?;

    return SalesHistoryModel(
      id: (map['id'] as num).toInt(),
      entryType: HistoryEntryType.fromString(
        (map['entry_type'] as String?) ?? 'order',
      ),
      productId: (map['product_id'] as num?)?.toInt(),
      productName: _cleanNullable(map['product_name'] as String?),
      productType: rawProductType != null && rawProductType.trim().isNotEmpty
          ? ProductType.fromString(rawProductType)
          : null,
      quantity: (map['quantity'] as num?)?.toInt() ?? 1,
      unit: _cleanNullable(map['unit'] as String?),
      unitPrice: (map['unit_price'] as num?)?.toInt() ?? 0,
      totalAmount: (map['total_amount'] as num?)?.toInt() ?? 0,
      customerName: _cleanNullable(map['customer_name'] as String?),
      customerPhone: _cleanNullable(map['customer_phone'] as String?),
      notes: _cleanNullable(map['notes'] as String?),
      attachmentUrl: _cleanNullable(map['attachment_url'] as String?),
      attachmentName: _cleanNullable(map['attachment_name'] as String?),
      createdBy: (map['created_by'] as num?)?.toInt() ?? 0,
      createdByName: _cleanNullable(map['created_by_name'] as String?),
      transactionDate: _cleanNullable(map['transaction_date'] as String?),
      createdAt: _cleanNullable(map['created_at'] as String?),
    );
  }

  static String? _cleanNullable(String? value) {
    if (value == null) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  static const _monthsId = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'Mei',
    'Jun',
    'Jul',
    'Agu',
    'Sep',
    'Okt',
    'Nov',
    'Des',
  ];

  static DateTime? parseDate(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final normalized = raw.trim().contains('T')
        ? raw.trim()
        : raw.trim().replaceFirst(' ', 'T');
    final parsed = DateTime.tryParse(normalized);
    if (parsed == null) return null;
    if (!normalized.endsWith('Z') && !normalized.contains('+')) {
      return DateTime.utc(
        parsed.year,
        parsed.month,
        parsed.day,
        parsed.hour,
        parsed.minute,
        parsed.second,
      ).toLocal();
    }
    return parsed.toLocal();
  }

  static String toSqliteUtc(DateTime localDateTime) {
    final u = localDateTime.toUtc();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${u.year}-${two(u.month)}-${two(u.day)} '
        '${two(u.hour)}:${two(u.minute)}:${two(u.second)}';
  }

  static String formatDisplayDate(DateTime dt) {
    final local = dt.toLocal();
    return '${local.day.toString().padLeft(2, '0')} '
        '${_monthsId[local.month - 1]} ${local.year}';
  }

  String get formattedDate {
    final parsed = parseDate(transactionDate ?? createdAt);
    if (parsed == null) return transactionDate ?? '';
    return formatDisplayDate(parsed);
  }
}

class CustomerSuggestion {
  const CustomerSuggestion({
    required this.name,
    this.phone,
    this.orderCount = 1,
    this.lastOrderDate,
  });

  final String name;
  final String? phone;
  final int orderCount;
  final String? lastOrderDate;

  factory CustomerSuggestion.fromMap(Map<String, dynamic> map) {
    final rawPhone = (map['customer_phone'] as String?)?.trim();
    return CustomerSuggestion(
      name: ((map['customer_name'] as String?) ?? '').trim(),
      phone: rawPhone == null || rawPhone.isEmpty ? null : rawPhone,
      orderCount: (map['order_count'] as num?)?.toInt() ?? 1,
      lastOrderDate: (map['last_order_date'] as String?)?.trim(),
    );
  }
}
