import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/analytics_model.dart';
import '../../models/product_model.dart';
import '../../services/analytics_service.dart';
import '../../theme/app_theme.dart';
import 'product_analytics_detail_screen.dart';

class AnalyticsScreen extends StatefulWidget {
  const AnalyticsScreen({
    super.key,
    AnalyticsService? analyticsService,
  }) : _analyticsService = analyticsService;

  final AnalyticsService? _analyticsService;

  @override
  State<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends State<AnalyticsScreen> {
  late final AnalyticsService _analyticsService;

  AnalyticsPeriod _selectedPeriod = AnalyticsPeriod.last30Days;
  ProductType? _productTypeFilter;
  AnalyticsSummary? _summary;
  bool _isLoading = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _analyticsService = widget._analyticsService ?? AnalyticsService();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final result = await _analyticsService.loadAnalytics(
        period: _selectedPeriod,
      );
      if (!mounted) return;
      setState(() => _summary = result);
    } catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = 'Gagal memuat laporan analitik: $e');
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _changePeriod(AnalyticsPeriod period) {
    if (_selectedPeriod == period) return;
    HapticFeedback.selectionClick();
    setState(() => _selectedPeriod = period);
    _loadData();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
        systemNavigationBarColor: AppColors.surface,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: AppColors.surface,
        appBar: AppBar(
          title: Text(
            'Laporan & Analitik',
            style: theme.textTheme.titleMedium?.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.2,
            ),
          ),
          actions: [
            IconButton(
              onPressed: _isLoading ? null : _loadData,
              tooltip: 'Muat Ulang',
              icon: const Icon(Icons.refresh_rounded),
            ),
          ],
        ),
        body: Column(
          children: [
            Container(
              color: AppColors.obsidian,
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: AnalyticsPeriod.values.map((period) {
                    final selected = _selectedPeriod == period;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: InkWell(
                        onTap: () => _changePeriod(period),
                        borderRadius: BorderRadius.circular(100),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: selected
                                ? Colors.white
                                : Colors.white.withOpacity(0.08),
                            borderRadius: BorderRadius.circular(100),
                            border: Border.all(
                              color: selected
                                  ? Colors.white
                                  : Colors.white.withOpacity(0.14),
                            ),
                          ),
                          child: Text(
                            period.label,
                            style: theme.textTheme.labelMedium?.copyWith(
                              color:
                                  selected ? AppColors.obsidian : Colors.white70,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ),
            Expanded(child: _buildBody(theme)),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(ThemeData theme) {
    if (_isLoading) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.obsidian),
      );
    }

    if (_errorMessage != null || _summary == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.analytics_outlined,
                size: 46,
                color: AppColors.textSecondary,
              ),
              const SizedBox(height: 12),
              Text(
                _errorMessage ?? 'Data analitik tidak tersedia.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: _loadData,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Coba Lagi'),
              ),
            ],
          ),
        ),
      );
    }

    final summary = _summary!;
    final filteredProducts = summary.products.where((p) {
      if (_productTypeFilter != null && p.productType != _productTypeFilter) {
        return false;
      }
      return true;
    }).toList(growable: false);

    return RefreshIndicator(
      color: AppColors.obsidian,
      onRefresh: _loadData,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
        children: [
          _buildHeroOverviewCard(theme, summary),
          const SizedBox(height: 16),
          _buildDailyTrendCard(theme, summary.dailyTrend),
          const SizedBox(height: 16),
          _buildTypeSplitCard(theme, summary),
          const SizedBox(height: 22),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Analitik Per Produk',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      'Ketuk produk untuk melihat detail analitiknya',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _ProductFilterChip(
                label: 'Semua (${summary.products.length})',
                selected: _productTypeFilter == null,
                onTap: () => setState(() => _productTypeFilter = null),
              ),
              const SizedBox(width: 8),
              _ProductFilterChip(
                label: 'Barang',
                selected: _productTypeFilter == ProductType.goods,
                onTap: () =>
                    setState(() => _productTypeFilter = ProductType.goods),
              ),
              const SizedBox(width: 8),
              _ProductFilterChip(
                label: 'Layanan',
                selected: _productTypeFilter == ProductType.service,
                onTap: () =>
                    setState(() => _productTypeFilter = ProductType.service),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (filteredProducts.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 20),
              decoration: BoxDecoration(
                color: AppColors.card,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                children: [
                  const Icon(
                    Icons.inventory_2_outlined,
                    size: 38,
                    color: AppColors.textSecondary,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Belum ada transaksi produk pada periode ini.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            )
          else
            ...filteredProducts.asMap().entries.map((entry) {
              final rank = entry.key + 1;
              final item = entry.value;
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _ProductAnalyticsCard(
                  rank: rank,
                  item: item,
                  onTap: () {
                    HapticFeedback.lightImpact();
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => ProductAnalyticsDetailScreen(
                          analytics: item,
                          period: _selectedPeriod,
                        ),
                      ),
                    );
                  },
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _buildHeroOverviewCard(ThemeData theme, AnalyticsSummary summary) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.obsidian,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'Total Omzet Closing',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: Colors.white70,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(100),
                ),
                child: Text(
                  '${summary.totalOrderCount} Closing • ${summary.totalItemsSold} Item',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 10,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            ProductModel.formatRupiah(summary.totalOrderRevenue),
            style: theme.textTheme.headlineSmall?.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Rata-rata / closing: ${ProductModel.formatRupiah(summary.averageOrderValue)}',
            style: theme.textTheme.labelSmall?.copyWith(
              color: Colors.white60,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _DarkMiniMetric(
                  label: 'Saldo Bersih',
                  value: ProductModel.formatRupiah(summary.netCashflow),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _DarkMiniMetric(
                  label: 'Modal Masuk',
                  value: ProductModel.formatRupiah(summary.totalCapitalIn),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _DarkMiniMetric(
                  label: 'Total WD',
                  value: ProductModel.formatRupiah(summary.totalWithdrawal),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDailyTrendCard(ThemeData theme, List<DailyTrendPoint> points) {
    final maxRevenue = points.fold<int>(
      0,
      (maxVal, p) => p.revenue > maxVal ? p.revenue : maxVal,
    );

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'Tren Omzet 7 Hari Terakhir',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const Spacer(),
              if (maxRevenue > 0)
                Text(
                  'Puncak: ${ProductModel.formatRupiah(maxRevenue)}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 132,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: points.map((p) {
                final ratio = maxRevenue > 0 ? p.revenue / maxRevenue : 0.0;
                final barHeight = maxRevenue > 0 ? (ratio * 84).clamp(6.0, 84.0) : 6.0;
                final isPeak = maxRevenue > 0 && p.revenue == maxRevenue;

                return Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      if (p.orderCount > 0)
                        Text(
                          '${p.orderCount}x',
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: isPeak
                                ? AppColors.obsidian
                                : AppColors.textSecondary,
                          ),
                        ),
                      const SizedBox(height: 4),
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 280),
                        width: 22,
                        height: barHeight,
                        decoration: BoxDecoration(
                          color: isPeak
                              ? AppColors.obsidian
                              : (p.revenue > 0
                                  ? const Color(0xFF52525B)
                                  : AppColors.inputFill),
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        p.shortLabel,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontSize: 10,
                          color: AppColors.textSecondary,
                          height: 1.15,
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTypeSplitCard(ThemeData theme, AnalyticsSummary summary) {
    final goodsPct = summary.goodsSharePercent;
    final servicePct = summary.serviceSharePercent;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Komposisi Barang vs Layanan',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(100),
            child: SizedBox(
              height: 10,
              child: summary.totalOrderRevenue == 0
                  ? Container(color: AppColors.inputFill)
                  : Row(
                      children: [
                        if (goodsPct > 0)
                          Expanded(
                            flex: goodsPct.round().clamp(1, 100),
                            child: Container(color: AppColors.obsidian),
                          ),
                        if (servicePct > 0)
                          Expanded(
                            flex: servicePct.round().clamp(1, 100),
                            child: Container(color: const Color(0xFFA1A1AA)),
                          ),
                      ],
                    ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _SplitLegend(
                  color: AppColors.obsidian,
                  label: 'Barang (${goodsPct.toStringAsFixed(0)}%)',
                  amount: ProductModel.formatRupiah(summary.goodsRevenue),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _SplitLegend(
                  color: const Color(0xFFA1A1AA),
                  label: 'Layanan (${servicePct.toStringAsFixed(0)}%)',
                  amount: ProductModel.formatRupiah(summary.serviceRevenue),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DarkMiniMetric extends StatelessWidget {
  const _DarkMiniMetric({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.08),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: Colors.white60,
              fontSize: 10,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelMedium?.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _SplitLegend extends StatelessWidget {
  const _SplitLegend({
    required this.color,
    required this.label,
    required this.amount,
  });

  final Color color;
  final String label;
  final String amount;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
              Text(
                amount,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ProductFilterChip extends StatelessWidget {
  const _ProductFilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(100),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? AppColors.obsidian : AppColors.card,
          borderRadius: BorderRadius.circular(100),
          border: Border.all(
            color: selected ? AppColors.obsidian : AppColors.border,
          ),
        ),
        child: Text(
          label,
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: selected ? Colors.white : AppColors.textPrimary,
                fontWeight: FontWeight.w700,
              ),
        ),
      ),
    );
  }
}

class _ProductAnalyticsCard extends StatelessWidget {
  const _ProductAnalyticsCard({
    required this.rank,
    required this.item,
    required this.onTap,
  });

  final int rank;
  final ProductAnalytics item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isGoods = item.productType.isGoods;

    return Material(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: rank == 1 ? AppColors.obsidian : AppColors.inputFill,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '#$rank',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: rank == 1 ? Colors.white : AppColors.obsidian,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.productName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${isGoods ? 'Barang' : 'Layanan'} • ${item.orderCount} closing • ${item.totalQuantity} ${item.unit}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        ProductModel.formatRupiah(item.totalRevenue),
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        '${item.revenueSharePercent.toStringAsFixed(1)}%',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: AppColors.textSecondary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(width: 4),
                  const Icon(
                    Icons.chevron_right_rounded,
                    size: 20,
                    color: AppColors.textSecondary,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(100),
                child: LinearProgressIndicator(
                  value: (item.revenueSharePercent / 100).clamp(0.0, 1.0),
                  minHeight: 5,
                  backgroundColor: AppColors.inputFill,
                  valueColor: const AlwaysStoppedAnimation<Color>(
                    AppColors.obsidian,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
