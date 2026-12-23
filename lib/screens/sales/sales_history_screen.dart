import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/product_model.dart';
import '../../models/sales_history_model.dart';
import '../../models/user_model.dart';
import '../../services/sales_history_service.dart';
import '../../theme/app_theme.dart';
import 'sales_entry_form_screen.dart';

class SalesHistoryScreen extends StatefulWidget {
  const SalesHistoryScreen({
    super.key,
    required this.currentUser,
    SalesHistoryService? historyService,
  }) : _historyService = historyService;

  final UserModel currentUser;
  final SalesHistoryService? _historyService;

  @override
  State<SalesHistoryScreen> createState() => _SalesHistoryScreenState();
}

class _SalesHistoryScreenState extends State<SalesHistoryScreen> {
  late final SalesHistoryService _historyService;
  final _searchController = TextEditingController();

  List<SalesHistoryModel> _entries = const [];
  HistoryEntryType? _filterType;
  String _searchQuery = '';
  bool _isLoading = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _historyService = widget._historyService ?? SalesHistoryService();
    _loadHistory();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  bool get _isReferral => widget.currentUser.role.isReferral;

  Future<void> _loadHistory() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final list = await _historyService.getHistory(
        createdByUserId: _isReferral ? widget.currentUser.id : null,
      );
      if (!mounted) return;
      setState(() => _entries = list);
    } on SalesHistoryException catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = e.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _errorMessage = 'Gagal memuat riwayat dari database.');
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  List<SalesHistoryModel> get _filteredEntries {
    return _entries.where((e) {
      if (_filterType != null && e.entryType != _filterType) return false;
      if (_searchQuery.isNotEmpty) {
        final q = _searchQuery.toLowerCase();
        return (e.productName ?? '').toLowerCase().contains(q) ||
            (e.customerName ?? '').toLowerCase().contains(q) ||
            (e.customerPhone ?? '').toLowerCase().contains(q) ||
            (e.notes ?? '').toLowerCase().contains(q);
      }
      return true;
    }).toList(growable: false);
  }

  int get _totalOrder => _entries
      .where((e) => e.entryType == HistoryEntryType.order)
      .fold(0, (sum, e) => sum + e.totalAmount);

  int get _totalCapital => _entries
      .where((e) => e.entryType == HistoryEntryType.capitalIn)
      .fold(0, (sum, e) => sum + e.totalAmount);

  int get _totalWd => _entries
      .where((e) => e.entryType == HistoryEntryType.withdrawal)
      .fold(0, (sum, e) => sum + e.totalAmount);

  int get _netBalance => _totalOrder + _totalCapital - _totalWd;

  int get _totalReferralCommission => _entries
      .where((e) => e.entryType == HistoryEntryType.order)
      .fold(0, (sum, e) => sum + e.referralCommissionAmount);

  int get _unpaidReferralCommission => _entries
      .where((e) => e.entryType == HistoryEntryType.order && !e.isReferralPaid)
      .fold(0, (sum, e) => sum + e.referralCommissionAmount);

  int get _paidReferralCommission => _entries
      .where((e) => e.entryType == HistoryEntryType.order && e.isReferralPaid)
      .fold(0, (sum, e) => sum + e.referralCommissionAmount);

  Future<void> _openForm({SalesHistoryModel? entry}) async {
    HapticFeedback.lightImpact();
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => SalesEntryFormScreen(
          currentUser: widget.currentUser,
          historyService: _historyService,
          existingEntry: entry,
        ),
      ),
    );
    if (saved == true) {
      await _loadHistory();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: AppColors.obsidian,
          content: Text(
            entry == null
                ? 'Riwayat transaksi berhasil disimpan.'
                : 'Riwayat transaksi berhasil diperbarui.',
          ),
        ),
      );
    }
  }

  void _showNotesModal(SalesHistoryModel entry) {
    HapticFeedback.selectionClick();
    final title = entry.entryType.isOrder
        ? (entry.productName ?? 'Order Produk')
        : entry.entryType.label;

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
                const SizedBox(height: 18),
                Row(
                  children: [
                    const Icon(
                      Icons.notes_rounded,
                      size: 20,
                      color: AppColors.obsidian,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Keterangan Transaksi',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  [
                    title,
                    if (entry.customerName != null) entry.customerName!,
                  ].join(' • '),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 16),
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.of(ctx).size.height * 0.45,
                  ),
                  child: SingleChildScrollView(
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.inputFill,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: SelectableText(
                        entry.notes ?? '-',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: AppColors.textPrimary,
                          height: 1.5,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                    backgroundColor: AppColors.obsidian,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text('Tutup'),
                ),
              ],
            ),
          ),
        );
      },
    );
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

  Future<void> _confirmDelete(SalesHistoryModel entry) async {
    if (_isReferral) return;
    HapticFeedback.lightImpact();
    final confirmed = await showModalBottomSheet<bool>(
      context: context,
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
                const SizedBox(height: 20),
                Text(
                  'Hapus Riwayat?',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Catatan ${entry.entryType.label} senilai ${ProductModel.formatRupiah(entry.totalAmount)} akan dihapus permanen.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 24),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.of(ctx).pop(false),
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
                      child: FilledButton(
                        onPressed: () => Navigator.of(ctx).pop(true),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(48),
                          backgroundColor: AppColors.danger,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: const Text('Hapus'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );

    if (confirmed != true) return;
    try {
      await _historyService.deleteEntry(entry.id);
      await _loadHistory();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: AppColors.obsidian,
          content: Text('Riwayat berhasil dihapus.'),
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
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final items = _filteredEntries;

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
            'Riwayat Penjualan',
            style: theme.textTheme.titleMedium?.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.2,
            ),
          ),
          actions: [
            IconButton(
              onPressed: _isLoading ? null : _loadHistory,
              tooltip: 'Muat Ulang',
              icon: const Icon(Icons.refresh_rounded),
            ),
          ],
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => _openForm(),
          backgroundColor: AppColors.obsidian,
          foregroundColor: Colors.white,
          elevation: 2,
          icon: const Icon(Icons.add_rounded),
          label: const Text(
            'Catat Riwayat',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
        body: Column(
          children: [
            Container(
              color: AppColors.obsidian,
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
              child: _isReferral
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Total Komisi Referral Anda',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: Colors.white60,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          ProductModel.formatRupiah(_totalReferralCommission),
                          style: theme.textTheme.headlineSmall?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: _MiniSummaryTile(
                                label: 'Belum Dibayar',
                                value: ProductModel.formatRupiah(
                                  _unpaidReferralCommission,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _MiniSummaryTile(
                                label: 'Sudah Dibayar',
                                value: ProductModel.formatRupiah(
                                  _paidReferralCommission,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _MiniSummaryTile(
                                label: 'Closing',
                                value: '${_entries.length}',
                              ),
                            ),
                          ],
                        ),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Saldo Bersih',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: Colors.white60,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          ProductModel.formatRupiah(_netBalance),
                          style: theme.textTheme.headlineSmall?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: _MiniSummaryTile(
                                label: 'Closing',
                                value: ProductModel.formatRupiah(_totalOrder),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _MiniSummaryTile(
                                label: 'Modal',
                                value: ProductModel.formatRupiah(_totalCapital),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _MiniSummaryTile(
                                label: 'WD',
                                value: ProductModel.formatRupiah(_totalWd),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
              child: Column(
                children: [
                  TextField(
                    controller: _searchController,
                    onChanged: (v) => setState(() => _searchQuery = v.trim()),
                    decoration: InputDecoration(
                      hintText: 'Cari produk, customer, no HP, keterangan...',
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
                  if (!_isReferral) ...[
                    const SizedBox(height: 10),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          _HistoryFilterChip(
                            label: 'Semua',
                            selected: _filterType == null,
                            onTap: () => setState(() => _filterType = null),
                          ),
                          const SizedBox(width: 8),
                          _HistoryFilterChip(
                            label: 'Order / Closing',
                            selected: _filterType == HistoryEntryType.order,
                            onTap: () => setState(
                              () => _filterType = HistoryEntryType.order,
                            ),
                          ),
                          const SizedBox(width: 8),
                          _HistoryFilterChip(
                            label: 'Tambah Modal',
                            selected: _filterType == HistoryEntryType.capitalIn,
                            onTap: () => setState(
                              () => _filterType = HistoryEntryType.capitalIn,
                            ),
                          ),
                          const SizedBox(width: 8),
                          _HistoryFilterChip(
                            label: 'WD',
                            selected:
                                _filterType == HistoryEntryType.withdrawal,
                            onTap: () => setState(
                              () => _filterType = HistoryEntryType.withdrawal,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Expanded(child: _buildBody(theme, items)),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(ThemeData theme, List<SalesHistoryModel> items) {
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
                onPressed: _loadHistory,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Coba Lagi'),
              ),
            ],
          ),
        ),
      );
    }

    if (items.isEmpty) {
      return RefreshIndicator(
        color: AppColors.obsidian,
        onRefresh: _loadHistory,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 56, 24, 96),
          children: [
            const Icon(
              Icons.receipt_long_outlined,
              size: 52,
              color: AppColors.textSecondary,
            ),
            const SizedBox(height: 14),
            Text(
              _entries.isEmpty ? 'Belum Ada Riwayat' : 'Data Tidak Ditemukan',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              _entries.isEmpty
                  ? 'Mulai catat Order/Closing, Tambah Modal, atau WD pertama Anda.'
                  : 'Coba ubah filter atau kata kunci pencarian.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      color: AppColors.obsidian,
      onRefresh: _loadHistory,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 96),
        itemCount: items.length,
        separatorBuilder: (_, __) => const SizedBox(height: 12),
        itemBuilder: (_, index) {
          final entry = items[index];
          final canEdit = !(_isReferral && entry.isReferralPaid);
          final canDelete = !_isReferral;
          return _HistoryCard(
            entry: entry,
            onEdit: canEdit ? () => _openForm(entry: entry) : null,
            onShowNotes: entry.notes != null
                ? () => _showNotesModal(entry)
                : null,
            onOpenAttachment: entry.hasAttachment
                ? () => _openAttachment(entry.attachmentUrl!)
                : null,
            onDelete: canDelete ? () => _confirmDelete(entry) : null,
          );
        },
      ),
    );
  }
}

class _MiniSummaryTile extends StatelessWidget {
  const _MiniSummaryTile({required this.label, required this.value});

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
        border: Border.all(color: Colors.white.withOpacity(0.1)),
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

class _HistoryFilterChip extends StatelessWidget {
  const _HistoryFilterChip({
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
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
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

class _HistoryCard extends StatelessWidget {
  const _HistoryCard({
    required this.entry,
    this.onEdit,
    this.onDelete,
    this.onShowNotes,
    this.onOpenAttachment,
  });

  final SalesHistoryModel entry;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;
  final VoidCallback? onShowNotes;
  final VoidCallback? onOpenAttachment;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isWd = entry.entryType.isWithdrawal;
    final amountPrefix = isWd ? '- ' : '+ ';
    final amountColor = isWd ? AppColors.danger : AppColors.success;

    final title = entry.entryType.isOrder
        ? (entry.productName ?? 'Order Produk')
        : entry.entryType.label;

    return Container(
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
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: isWd ? AppColors.dangerBg : AppColors.obsidian,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  entry.entryType.shortLabel,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: isWd ? AppColors.danger : Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 10,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  entry.formattedDate,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (onEdit != null || onDelete != null)
                PopupMenuButton<String>(
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  icon: const Icon(
                    Icons.more_vert_rounded,
                    size: 20,
                    color: AppColors.textSecondary,
                  ),
                  onSelected: (value) {
                    if (value == 'edit') {
                      onEdit?.call();
                    } else if (value == 'delete') {
                      onDelete?.call();
                    }
                  },
                  itemBuilder: (_) => [
                    if (onEdit != null)
                      const PopupMenuItem(
                        value: 'edit',
                        child: Text('Edit Riwayat'),
                      ),
                    if (onDelete != null)
                      const PopupMenuItem(
                        value: 'delete',
                        child: Text(
                          'Hapus',
                          style: TextStyle(color: AppColors.danger),
                        ),
                      ),
                  ],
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
                      title,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    if (entry.entryType.isOrder) ...[
                      const SizedBox(height: 2),
                      Text(
                        '${entry.quantity} ${entry.unit ?? 'pcs'} × ${ProductModel.formatRupiah(entry.unitPrice)}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '$amountPrefix${ProductModel.formatRupiah(entry.totalAmount)}',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: amountColor,
                ),
              ),
            ],
          ),
          if (entry.customerName != null || entry.customerPhone != null) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(
                  Icons.person_outline_rounded,
                  size: 15,
                  color: AppColors.textSecondary,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    [
                      if (entry.customerName != null) entry.customerName!,
                      if (entry.customerPhone != null) entry.customerPhone!,
                    ].join(' • '),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ],
          if (entry.isReferralEntry && entry.entryType.isOrder) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF0FDF4),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'Komisi (${ProductModel.formatPercent(entry.referralCommissionPercent)}): '
                    '${ProductModel.formatRupiah(entry.referralCommissionAmount)}',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: AppColors.success,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: entry.isReferralPaid
                        ? const Color(0xFFF0FDF4)
                        : const Color(0xFFFFFBEB),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: entry.isReferralPaid
                          ? const Color(0xFFBBF7D0)
                          : const Color(0xFFFDE68A),
                    ),
                  ),
                  child: Text(
                    entry.isReferralPaid ? 'SUDAH DIBAYAR' : 'BELUM DIBAYAR',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: entry.isReferralPaid
                          ? AppColors.success
                          : const Color(0xFFB45309),
                      fontWeight: FontWeight.w800,
                      fontSize: 10,
                    ),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 10),
          const Divider(height: 1),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Oleh ${entry.createdByName ?? 'User'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
              if (onShowNotes != null) ...[
                const SizedBox(width: 8),
                InkWell(
                  onTap: onShowNotes,
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.inputFill,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.notes_rounded,
                          size: 13,
                          color: AppColors.obsidian,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Keterangan',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: AppColors.obsidian,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              if (onOpenAttachment != null) ...[
                const SizedBox(width: 6),
                InkWell(
                  onTap: onOpenAttachment,
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.obsidian,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.attach_file_rounded,
                          size: 13,
                          color: Colors.white,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Bukti',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
