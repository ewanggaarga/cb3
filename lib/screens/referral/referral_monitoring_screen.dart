import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/analytics_model.dart';
import '../../models/product_model.dart';
import '../../models/sales_history_model.dart';
import '../../models/user_model.dart';
import '../../services/sales_history_service.dart';
import '../../services/user_service.dart';
import '../../theme/app_theme.dart';

class ReferralUserSummary {
  const ReferralUserSummary({
    required this.userId,
    required this.fullName,
    required this.username,
    required this.isActive,
    required this.orderCount,
    required this.totalRevenue,
    required this.totalCommission,
  });

  final int userId;
  final String fullName;
  final String username;
  final bool isActive;
  final int orderCount;
  final int totalRevenue;
  final int totalCommission;
}

class ReferralMonitoringScreen extends StatefulWidget {
  const ReferralMonitoringScreen({
    super.key,
    SalesHistoryService? historyService,
    UserService? userService,
  })  : _historyService = historyService,
        _userService = userService;

  final SalesHistoryService? _historyService;
  final UserService? _userService;

  @override
  State<ReferralMonitoringScreen> createState() =>
      _ReferralMonitoringScreenState();
}

class _ReferralMonitoringScreenState extends State<ReferralMonitoringScreen> {
  late final SalesHistoryService _historyService;
  late final UserService _userService;
  final _searchController = TextEditingController();

