import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/analytics_model.dart';
import '../../models/product_model.dart';
import '../../models/sales_history_model.dart';
import '../../models/user_model.dart';
import '../../services/drive_upload_service.dart';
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
    required this.unpaidCommission,
    required this.paidCommission,
    required this.unpaidCount,
  });

  final int userId;
  final String fullName;
  final String username;
  final bool isActive;
  final int orderCount;
  final int totalRevenue;
  final int totalCommission;
  final int unpaidCommission;
  final int paidCommission;
  final int unpaidCount;
}

class ReferralMonitoringScreen extends StatefulWidget {
  const ReferralMonitoringScreen({
    super.key,
    required this.currentUser,
    SalesHistoryService? historyService,
    UserService? userService,
  })  : _historyService = historyService,
        _userService = userService;

  final UserModel currentUser;
  final SalesHistoryService? _historyService;
  final UserService? _userService;

  @override
  State<ReferralMonitoringScreen> createState() =>
      _ReferralMonitoringScreenState();
}

class _ReferralMonitoringScreenState extends State<ReferralMonitoringScreen> {
  late final SalesHistoryService _historyService;
  late final UserService _userService;
  final _driveUploadService = DriveUploadService();
  final _searchController = TextEditingController();

  List<UserModel> _referralUsers = const [];
  List<SalesHistoryModel> _allReferralEntries = const [];
  AnalyticsPeriod _selectedPeriod = AnalyticsPeriod.all;
  ReferralPayoutStatus? _payoutFilter;
  int? _selectedReferralUserId;
  String _searchQuery = '';

