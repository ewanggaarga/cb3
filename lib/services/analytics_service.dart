import '../models/analytics_model.dart';
import '../models/product_model.dart';
import '../models/sales_history_model.dart';
import 'product_service.dart';
import 'sales_history_service.dart';

class AnalyticsService {
  AnalyticsService({
    SalesHistoryService? historyService,
    ProductService? productService,
  })  : _historyService = historyService ?? SalesHistoryService(),
        _productService = productService ?? ProductService();

  final SalesHistoryService _historyService;
  final ProductService _productService;

  Future<AnalyticsSummary> loadAnalytics({
    AnalyticsPeriod period = AnalyticsPeriod.last30Days,
    DateTime? now,
  }) async {
    final results = await Future.wait([
      _historyService.getHistory(),
      _productService.getProducts(),
    ]);
    final entries = results[0] as List<SalesHistoryModel>;
    final products = results[1] as List<ProductModel>;

    return computeSummary(
      entries: entries,
      catalogProducts: products,
      period: period,
      now: now,
    );
  }

  static AnalyticsSummary computeSummary({
    required List<SalesHistoryModel> entries,
    required List<ProductModel> catalogProducts,
    required AnalyticsPeriod period,
    DateTime? now,
  }) {
    final referenceNow = now ?? DateTime.now();
    final filtered = entries
        .where((e) => _matchesPeriod(e.transactionDate ?? e.createdAt, period, referenceNow))
        .toList(growable: false);

    final catalogById = <int, ProductModel>{
      for (final p in catalogProducts) p.id: p,
    };

    var totalOrderRevenue = 0;
    var totalOrderCount = 0;
    var totalItemsSold = 0;
    var totalCapitalIn = 0;
    var totalWithdrawal = 0;
    var goodsRevenue = 0;
    var serviceRevenue = 0;

    final orders = <SalesHistoryModel>[];

    for (final entry in filtered) {
      switch (entry.entryType) {
        case HistoryEntryType.order:
          orders.add(entry);
          totalOrderRevenue += entry.totalAmount;
          totalOrderCount += 1;
          totalItemsSold += entry.quantity;
          if (entry.productType == ProductType.service) {
            serviceRevenue += entry.totalAmount;
          } else {
            goodsRevenue += entry.totalAmount;
          }
        case HistoryEntryType.capitalIn:
          totalCapitalIn += entry.totalAmount;
        case HistoryEntryType.withdrawal:
          totalWithdrawal += entry.totalAmount;
      }
    }

    final netCashflow = totalOrderRevenue + totalCapitalIn - totalWithdrawal;
    final avgOrder =
        totalOrderCount > 0 ? totalOrderRevenue ~/ totalOrderCount : 0;

    // 7-day trend ending on referenceNow
    final dailyTrend = _buildDailyTrend(orders, referenceNow);

    // Group orders per product
    final grouped = <String, List<SalesHistoryModel>>{};
    for (final order in orders) {
      final key = order.productId != null
          ? 'id:${order.productId}'
          : 'name:${(order.productName ?? 'Produk Lainnya').toLowerCase().trim()}';
      grouped.putIfAbsent(key, () => []).add(order);
    }

    final productStats = <ProductAnalytics>[];
    for (final entry in grouped.entries) {
      final list = entry.value;
      final first = list.first;
      final catalog =
          first.productId != null ? catalogById[first.productId!] : null;

      final productName =
          catalog?.name ?? first.productName ?? 'Produk Lainnya';
      final productType =
          catalog?.type ?? first.productType ?? ProductType.goods;
      final unit = catalog?.unit ?? first.unit ?? productType.defaultUnit;

      var revenue = 0;
      var qty = 0;
      var minPrice = list.first.unitPrice;
      var maxPrice = list.first.unitPrice;

      final customerMap = <String, _CustomerAcc>{};

      for (final tx in list) {
        revenue += tx.totalAmount;
        qty += tx.quantity;
        if (tx.unitPrice < minPrice) minPrice = tx.unitPrice;
        if (tx.unitPrice > maxPrice) maxPrice = tx.unitPrice;

        final cname = tx.customerName?.trim();
        if (cname != null && cname.isNotEmpty) {
          final ckey = cname.toLowerCase();
          final acc = customerMap.putIfAbsent(
            ckey,
            () => _CustomerAcc(name: cname, phone: tx.customerPhone),
          );
          acc.orderCount += 1;
          acc.totalAmount += tx.totalAmount;
          acc.phone ??= tx.customerPhone;
        }
      }

      final avgUnitPrice = qty > 0 ? revenue ~/ qty : 0;
      final share = totalOrderRevenue > 0
          ? (revenue / totalOrderRevenue) * 100
          : 0.0;

      int? estimatedProfit;
      if (productType.isGoods && catalog != null && catalog.costPrice > 0) {
        estimatedProfit = revenue - (catalog.costPrice * qty);
      }

      final topCustomers = customerMap.values
          .map(
            (c) => CustomerSpend(
              name: c.name,
              phone: c.phone,
              orderCount: c.orderCount,
              totalAmount: c.totalAmount,
            ),
          )
          .toList()
        ..sort((a, b) => b.totalAmount.compareTo(a.totalAmount));

      productStats.add(
        ProductAnalytics(
          key: entry.key,
          productId: first.productId,
          productName: productName,
          productType: productType,
          orderCount: list.length,
          totalQuantity: qty,
          unit: unit,
          totalRevenue: revenue,
          averageUnitPrice: avgUnitPrice,
          minUnitPrice: minPrice,
          maxUnitPrice: maxPrice,
          revenueSharePercent: share,
          uniqueCustomerCount: customerMap.length,
          currentStock: productType.isGoods ? catalog?.stock : null,
          estimatedProfit: estimatedProfit,
          topCustomers: topCustomers,
          transactions: list,
        ),
      );
    }

    productStats.sort((a, b) => b.totalRevenue.compareTo(a.totalRevenue));

    return AnalyticsSummary(
      period: period,
      totalOrderRevenue: totalOrderRevenue,
      totalOrderCount: totalOrderCount,
      totalItemsSold: totalItemsSold,
      totalCapitalIn: totalCapitalIn,
      totalWithdrawal: totalWithdrawal,
      netCashflow: netCashflow,
      averageOrderValue: avgOrder,
      goodsRevenue: goodsRevenue,
      serviceRevenue: serviceRevenue,
      dailyTrend: dailyTrend,
      products: productStats,
    );
  }

