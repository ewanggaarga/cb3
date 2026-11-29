import 'product_model.dart';
import 'sales_history_model.dart';

enum AnalyticsPeriod {
  today,
  last7Days,
  last30Days,
  thisMonth,
  all;

  String get label => switch (this) {
        AnalyticsPeriod.today => 'Hari Ini',
        AnalyticsPeriod.last7Days => '7 Hari',
        AnalyticsPeriod.last30Days => '30 Hari',
        AnalyticsPeriod.thisMonth => 'Bulan Ini',
        AnalyticsPeriod.all => 'Semua',
      };
}

class DailyTrendPoint {
  const DailyTrendPoint({
    required this.dateKey,
    required this.shortLabel,
    required this.revenue,
    required this.orderCount,
  });

  final String dateKey;
  final String shortLabel;
  final int revenue;
  final int orderCount;
}

class CustomerSpend {
  const CustomerSpend({
    required this.name,
    this.phone,
    required this.orderCount,
    required this.totalAmount,
  });

  final String name;
  final String? phone;
  final int orderCount;
  final int totalAmount;
}

class ProductAnalytics {
  const ProductAnalytics({
    required this.key,
    this.productId,
    required this.productName,
    required this.productType,
    required this.orderCount,
    required this.totalQuantity,
    required this.unit,
    required this.totalRevenue,
    required this.averageUnitPrice,
    required this.minUnitPrice,
    required this.maxUnitPrice,
    required this.revenueSharePercent,
    required this.uniqueCustomerCount,
    this.currentStock,
    this.estimatedProfit,
    required this.topCustomers,
    required this.transactions,
  });

  final String key;
  final int? productId;
  final String productName;
  final ProductType productType;
  final int orderCount;
  final int totalQuantity;
  final String unit;
  final int totalRevenue;
  final int averageUnitPrice;
  final int minUnitPrice;
  final int maxUnitPrice;
  final double revenueSharePercent;
  final int uniqueCustomerCount;
  final int? currentStock;
  final int? estimatedProfit;
  final List<CustomerSpend> topCustomers;
  final List<SalesHistoryModel> transactions;
}

class AnalyticsSummary {
  const AnalyticsSummary({
    required this.period,
    required this.totalOrderRevenue,
    required this.totalOrderCount,
    required this.totalItemsSold,
    required this.totalCapitalIn,
    required this.totalWithdrawal,
    required this.netCashflow,
    required this.averageOrderValue,
    required this.goodsRevenue,
    required this.serviceRevenue,
    required this.dailyTrend,
    required this.products,
  });

  final AnalyticsPeriod period;
  final int totalOrderRevenue;
  final int totalOrderCount;
  final int totalItemsSold;
  final int totalCapitalIn;
  final int totalWithdrawal;
  final int netCashflow;
  final int averageOrderValue;
  final int goodsRevenue;
  final int serviceRevenue;
  final List<DailyTrendPoint> dailyTrend;
  final List<ProductAnalytics> products;

  double get goodsSharePercent =>
      totalOrderRevenue > 0 ? (goodsRevenue / totalOrderRevenue) * 100 : 0;

  double get serviceSharePercent =>
      totalOrderRevenue > 0 ? (serviceRevenue / totalOrderRevenue) * 100 : 0;
}
