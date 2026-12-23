import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/user_model.dart';
import '../services/auth_service.dart';
import '../theme/app_theme.dart';
import 'admin/product_master_screen.dart';
import 'admin/user_management_screen.dart';
import 'analytics/analytics_screen.dart';
import 'change_password_screen.dart';
import 'login_screen.dart';
import 'referral/referral_monitoring_screen.dart';
import 'sales/sales_entry_form_screen.dart';
import 'sales/sales_history_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
    required this.user,
    required this.authService,
  });

  final UserModel user;
  final AuthService authService;

  Future<void> _openChangePassword(BuildContext context) async {
    HapticFeedback.lightImpact();
    final updated = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => ChangePasswordScreen(
          user: user,
          authService: authService,
        ),
      ),
    );
    if (updated == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: AppColors.obsidian,
          content: Text('Password Anda berhasil diperbarui.'),
        ),
      );
    }
  }

  Future<void> _confirmLogout(BuildContext context) async {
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
                  'Keluar dari CB3?',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Sesi Anda sebagai ${user.fullName} (${user.role.label}) akan diakhiri di perangkat ini.',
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
                          backgroundColor: AppColors.obsidian,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: const Text('Keluar'),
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
    await authService.logout();
    if (!context.mounted) return;

    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 300),
        pageBuilder: (_, __, ___) => LoginScreen(authService: authService),
        transitionsBuilder: (_, animation, __, child) {
          return FadeTransition(opacity: animation, child: child);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isAdmin = user.role.isAdmin;
    final isReferral = user.role.isReferral;
    final topPadding = MediaQuery.of(context).padding.top;

    final modules = isAdmin
        ? [
            _ModuleItem(
              icon: Icons.inventory_2_outlined,
              title: 'Master Produk',
              subtitle: 'Kelola produk barang, layanan & komisi referral',
              onTap: () {
                HapticFeedback.lightImpact();
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => ProductMasterScreen(currentUser: user),
                  ),
                );
              },
            ),
            _ModuleItem(
              icon: Icons.receipt_long_outlined,
              title: 'Riwayat Penjualan',
              subtitle: 'Catat & pantau closing, modal, dan WD',
              onTap: () {
                HapticFeedback.lightImpact();
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => SalesHistoryScreen(currentUser: user),
                  ),
                );
              },
            ),
            _ModuleItem(
              icon: Icons.share_outlined,
              title: 'Monitoring Referral',
              subtitle: 'Pantau performa closing & komisi user referral',
              onTap: () {
                HapticFeedback.lightImpact();
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => ReferralMonitoringScreen(currentUser: user),
                  ),
                );
              },
            ),
            _ModuleItem(
              icon: Icons.bar_chart_rounded,
              title: 'Laporan & Analitik',
              subtitle: 'Ringkasan omzet, tren, & analitik per produk',
              onTap: () {
                HapticFeedback.lightImpact();
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const AnalyticsScreen(),
                  ),
                );
              },
            ),
            _ModuleItem(
              icon: Icons.manage_accounts_outlined,
              title: 'Kelola Pengguna',
              subtitle: 'Atur akun Admin, Member & Referral CB3',
              onTap: () {
                HapticFeedback.lightImpact();
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => UserManagementScreen(currentUser: user),
                  ),
                );
              },
            ),
          ]
        : isReferral
            ? [
                _ModuleItem(
                  icon: Icons.receipt_long_outlined,
                  title: 'Riwayat Penjualan',
                  subtitle: 'Catat & pantau riwayat closing dan komisi Anda',
                  onTap: () {
                    HapticFeedback.lightImpact();
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => SalesHistoryScreen(currentUser: user),
                      ),
                    );
                  },
                ),
              ]
            : [
                _ModuleItem(
                  icon: Icons.point_of_sale_outlined,
                  title: 'Catat Riwayat',
                  subtitle: 'Input order/closing, tambah modal, atau WD',
                  onTap: () {
                    HapticFeedback.lightImpact();
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => SalesEntryFormScreen(currentUser: user),
                      ),
                    );
                  },
                ),
                _ModuleItem(
                  icon: Icons.history_rounded,
                  title: 'Riwayat Penjualan',
                  subtitle: 'Lihat & kelola seluruh histori transaksi',
                  onTap: () {
                    HapticFeedback.lightImpact();
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => SalesHistoryScreen(currentUser: user),
                      ),
                    );
                  },
                ),
                _ModuleItem(
                  icon: Icons.share_outlined,
                  title: 'Monitoring Referral',
                  subtitle: 'Pantau performa closing & komisi user referral',
                  onTap: () {
                    HapticFeedback.lightImpact();
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => ReferralMonitoringScreen(currentUser: user),
                      ),
                    );
                  },
                ),
                _ModuleItem(
                  icon: Icons.bar_chart_rounded,
                  title: 'Laporan & Analitik',
                  subtitle: 'Ringkasan omzet, tren, & analitik per produk',
                  onTap: () {
                    HapticFeedback.lightImpact();
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const AnalyticsScreen(),
                      ),
                    );
                  },
                ),
              ];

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
        body: Column(
          children: [
            Container(
              padding: EdgeInsets.fromLTRB(20, topPadding + 16, 20, 24),
              decoration: const BoxDecoration(
                color: AppColors.obsidian,
                borderRadius: BorderRadius.vertical(
                  bottom: Radius.circular(28),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      ClipOval(
                        child: Image.asset(
                          'assets/images/logo_icon.png',
                          width: 34,
                          height: 34,
                          fit: BoxFit.cover,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        'CB3',
                        style: theme.textTheme.titleLarge?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 3,
                        ),
                      ),
                      const Spacer(),
                      IconButton(
                        onPressed: () => _openChangePassword(context),
                        tooltip: 'Ubah Password',
                        style: IconButton.styleFrom(
                          backgroundColor: Colors.white.withOpacity(0.08),
                          foregroundColor: Colors.white,
                        ),
                        icon: const Icon(Icons.lock_reset_rounded, size: 20),
                      ),
                      const SizedBox(width: 8),
                      IconButton(
                        onPressed: () => _confirmLogout(context),
                        tooltip: 'Keluar',
                        style: IconButton.styleFrom(
                          backgroundColor: Colors.white.withOpacity(0.08),
                          foregroundColor: Colors.white,
                        ),
                        icon: const Icon(Icons.logout_rounded, size: 20),
                      ),
                    ],
                  ),
                  const SizedBox(height: 22),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Selamat datang,',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: Colors.white60,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              user.fullName,
                              style: theme.textTheme.titleLarge?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '@${user.username}',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: Colors.white54,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: isAdmin
                              ? Colors.white
                              : Colors.white.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(100),
                          border: Border.all(
                            color: isAdmin
                                ? Colors.white
                                : Colors.white.withOpacity(0.25),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              isAdmin
                                  ? Icons.verified_rounded
                                  : Icons.person_rounded,
                              size: 14,
                              color: isAdmin
                                  ? AppColors.obsidian
                                  : Colors.white,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              user.role.label.toUpperCase(),
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: isAdmin
                                    ? AppColors.obsidian
                                    : Colors.white,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.card,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 9,
                          height: 9,
                          decoration: const BoxDecoration(
                            color: AppColors.success,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Terhubung ke MySQL / MariaDB (cb3)',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: AppColors.textPrimary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Text(
                          'AKTIF',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: AppColors.success,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.8,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),
                  Text(
                    'Menu Utama',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    isAdmin
                        ? 'Akses penuh administrator untuk mengelola sistem CB3.'
                        : (isReferral
                            ? 'Akses referral untuk mencatat dan memantau riwayat penjualan Anda sendiri.'
                            : 'Akses member untuk mencatat dan memantau penjualan.'),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 14),
                  ...modules.map(
                    (item) => Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Material(
                        color: AppColors.card,
                        borderRadius: BorderRadius.circular(16),
                        child: InkWell(
                          onTap: item.onTap,
                          borderRadius: BorderRadius.circular(16),
                          child: Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: item.onTap != null
                                    ? AppColors.obsidian.withOpacity(0.18)
                                    : AppColors.border,
                              ),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 44,
                                  height: 44,
                                  decoration: BoxDecoration(
                                    color: item.onTap != null
                                        ? AppColors.obsidian
                                        : AppColors.inputFill,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Icon(
                                    item.icon,
                                    color: item.onTap != null
                                        ? Colors.white
                                        : AppColors.obsidian,
                                    size: 22,
                                  ),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        item.title,
                                        style: theme.textTheme.titleSmall
                                            ?.copyWith(
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.textPrimary,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        item.subtitle,
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                          color: AppColors.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (item.onTap != null)
                                  const Icon(
                                    Icons.chevron_right_rounded,
                                    color: AppColors.obsidian,
                                  )
                                else
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.inputFill,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      'Segera',
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(
                                        color: AppColors.textSecondary,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ModuleItem {
  const _ModuleItem({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;
}