  static DateTime? _parseSqliteDate(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final normalized = raw.trim().contains('T')
        ? raw.trim()
        : raw.trim().replaceFirst(' ', 'T');
    final parsed = DateTime.tryParse(normalized);
    if (parsed == null) return null;
    // SQLite datetime('now') is UTC; convert to local when no tz suffix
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

  static bool _matchesPeriod(
    String? rawDate,
    AnalyticsPeriod period,
    DateTime now,
  ) {
    if (period == AnalyticsPeriod.all) return true;
    final dt = _parseSqliteDate(rawDate);
    if (dt == null) return true;

    final startOfToday = DateTime(now.year, now.month, now.day);
    return switch (period) {
      AnalyticsPeriod.today => !dt.isBefore(startOfToday),
      AnalyticsPeriod.last7Days =>
        !dt.isBefore(startOfToday.subtract(const Duration(days: 6))),
      AnalyticsPeriod.last30Days =>
        !dt.isBefore(startOfToday.subtract(const Duration(days: 29))),
      AnalyticsPeriod.thisMonth =>
        dt.year == now.year && dt.month == now.month,
      AnalyticsPeriod.all => true,
    };
  }

  static List<DailyTrendPoint> _buildDailyTrend(
    List<SalesHistoryModel> orders,
    DateTime now,
  ) {
    final startOfToday = DateTime(now.year, now.month, now.day);
    final buckets = <String, _DayAcc>{};
    final dayOrder = <String>[];

    const weekdayLabels = ['Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min'];

    for (var i = 6; i >= 0; i--) {
      final d = startOfToday.subtract(Duration(days: i));
      final key =
          '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
      dayOrder.add(key);
      buckets[key] = _DayAcc(
        shortLabel: '${weekdayLabels[d.weekday - 1]}\n${d.day}',
      );
    }

    for (final order in orders) {
      final dt = _parseSqliteDate(order.transactionDate ?? order.createdAt);
      if (dt == null) continue;
      final key =
          '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
      final bucket = buckets[key];
      if (bucket != null) {
        bucket.revenue += order.totalAmount;
        bucket.count += 1;
      }
    }

    return dayOrder
        .map(
          (k) => DailyTrendPoint(
            dateKey: k,
            shortLabel: buckets[k]!.shortLabel,
            revenue: buckets[k]!.revenue,
            orderCount: buckets[k]!.count,
          ),
        )
        .toList(growable: false);
  }
}

class _CustomerAcc {
  _CustomerAcc({required this.name, this.phone});

  final String name;
  String? phone;
  int orderCount = 0;
  int totalAmount = 0;
}

class _DayAcc {
  _DayAcc({required this.shortLabel});

  final String shortLabel;
  int revenue = 0;
  int count = 0;
}
