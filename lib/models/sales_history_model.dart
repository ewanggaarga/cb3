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

enum ReferralPayoutStatus {
  unpaid,
  paid;

  static ReferralPayoutStatus fromString(String? value) {
    return switch ((value ?? '').toLowerCase().trim()) {
      'paid' => ReferralPayoutStatus.paid,
      _ => ReferralPayoutStatus.unpaid,
    };
  }

  String get dbValue => switch (this) {
        ReferralPayoutStatus.unpaid => 'unpaid',
        ReferralPayoutStatus.paid => 'paid',
      };

  String get label => switch (this) {
        ReferralPayoutStatus.unpaid => 'Belum Dibayar',
        ReferralPayoutStatus.paid => 'Sudah Dibayar',
      };

  bool get isPaid => this == ReferralPayoutStatus.paid;
  bool get isUnpaid => this == ReferralPayoutStatus.unpaid;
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
    this.referralCommissionPercent = 0,
    this.referralCommissionAmount = 0,
    this.referralPayoutStatus = ReferralPayoutStatus.unpaid,
    this.referralPaidAt,
    this.referralPaidByName,
    this.referralPayoutWdId,
    required this.createdBy,
    this.createdByName,
    this.createdByRole,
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
  final double referralCommissionPercent;
  final int referralCommissionAmount;
  final ReferralPayoutStatus referralPayoutStatus;
  final String? referralPaidAt;
  final String? referralPaidByName;
  final int? referralPayoutWdId;
  final int createdBy;
  final String? createdByName;
  final String? createdByRole;
  final String? transactionDate;
  final String? createdAt;

  bool get hasAttachment =>
      attachmentUrl != null && attachmentUrl!.trim().isNotEmpty;

  bool get isReferralEntry =>
      (createdByRole ?? '').toLowerCase().trim() == 'referral';

  bool get isReferralPaid => referralPayoutStatus.isPaid;

  String? get formattedPaidAt {
    final parsed = parseDate(referralPaidAt);
    if (parsed == null) return null;
    return formatDisplayDate(parsed);
  }

  factory SalesHistoryModel.fromMap(Map<String, dynamic> map) {
    final rawProductType = map['product_type']?.toString();

    return SalesHistoryModel(
      id: _parseInt(map['id']),
      entryType: HistoryEntryType.fromString(
        (map['entry_type'] ?? 'order').toString(),
      ),
      productId:
          map['product_id'] == null ? null : _parseInt(map['product_id']),
      productName: _cleanNullable(map['product_name']?.toString()),
      productType: rawProductType != null && rawProductType.trim().isNotEmpty
          ? ProductType.fromString(rawProductType)
          : null,
      quantity: _parseInt(map['quantity'], fallback: 1),
      unit: _cleanNullable(map['unit']?.toString()),
      unitPrice: _parseInt(map['unit_price']),
      totalAmount: _parseInt(map['total_amount']),
      customerName: _cleanNullable(map['customer_name']?.toString()),
      customerPhone: _cleanNullable(map['customer_phone']?.toString()),
      notes: _cleanNullable(map['notes']?.toString()),
      attachmentUrl: _cleanNullable(map['attachment_url']?.toString()),
      attachmentName: _cleanNullable(map['attachment_name']?.toString()),
      referralCommissionPercent:
          _parseDouble(map['referral_commission_percent']),
      referralCommissionAmount: _parseInt(map['referral_commission_amount']),
      referralPayoutStatus: ReferralPayoutStatus.fromString(
        map['referral_payout_status']?.toString(),
      ),
      referralPaidAt: _cleanNullable(map['referral_paid_at']?.toString()),
      referralPaidByName:
          _cleanNullable(map['referral_paid_by_name']?.toString()),
      referralPayoutWdId: map['referral_payout_wd_id'] == null
          ? null
          : _parseInt(map['referral_payout_wd_id']),
      createdBy: _parseInt(map['created_by']),
      createdByName: _cleanNullable(map['created_by_name']?.toString()),
      createdByRole: _cleanNullable(map['created_by_role']?.toString()),
      transactionDate: _cleanNullable(map['transaction_date']?.toString()),
      createdAt: _cleanNullable(map['created_at']?.toString()),
    );
  }

  static String? _cleanNullable(String? value) {
    if (value == null) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  static int _parseInt(Object? value, {int fallback = 0}) {
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? fallback;
  }

  static double _parseDouble(Object? value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? 0.0;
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

  static String toSqlUtc(DateTime localDateTime) {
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
    final rawPhone = map['customer_phone']?.toString().trim();
    final rawCount = map['order_count'];
    final count = rawCount is num
        ? rawCount.toInt()
        : (int.tryParse(rawCount?.toString() ?? '') ?? 1);
    return CustomerSuggestion(
      name: (map['customer_name'] ?? '').toString().trim(),
      phone: rawPhone == null || rawPhone.isEmpty ? null : rawPhone,
      orderCount: count,
      lastOrderDate: map['last_order_date']?.toString().trim(),
    );
  }
}