  final Set<int> _selectedEntryIds = <int>{};
  bool _isUpdatingPayout = false;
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
      final loadedEntries = results[1] as List<SalesHistoryModel>;
      final validIds = loadedEntries.map((e) => e.id).toSet();
      setState(() {
        _referralUsers = results[0] as List<UserModel>;
        _allReferralEntries = loadedEntries;
        _selectedEntryIds.removeWhere((id) => !validIds.contains(id));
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

    ReferralUserSummary buildSummary({
      required int userId,
      required String fullName,
      required String username,
      required bool isActive,
      required List<SalesHistoryModel> list,
    }) {
      var unpaidComm = 0;
      var paidComm = 0;
      var unpaidCnt = 0;
      for (final e in list) {
        if (e.isReferralPaid) {
          paidComm += e.referralCommissionAmount;
        } else {
          unpaidComm += e.referralCommissionAmount;
          unpaidCnt += 1;
        }
      }
      return ReferralUserSummary(
        userId: userId,
        fullName: fullName,
        username: username,
        isActive: isActive,
        orderCount: list.length,
        totalRevenue: list.fold(0, (s, e) => s + e.totalAmount),
        totalCommission: unpaidComm + paidComm,
        unpaidCommission: unpaidComm,
        paidCommission: paidComm,
        unpaidCount: unpaidCnt,
      );
    }

    for (final u in _referralUsers) {
      seenIds.add(u.id);
      summaries.add(
        buildSummary(
          userId: u.id,
          fullName: u.fullName,
          username: u.username,
          isActive: u.isActive,
          list: byUser[u.id] ?? const <SalesHistoryModel>[],
        ),
      );
    }

    for (final entry in byUser.entries) {
      if (seenIds.contains(entry.key)) continue;
      final list = entry.value;
      final first = list.first;
      summaries.add(
        buildSummary(
          userId: entry.key,
          fullName: first.createdByName ?? 'Referral #${entry.key}',
          username: 'user_${entry.key}',
          isActive: false,
          list: list,
        ),
      );
    }

    summaries.sort((a, b) => b.unpaidCommission.compareTo(a.unpaidCommission));
    return summaries;
  }

  List<SalesHistoryModel> get _filteredTransactions {
    return _periodEntries.where((e) {
      if (_selectedReferralUserId != null &&
          e.createdBy != _selectedReferralUserId) {
        return false;
      }
      if (_payoutFilter != null && e.referralPayoutStatus != _payoutFilter) {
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

  int get _selectedCommissionTotal {
    var total = 0;
    for (final e in _allReferralEntries) {
      if (_selectedEntryIds.contains(e.id)) {
        total += e.referralCommissionAmount;
      }
    }
    return total;
  }

  void _toggleSelection(int id) {
    HapticFeedback.selectionClick();
    setState(() {
      if (_selectedEntryIds.contains(id)) {
        _selectedEntryIds.remove(id);
      } else {
        _selectedEntryIds.add(id);
      }
    });
  }

  void _selectAllVisibleUnpaid(List<SalesHistoryModel> visible) {
    HapticFeedback.selectionClick();
    final unpaidIds =
        visible.where((e) => !e.isReferralPaid).map((e) => e.id).toSet();
    setState(() {
      if (unpaidIds.isNotEmpty &&
          unpaidIds.every(_selectedEntryIds.contains)) {
        _selectedEntryIds.removeAll(unpaidIds);
      } else {
        _selectedEntryIds.addAll(unpaidIds);
      }
    });
  }

  Future<void> _updatePayoutStatus({
    required List<int> ids,
    required ReferralPayoutStatus targetStatus,
  }) async {
    if (ids.isEmpty || _isUpdatingPayout) return;
    HapticFeedback.lightImpact();

    final selectedEntries = _allReferralEntries
        .where((e) => ids.contains(e.id))
        .toList(growable: false);
    if (selectedEntries.isEmpty) return;

    final selectedCommission = selectedEntries.fold<int>(
      0,
      (sum, e) => sum + e.referralCommissionAmount,
    );

    final modalResult = await showModalBottomSheet<_PayoutConfirmResult>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _PayoutConfirmSheet(
        entries: selectedEntries,
        totalCommission: selectedCommission,
        targetStatus: targetStatus,
        payerName: widget.currentUser.fullName,
      ),
    );

    if (modalResult == null || !modalResult.confirmed) return;

    setState(() => _isUpdatingPayout = true);
    try {
      String? attachmentUrl;
      String? attachmentName;

      if (targetStatus.isPaid && modalResult.attachmentBytes != null) {
        final uploaded = await _driveUploadService.uploadBytes(
          bytes: modalResult.attachmentBytes!,
          fileName: modalResult.attachmentName ?? 'bukti_transfer_referral.jpg',
        );
        attachmentUrl = uploaded.url;
        attachmentName = uploaded.name;
      }

      final wdId = await _historyService.updateReferralPayoutStatus(
        entries: selectedEntries,
        status: targetStatus,
        updatedByUserId: widget.currentUser.id,
        updatedByName: widget.currentUser.fullName,
        updatedByRole: widget.currentUser.role.name,
        extraNotes: modalResult.extraNotes,
        attachmentUrl: attachmentUrl,
        attachmentName: attachmentName,
      );

      _selectedEntryIds.removeAll(ids);
      await _loadData();
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: AppColors.obsidian,
          content: Text(
            targetStatus.isPaid
                ? (wdId != null
                    ? '${selectedEntries.length} closing ditandai SUDAH DIBAYAR & otomatis dicatat sebagai WD #$wdId.'
                    : '${selectedEntries.length} closing ditandai SUDAH DIBAYAR.')
                : '${selectedEntries.length} closing dikembalikan ke BELUM DIBAYAR.',
          ),
        ),
      );
    } on DriveUploadException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: AppColors.danger,
          content: Text(e.message),
        ),
      );
    } on SalesHistoryException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: AppColors.danger,
          content: Text(e.message),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isUpdatingPayout = false);
      }
    }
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
    final unpaidCommission = entries
        .where((e) => !e.isReferralPaid)
        .fold<int>(0, (s, e) => s + e.referralCommissionAmount);
    final paidCommission = entries
        .where((e) => e.isReferralPaid)
        .fold<int>(0, (s, e) => s + e.referralCommissionAmount);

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
            if (_selectedEntryIds.isNotEmpty)
              TextButton(
                onPressed: () => setState(() => _selectedEntryIds.clear()),
                child: const Text(
                  'Batal Pilih',
                  style: TextStyle(color: Colors.white70),
                ),
              ),
            IconButton(
              onPressed: _isLoading ? null : _loadData,
              tooltip: 'Muat Ulang',
              icon: const Icon(Icons.refresh_rounded),
            ),
          ],
        ),
        bottomNavigationBar: _selectedEntryIds.isEmpty
            ? null
            : _buildBatchActionBar(theme),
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
                    'Kewajiban Komisi Belum Dibayar',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: Colors.white60,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    ProductModel.formatRupiah(unpaidCommission),
                    style: theme.textTheme.headlineSmall?.copyWith(
                      color: unpaidCommission > 0
                          ? const Color(0xFFFBBF24)
                          : Colors.white,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _DarkStat(
                          label: 'Sudah Dibayar',
                          value: ProductModel.formatRupiah(paidCommission),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _DarkStat(
                          label: 'Omzet Referral',
                          value: ProductModel.formatRupiah(totalRevenue),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _DarkStat(
                          label: 'Closing',
                          value: '${entries.length}',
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

  Widget _buildBatchActionBar(ThemeData theme) {
    final ids = _selectedEntryIds.toList(growable: false);
    return Container(
      padding: EdgeInsets.fromLTRB(
        16,
        12,
        16,
        MediaQuery.of(context).padding.bottom + 12,
      ),
      decoration: const BoxDecoration(
        color: AppColors.card,
        border: Border(top: BorderSide(color: AppColors.border)),
        boxShadow: [
          BoxShadow(
            color: Color(0x14000000),
            blurRadius: 12,
            offset: Offset(0, -4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                '${ids.length} closing dipilih',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              Text(
                'Total Komisi: ${ProductModel.formatRupiah(_selectedCommissionTotal)}',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: AppColors.obsidian,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _isUpdatingPayout
                      ? null
                      : () => _updatePayoutStatus(
                            ids: ids,
                            targetStatus: ReferralPayoutStatus.unpaid,
                          ),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(44),
                    foregroundColor: AppColors.textPrimary,
                    side: const BorderSide(color: AppColors.border),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  child: const Text(
                    'Belum Dibayar',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: FilledButton.icon(
                  onPressed: _isUpdatingPayout
                      ? null
                      : () => _updatePayoutStatus(
                            ids: ids,
                            targetStatus: ReferralPayoutStatus.paid,
                          ),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(44),
                    backgroundColor: AppColors.success,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  icon: _isUpdatingPayout
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.check_circle_outline_rounded, size: 18),
                  label: const Text(
                    'Tandai Sudah Dibayar',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
          ),
        ],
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
    final visibleUnpaidCount =
        transactions.where((e) => !e.isReferralPaid).length;

    return RefreshIndicator(
      color: AppColors.obsidian,
      onRefresh: _loadData,
      child: ListView(
        padding: EdgeInsets.fromLTRB(
          20,
          16,
          20,
          _selectedEntryIds.isNotEmpty ? 28 : 32,
        ),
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
                        _selectedReferralUserId = isSelected ? null : s.userId;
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
                                  '@${s.username} • ${s.orderCount} closing (${s.unpaidCount} blm bayar)',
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
                                ProductModel.formatRupiah(s.unpaidCommission),
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  color: s.unpaidCommission > 0
                                      ? (isSelected
                                          ? const Color(0xFFFBBF24)
                                          : const Color(0xFFD97706))
                                      : (isSelected
                                          ? Colors.white
                                          : AppColors.success),
                                ),
                              ),
                              Text(
                                'Dibayar ${ProductModel.formatRupiah(s.paidCommission)}',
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
          Row(
            children: [
              Expanded(
                child: Text(
                  'Riwayat Closing Referral (${transactions.length})',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              if (visibleUnpaidCount > 0)
                TextButton(
                  onPressed: () => _selectAllVisibleUnpaid(transactions),
                  child: const Text(
                    'Pilih Blm Bayar',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _StatusFilterChip(
                  label: 'Semua',
                  selected: _payoutFilter == null,
                  onTap: () => setState(() => _payoutFilter = null),
                ),
                const SizedBox(width: 8),
                _StatusFilterChip(
                  label: 'Belum Dibayar',
                  selected: _payoutFilter == ReferralPayoutStatus.unpaid,
                  onTap: () =>
                      setState(() => _payoutFilter = ReferralPayoutStatus.unpaid),
                ),
                const SizedBox(width: 8),
                _StatusFilterChip(
                  label: 'Sudah Dibayar',
                  selected: _payoutFilter == ReferralPayoutStatus.paid,
                  onTap: () =>
                      setState(() => _payoutFilter = ReferralPayoutStatus.paid),
                ),
              ],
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
            ...transactions.map((tx) {
              final isChecked = _selectedEntryIds.contains(tx.id);
              final isPaid = tx.isReferralPaid;

              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Material(
                  color: AppColors.card,
                  borderRadius: BorderRadius.circular(16),
                  child: InkWell(
                    onTap: () => _toggleSelection(tx.id),
                    borderRadius: BorderRadius.circular(16),
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color:
                              isChecked ? AppColors.obsidian : AppColors.border,
                          width: isChecked ? 1.6 : 1,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              SizedBox(
                                width: 24,
                                height: 24,
                                child: Checkbox(
                                  value: isChecked,
                                  activeColor: AppColors.obsidian,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(5),
                                  ),
                                  onChanged: (_) => _toggleSelection(tx.id),
                                ),
                              ),
                              const SizedBox(width: 8),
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
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: isPaid
                                      ? const Color(0xFFF0FDF4)
                                      : const Color(0xFFFFFBEB),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                    color: isPaid
                                        ? const Color(0xFFBBF7D0)
                                        : const Color(0xFFFDE68A),
                                  ),
                                ),
                                child: Text(
                                  isPaid ? 'SUDAH DIBAYAR' : 'BELUM DIBAYAR',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: isPaid
                                        ? AppColors.success
                                        : const Color(0xFFB45309),
                                    fontWeight: FontWeight.w800,
                                    fontSize: 9,
                                  ),
                                ),
                              ),
                              const Spacer(),
                              Text(
                                tx.formattedDate,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: AppColors.textSecondary,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      tx.productName ?? 'Order Produk',
                                      style:
                                          theme.textTheme.titleSmall?.copyWith(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      [
                                        '${tx.quantity} ${tx.unit ?? 'pcs'} × ${ProductModel.formatRupiah(tx.unitPrice)}',
                                        if (tx.customerName != null)
                                          tx.customerName!,
                                        if (tx.customerPhone != null)
                                          tx.customerPhone!,
                                      ].join(' • '),
                                      style:
                                          theme.textTheme.bodySmall?.copyWith(
                                        color: AppColors.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                ProductModel.formatRupiah(tx.totalAmount),
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                          if (isPaid &&
                              (tx.formattedPaidAt != null ||
                                  tx.referralPaidByName != null ||
                                  tx.referralPayoutWdId != null)) ...[
                            const SizedBox(height: 6),
                            Text(
                              'Dibayar${tx.formattedPaidAt != null ? ' ${tx.formattedPaidAt}' : ''}'
                              '${tx.referralPaidByName != null ? ' oleh ${tx.referralPaidByName}' : ''}'
                              '${tx.referralPayoutWdId != null ? ' • WD #${tx.referralPayoutWdId}' : ''}',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: AppColors.success,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                          const SizedBox(height: 10),
                          const Divider(height: 1),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'Komisi (${ProductModel.formatPercent(tx.referralCommissionPercent)}): '
                                  '${ProductModel.formatRupiah(tx.referralCommissionAmount)}',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: isPaid
                                        ? AppColors.success
                                        : const Color(0xFFB45309),
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              InkWell(
                                onTap: _isUpdatingPayout
                                    ? null
                                    : () => _updatePayoutStatus(
                                          ids: [tx.id],
                                          targetStatus: isPaid
                                              ? ReferralPayoutStatus.unpaid
                                              : ReferralPayoutStatus.paid,
                                        ),
                                borderRadius: BorderRadius.circular(6),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 9,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isPaid
                                        ? AppColors.inputFill
                                        : AppColors.success,
                                    borderRadius: BorderRadius.circular(6),
                                    border: isPaid
                                        ? Border.all(color: AppColors.border)
                                        : null,
                                  ),
                                  child: Text(
                                    isPaid ? 'Batal Bayar' : 'Tandai Bayar',
                                    style: TextStyle(
                                      color: isPaid
                                          ? AppColors.textPrimary
                                          : Colors.white,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ),
                              if (tx.notes != null) ...[
                                const SizedBox(width: 6),
                                InkWell(
                                  onTap: () => _showNotesModal(tx),
                                  borderRadius: BorderRadius.circular(6),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.inputFill,
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(
                                        color: AppColors.border,
                                      ),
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
                              ],
                              if (tx.hasAttachment) ...[
                                const SizedBox(width: 6),
                                InkWell(
                                  onTap: () =>
                                      _openAttachment(tx.attachmentUrl!),
                                  borderRadius: BorderRadius.circular(6),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 5,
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
              );
            }),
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

class _StatusFilterChip extends StatelessWidget {
  const _StatusFilterChip({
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

class _PayoutConfirmResult {
  const _PayoutConfirmResult({
    required this.confirmed,
    this.extraNotes,
    this.attachmentBytes,
    this.attachmentName,
  });

  final bool confirmed;
  final String? extraNotes;
  final Uint8List? attachmentBytes;
  final String? attachmentName;
}

class _PayoutConfirmSheet extends StatefulWidget {
  const _PayoutConfirmSheet({
    required this.entries,
    required this.totalCommission,
    required this.targetStatus,
    required this.payerName,
  });

  final List<SalesHistoryModel> entries;
  final int totalCommission;
  final ReferralPayoutStatus targetStatus;
  final String payerName;

  @override
  State<_PayoutConfirmSheet> createState() => _PayoutConfirmSheetState();
}

class _PayoutConfirmSheetState extends State<_PayoutConfirmSheet> {
  final _notesController = TextEditingController();
  final _imagePicker = ImagePicker();

  Uint8List? _attachmentBytes;
  String? _attachmentName;

  @override
  void dispose() {
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final picked = await _imagePicker.pickImage(
        source: source,
        imageQuality: 85,
        maxWidth: 1920,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      if (!mounted) return;
      setState(() {
        _attachmentBytes = bytes;
        _attachmentName = picked.name;
      });
    } catch (_) {}
  }

  Future<void> _pickFile() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.any,
        withData: true,
      );
      if (result == null || result.files.isEmpty) return;
      final file = result.files.first;
      Uint8List? bytes = file.bytes;
      if (bytes == null && file.path != null) {
        bytes = await File(file.path!).readAsBytes();
      }
      if (bytes == null || !mounted) return;
      setState(() {
        _attachmentBytes = bytes;
        _attachmentName = file.name;
      });
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isMarkingPaid = widget.targetStatus.isPaid;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(24, 16, 24, bottomInset + 24),
        child: SingleChildScrollView(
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
              const SizedBox(height: 18),
              Text(
                isMarkingPaid
                    ? 'Tandai Sudah Dibayar & Catat WD'
                    : 'Kembalikan ke Belum Dibayar?',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                isMarkingPaid
                    ? '${widget.entries.length} closing referral dengan total komisi '
                        '${ProductModel.formatRupiah(widget.totalCommission)} akan ditandai SUDAH DIBAYAR '
                        'dan otomatis dicatat sebagai 1 transaksi WD / Tarik Dana kumulatif di Riwayat Penjualan.'
                    : '${widget.entries.length} closing referral akan dikembalikan statusnya menjadi BELUM DIBAYAR.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.textSecondary,
                  height: 1.45,
                ),
              ),
              if (isMarkingPaid) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.inputFill,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Rincian Closing (${widget.entries.length}):',
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 6),
                      ...widget.entries.take(5).map(
                            (e) => Padding(
                              padding: const EdgeInsets.only(bottom: 3),
                              child: Text(
                                '• #${e.id} ${e.createdByName ?? 'Referral'} — '
                                '${e.productName ?? 'Order'} '
                                '(${ProductModel.formatRupiah(e.referralCommissionAmount)})',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ),
                          ),
                      if (widget.entries.length > 5)
                        Text(
                          '... dan ${widget.entries.length - 5} closing lainnya',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: AppColors.textSecondary,
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _notesController,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Catatan Tambahan WD (Opsional)',
                    hintText: 'Misal: Transfer BCA a.n. Partner',
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'Lampiran Bukti Transfer (Opsional)',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                if (_attachmentBytes != null)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.inputFill,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.obsidian),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.attach_file_rounded,
                          size: 18,
                          color: AppColors.obsidian,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _attachmentName ?? 'bukti_transfer',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        IconButton(
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                          onPressed: () => setState(() {
                            _attachmentBytes = null;
                            _attachmentName = null;
                          }),
                          icon: const Icon(Icons.close_rounded, size: 18),
                        ),
                      ],
                    ),
                  )
                else
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => _pickImage(ImageSource.gallery),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.textPrimary,
                            side: const BorderSide(color: AppColors.border),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          icon: const Icon(
                            Icons.photo_library_outlined,
                            size: 16,
                          ),
                          label: const Text('Galeri'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => _pickImage(ImageSource.camera),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.textPrimary,
                            side: const BorderSide(color: AppColors.border),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          icon: const Icon(Icons.camera_alt_outlined, size: 16),
                          label: const Text('Kamera'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _pickFile,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.textPrimary,
                            side: const BorderSide(color: AppColors.border),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          icon: const Icon(
                            Icons.insert_drive_file_outlined,
                            size: 16,
                          ),
                          label: const Text('File'),
                        ),
                      ),
                    ],
                  ),
              ],
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(
                        const _PayoutConfirmResult(confirmed: false),
                      ),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                        foregroundColor: AppColors.textPrimary,
                        side: const BorderSide(color: AppColors.border),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text('Batal'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: FilledButton(
                      onPressed: () => Navigator.of(context).pop(
                        _PayoutConfirmResult(
                          confirmed: true,
                          extraNotes: _notesController.text,
                          attachmentBytes: _attachmentBytes,
                          attachmentName: _attachmentName,
                        ),
                      ),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                        backgroundColor: isMarkingPaid
                            ? AppColors.success
                            : AppColors.obsidian,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: Text(
                        isMarkingPaid ? 'Bayar & Catat WD' : 'Ya, Belum Bayar',
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