  List<UserModel> _referralUsers = const [];
  List<SalesHistoryModel> _allReferralEntries = const [];
  AnalyticsPeriod _selectedPeriod = AnalyticsPeriod.all;
  int? _selectedReferralUserId;
  String _searchQuery = '';
  bool _isLoading = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _historyService = widget._historyService ?? SalesHistoryService();
    _userService = widget._userService ?? UserService();
    _loadData();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final results = await Future.wait([
        _userService.getUsers(role: UserRole.referral),
        _historyService.getHistory(
          entryType: HistoryEntryType.order,
          onlyReferral: true,
        ),
      ]);
      if (!mounted) return;
      setState(() {
        _referralUsers = results[0] as List<UserModel>;
        _allReferralEntries = results[1] as List<SalesHistoryModel>;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Gagal memuat data monitoring referral: $e';
      });
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  bool _matchesPeriod(String? rawDate) {
    if (_selectedPeriod == AnalyticsPeriod.all) return true;
    final dt = SalesHistoryModel.parseDate(rawDate);
    if (dt == null) return true;
    final now = DateTime.now();
    final startOfToday = DateTime(now.year, now.month, now.day);
    return switch (_selectedPeriod) {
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

  List<SalesHistoryModel> get _periodEntries => _allReferralEntries
      .where((e) => _matchesPeriod(e.transactionDate ?? e.createdAt))
      .toList(growable: false);

  List<ReferralUserSummary> get _userSummaries {
    final entries = _periodEntries;
    final byUser = <int, List<SalesHistoryModel>>{};
    for (final e in entries) {
      byUser.putIfAbsent(e.createdBy, () => []).add(e);
    }

    final summaries = <ReferralUserSummary>[];
    final seenIds = <int>{};

    for (final u in _referralUsers) {
      seenIds.add(u.id);
      final list = byUser[u.id] ?? const <SalesHistoryModel>[];
      summaries.add(
        ReferralUserSummary(
          userId: u.id,
          fullName: u.fullName,
          username: u.username,
          isActive: u.isActive,
          orderCount: list.length,
          totalRevenue: list.fold(0, (s, e) => s + e.totalAmount),
          totalCommission:
              list.fold(0, (s, e) => s + e.referralCommissionAmount),
        ),
      );
    }

    // Sertakan jika ada transaksi referral dari user yang sudah dihapus/berubah
    for (final entry in byUser.entries) {
      if (seenIds.contains(entry.key)) continue;
      final list = entry.value;
      final first = list.first;
      summaries.add(
        ReferralUserSummary(
          userId: entry.key,
          fullName: first.createdByName ?? 'Referral #${entry.key}',
          username: 'user_${entry.key}',
          isActive: false,
          orderCount: list.length,
          totalRevenue: list.fold(0, (s, e) => s + e.totalAmount),
          totalCommission:
              list.fold(0, (s, e) => s + e.referralCommissionAmount),
        ),
      );
    }

    summaries.sort((a, b) => b.totalRevenue.compareTo(a.totalRevenue));
    return summaries;
  }

  List<SalesHistoryModel> get _filteredTransactions {
    return _periodEntries.where((e) {
      if (_selectedReferralUserId != null &&
          e.createdBy != _selectedReferralUserId) {
        return false;
      }
      if (_searchQuery.isNotEmpty) {
        final q = _searchQuery.toLowerCase();
        return (e.createdByName ?? '').toLowerCase().contains(q) ||
            (e.productName ?? '').toLowerCase().contains(q) ||
            (e.customerName ?? '').toLowerCase().contains(q) ||
            (e.customerPhone ?? '').toLowerCase().contains(q);
      }
      return true;
    }).toList(growable: false);
  }

  Future<void> _openAttachment(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: AppColors.danger,
          content: Text('Tidak dapat membuka link lampiran.'),
        ),
      );
    }
  }

  void _showNotesModal(SalesHistoryModel entry) {
    HapticFeedback.selectionClick();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        final theme = Theme.of(ctx);
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.border,
                      borderRadius: BorderRadius.circular(100),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Keterangan Transaksi Referral',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.inputFill,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: SelectableText(
                    entry.notes ?? '-',
                    style: theme.textTheme.bodyMedium?.copyWith(height: 1.5),
                  ),
                ),
                const SizedBox(height: 18),
                FilledButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('Tutup'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final entries = _periodEntries;
    final totalRevenue = entries.fold<int>(0, (s, e) => s + e.totalAmount);
    final totalCommission =
        entries.fold<int>(0, (s, e) => s + e.referralCommissionAmount);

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
            'Monitoring Referral',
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
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: AnalyticsPeriod.values.map((period) {
                        final selected = _selectedPeriod == period;
                        return Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: InkWell(
                            onTap: () {
                              HapticFeedback.selectionClick();
                              setState(() => _selectedPeriod = period);
                            },
                            borderRadius: BorderRadius.circular(100),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 13,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: selected
                                    ? Colors.white
                                    : Colors.white.withOpacity(0.08),
                                borderRadius: BorderRadius.circular(100),
                              ),
                              child: Text(
                                period.label,
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: selected
                                      ? AppColors.obsidian
                                      : Colors.white70,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Total Komisi Referral',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: Colors.white60,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    ProductModel.formatRupiah(totalCommission),
                    style: theme.textTheme.headlineSmall?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _DarkStat(
                          label: 'Omzet Referral',
                          value: ProductModel.formatRupiah(totalRevenue),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _DarkStat(
                          label: 'Total Closing',
                          value: '${entries.length}',
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _DarkStat(
                          label: 'User Referral',
                          value: '${_referralUsers.length}',
                        ),
                      ),
                    ],
                  ),
                ],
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

    if (_errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.cloud_off_rounded,
                size: 44,
                color: AppColors.textSecondary,
              ),
              const SizedBox(height: 12),
              Text(
                _errorMessage!,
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

    final summaries = _userSummaries;
    final transactions = _filteredTransactions;

    return RefreshIndicator(
      color: AppColors.obsidian,
      onRefresh: _loadData,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Performa User Referral',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              if (_selectedReferralUserId != null)
                TextButton(
                  onPressed: () =>
                      setState(() => _selectedReferralUserId = null),
                  child: const Text('Tampilkan Semua'),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (summaries.isEmpty)
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: AppColors.card,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.border),
              ),
              child: Text(
                'Belum ada akun dengan role Referral. Admin dapat menambahkannya di menu Kelola Pengguna.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            )
          else
            ...summaries.map((s) {
              final isSelected = _selectedReferralUserId == s.userId;
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Material(
                  color: isSelected ? AppColors.obsidian : AppColors.card,
                  borderRadius: BorderRadius.circular(16),
                  child: InkWell(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() {
                        _selectedReferralUserId =
                            isSelected ? null : s.userId;
                      });
                    },
                    borderRadius: BorderRadius.circular(16),
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color:
                              isSelected ? AppColors.obsidian : AppColors.border,
                        ),
                      ),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 20,
                            backgroundColor: isSelected
                                ? Colors.white.withOpacity(0.15)
                                : AppColors.inputFill,
                            child: Icon(
                              Icons.share_outlined,
                              size: 19,
                              color: isSelected
                                  ? Colors.white
                                  : AppColors.obsidian,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  s.fullName,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: isSelected
                                        ? Colors.white
                                        : AppColors.textPrimary,
                                  ),
                                ),
                                Text(
                                  '@${s.username} • ${s.orderCount} closing',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: isSelected
                                        ? Colors.white70
                                        : AppColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                ProductModel.formatRupiah(s.totalCommission),
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  color: isSelected
                                      ? Colors.white
                                      : AppColors.success,
                                ),
                              ),
                              Text(
                                'Omzet ${ProductModel.formatRupiah(s.totalRevenue)}',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: isSelected
                                      ? Colors.white60
                                      : AppColors.textSecondary,
                                  fontSize: 10,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }),
          const SizedBox(height: 16),
          Text(
            'Riwayat Closing Referral (${transactions.length})',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _searchController,
            onChanged: (v) => setState(() => _searchQuery = v.trim()),
            decoration: InputDecoration(
              hintText: 'Cari referral, produk, atau customer...',
              prefixIcon: const Icon(
                Icons.search_rounded,
                color: AppColors.textSecondary,
              ),
              suffixIcon: _searchQuery.isEmpty
                  ? null
                  : IconButton(
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _searchQuery = '');
                      },
                      icon: const Icon(Icons.close_rounded, size: 18),
                    ),
            ),
          ),
          const SizedBox(height: 12),
          if (transactions.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
              decoration: BoxDecoration(
                color: AppColors.card,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.border),
              ),
              child: Text(
                'Belum ada transaksi referral pada filter ini.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            )
          else
            ...transactions.map(
              (tx) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.card,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.obsidian,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              tx.createdByName ?? 'Referral',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                                fontSize: 10,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              tx.formattedDate,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ),
                          Text(
                            ProductModel.formatRupiah(tx.totalAmount),
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        tx.productName ?? 'Order Produk',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        [
                          '${tx.quantity} ${tx.unit ?? 'pcs'} × ${ProductModel.formatRupiah(tx.unitPrice)}',
                          if (tx.customerName != null) tx.customerName!,
                          if (tx.customerPhone != null) tx.customerPhone!,
                        ].join(' • '),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 10),
                      const Divider(height: 1),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF0FDF4),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              'Komisi ${ProductModel.formatPercent(tx.referralCommissionPercent)}: '
                              '${ProductModel.formatRupiah(tx.referralCommissionAmount)}',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: AppColors.success,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          const Spacer(),
                          if (tx.notes != null)
                            InkWell(
                              onTap: () => _showNotesModal(tx),
                              borderRadius: BorderRadius.circular(6),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.inputFill,
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: AppColors.border),
                                ),
                                child: const Text(
                                  'Ket',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                          if (tx.hasAttachment) ...[
                            const SizedBox(width: 6),
                            InkWell(
                              onTap: () => _openAttachment(tx.attachmentUrl!),
                              borderRadius: BorderRadius.circular(6),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.obsidian,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: const Text(
                                  'Bukti',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _DarkStat extends StatelessWidget {
  const _DarkStat({required this.label, required this.value});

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
