import 'package:cb3/main.dart';
import 'package:cb3/models/analytics_model.dart';
import 'package:cb3/models/product_model.dart';
import 'package:cb3/models/sales_history_model.dart';
import 'package:cb3/models/user_model.dart';
import 'package:cb3/screens/admin/product_form_screen.dart';
import 'package:cb3/screens/admin/user_form_screen.dart';
import 'package:cb3/screens/analytics/product_analytics_detail_screen.dart';
import 'package:cb3/screens/change_password_screen.dart';
import 'package:cb3/screens/sales/sales_entry_form_screen.dart';
import 'package:cb3/services/analytics_service.dart';
import 'package:cb3/services/auth_service.dart';
import 'package:cb3/services/drive_upload_service.dart';
import 'package:cb3/services/product_service.dart';
import 'package:cb3/services/sales_history_service.dart';
import 'package:cb3/services/user_service.dart';
import 'package:cb3/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  group('AuthService password hashing & persistent session', () {
    test('matches seeded D1 admin (ewangga) and member password hashes', () {
      expect(
        AuthService.hashPassword('Tawayangindah07'),
        '8d4ded3f989dc3c66b705e45ef6a0f2a79a6f9b9e57de9c222cdf383c0baf7c2',
      );
      expect(
        AuthService.hashPassword('member123'),
        'f05ec444920349baa1f4b39cedf6dc0ab76e51029ccbac4290b5753c89b32c83',
      );
    });

    test('persists login session until explicit logout', () async {
      const admin = UserModel(
        id: 1,
        username: 'ewangga',
        fullName: 'Administrator CB3',
        role: UserRole.admin,
        isActive: true,
      );
      SharedPreferences.setMockInitialValues({
        'cb3_current_user': admin.toJson(),
      });

      final auth = AuthService();
      final restored = await auth.getSavedUser();
      expect(restored, isNotNull);
      expect(restored!.username, 'ewangga');
      expect(restored.role, UserRole.admin);

      await auth.logout();
      expect(await auth.getSavedUser(), isNull);
    });
  });

  group('Models', () {
    test('UserModel parses admin and member roles correctly', () {
      final admin = UserModel.fromMap({
        'id': 1,
        'username': 'admin',
        'full_name': 'Administrator CB3',
        'role': 'admin',
        'is_active': 1,
      });
      final member = UserModel.fromMap({
        'id': 2,
        'username': 'member',
        'full_name': 'Member CB3',
        'role': 'member',
        'is_active': 1,
      });
      final referral = UserModel.fromMap({
        'id': 3,
        'username': 'ref01',
        'full_name': 'Partner Referral',
        'role': 'referral',
        'is_active': 1,
      });

      expect(admin.role, UserRole.admin);
      expect(admin.role.isAdmin, isTrue);
      expect(member.role, UserRole.member);
      expect(member.role.isAdmin, isFalse);
      expect(referral.role, UserRole.referral);
      expect(referral.role.isReferral, isTrue);
    });

    test('ProductModel parses goods and service and formats Rupiah', () {
      final goods = ProductModel.fromMap({
        'id': 1,
        'sku': 'BRG-001',
        'name': 'Kaos Hitam',
        'type': 'goods',
        'category': 'Apparel',
        'price': 150000,
        'cost_price': 85000,
        'stock': 20,
        'unit': 'pcs',
        'is_active': 1,
      });
      final service = ProductModel.fromMap({
        'id': 2,
        'name': 'Jasa Desain',
        'type': 'service',
        'price': 0,
        'cost_price': 0,
        'stock': 0,
        'unit': 'jasa',
        'referral_commission_percent': 12.5,
        'is_active': 1,
      });

      expect(goods.type, ProductType.goods);
      expect(goods.type.label, 'Barang');
      expect(service.type, ProductType.service);
      expect(service.type.label, 'Layanan');
      expect(service.formattedReferralCommission, '12.5%');
      expect(service.calculateReferralCommission(200000), 25000);
      expect(ProductModel.formatRupiah(150000), 'Rp 150.000');
      expect(ProductModel.formatRupiah(1250000), 'Rp 1.250.000');
    });

    test('SalesHistoryModel parses order, capital_in, and withdrawal entries',
        () {
      final order = SalesHistoryModel.fromMap({
        'id': 1,
        'entry_type': 'order',
        'product_id': 2,
        'product_name': 'Jasa Desain',
        'product_type': 'service',
        'quantity': 1,
        'unit': 'paket',
        'unit_price': 350000,
        'total_amount': 350000,
        'customer_name': 'Budi',
        'customer_phone': '08123456789',
        'attachment_url': 'https://drive.google.com/file/d/abc/view',
        'attachment_name': 'bukti.jpg',
        'referral_commission_percent': 10,
        'referral_commission_amount': 35000,
        'referral_payout_status': 'paid',
        'referral_paid_at': '2026-12-23 15:00:00',
        'referral_paid_by_name': 'Administrator CB3',
        'created_by': 1,
        'created_by_name': 'Administrator CB3',
        'created_by_role': 'referral',
      });
      final wd = SalesHistoryModel.fromMap({
        'id': 2,
        'entry_type': 'withdrawal',
        'quantity': 1,
        'unit_price': 100000,
        'total_amount': 100000,
        'created_by': 2,
      });

      expect(order.entryType, HistoryEntryType.order);
      expect(order.entryType.isIncome, isTrue);
      expect(order.hasAttachment, isTrue);
      expect(order.isReferralEntry, isTrue);
      expect(order.isReferralPaid, isTrue);
      expect(order.referralPayoutStatus, ReferralPayoutStatus.paid);
      expect(order.referralPaidByName, 'Administrator CB3');
      expect(wd.entryType, HistoryEntryType.withdrawal);
      expect(wd.entryType.isWithdrawal, isTrue);
      expect(wd.hasAttachment, isFalse);
      expect(wd.isReferralPaid, isFalse);

      final notes = SalesHistoryService.buildReferralPayoutNotes(
        entries: [order],
        totalCommission: 35000,
        extraNotes: 'Transfer BCA',
      );
      expect(notes, contains('#1'));
      expect(notes, contains('Jasa Desain'));
      expect(notes, contains('Rp 35.000'));
      expect(notes, contains('Transfer BCA'));

      final suggestion = CustomerSuggestion.fromMap({
        'customer_name': '  Budi Santoso ',
        'customer_phone': '081234567890',
        'order_count': 3,
      });
      expect(suggestion.name, 'Budi Santoso');
      expect(suggestion.phone, '081234567890');
      expect(suggestion.orderCount, 3);
    });
  });

  group('Android UI screens', () {
    testWidgets('LoginScreen renders CB3 branding and validates empty submit',
        (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(CB3App(authService: AuthService()));
      await tester.pumpAndSettle();

      expect(find.text('CB3'), findsOneWidget);
      expect(find.text('Selamat Datang'), findsOneWidget);
      expect(find.text('Username'), findsOneWidget);
      expect(find.text('Password'), findsOneWidget);

      final loginButton = find.widgetWithText(FilledButton, 'Masuk');
      await tester.ensureVisible(loginButton);
      await tester.tap(loginButton);
      await tester.pump();

      expect(find.text('Username wajib diisi'), findsOneWidget);
      expect(find.text('Password wajib diisi'), findsOneWidget);
    });

    testWidgets('HomeScreen shows ADMIN badge and Master Produk module',
        (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const adminUser = UserModel(
        id: 1,
        username: 'admin',
        fullName: 'Administrator CB3',
        role: UserRole.admin,
        isActive: true,
      );

      await tester.pumpWidget(
        CB3App(authService: AuthService(), initialUser: adminUser),
      );
      await tester.pumpAndSettle();

      expect(find.text('Administrator CB3'), findsOneWidget);
      expect(find.text('ADMIN'), findsOneWidget);
      expect(find.text('Master Produk'), findsOneWidget);
      expect(find.text('Riwayat Penjualan'), findsOneWidget);
      expect(find.text('Monitoring Referral'), findsOneWidget);
    });

    testWidgets('HomeScreen for Referral user shows ONLY Riwayat Penjualan',
        (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const refUser = UserModel(
        id: 3,
        username: 'ref01',
        fullName: 'Partner Referral',
        role: UserRole.referral,
        isActive: true,
      );

      await tester.pumpWidget(
        CB3App(authService: AuthService(), initialUser: refUser),
      );
      await tester.pumpAndSettle();

      expect(find.text('Partner Referral'), findsOneWidget);
      expect(find.text('REFERRAL'), findsOneWidget);
      expect(find.text('Riwayat Penjualan'), findsOneWidget);
      expect(find.text('Master Produk'), findsNothing);
      expect(find.text('Monitoring Referral'), findsNothing);
      expect(find.text('Laporan & Analitik'), findsNothing);
      expect(find.text('Kelola Pengguna'), findsNothing);
    });

    testWidgets(
        'ProductFormScreen switches between Barang (with Stok) and Layanan (without Stok)',
        (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const adminUser = UserModel(
        id: 1,
        username: 'admin',
        fullName: 'Administrator CB3',
        role: UserRole.admin,
        isActive: true,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: ProductFormScreen(
            currentUser: adminUser,
            productService: ProductService(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Nama Barang *'), findsOneWidget);
      expect(find.text('Harga Jual (Rp) *'), findsOneWidget);
      expect(find.text('Stok'), findsOneWidget);
      expect(find.text('Satuan'), findsOneWidget);

      await tester.tap(find.text('Layanan'));
      await tester.pumpAndSettle();

      expect(find.text('Nama Layanan *'), findsOneWidget);
      expect(find.text('Harga Jual (Rp) *'), findsNothing);
      expect(find.text('Stok'), findsNothing);
      expect(find.text('Satuan'), findsNothing);
    });

    testWidgets(
        'SalesEntryFormScreen switches between Order, Tambah Modal, and WD',
        (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const memberUser = UserModel(
        id: 2,
        username: 'member',
        fullName: 'Member CB3',
        role: UserRole.member,
        isActive: true,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: SalesEntryFormScreen(
            currentUser: memberUser,
            driveUploadService: DriveUploadService(uploadUrl: ''),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Master Barang / Layanan'), findsOneWidget);
      expect(find.text('Nama Customer *'), findsOneWidget);

      await tester.tap(find.text('Tambah\nModal'));
      await tester.pumpAndSettle();
      expect(find.text('Nominal Modal (Rp) *'), findsOneWidget);

      await tester.tap(find.text('WD /\nTarik Dana'));
      await tester.pumpAndSettle();
      expect(find.text('Nominal WD (Rp) *'), findsOneWidget);
    });

    testWidgets(
        'SalesEntryFormScreen edit mode pre-fills fields and existing attachment',
        (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const adminUser = UserModel(
        id: 1,
        username: 'admin',
        fullName: 'Administrator CB3',
        role: UserRole.admin,
        isActive: true,
      );

      const existing = SalesHistoryModel(
        id: 10,
        entryType: HistoryEntryType.order,
        productId: 2,
        productName: 'Jasa Desain',
        productType: ProductType.service,
        quantity: 1,
        unit: 'paket',
        unitPrice: 250000,
        totalAmount: 250000,
        customerName: 'Budi Santoso',
        customerPhone: '081234567890',
        notes: 'Lunas via transfer',
        attachmentUrl: 'https://drive.google.com/file/d/abc/view',
        attachmentName: 'bukti_budi.jpg',
        createdBy: 1,
        createdByName: 'Administrator CB3',
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: SalesEntryFormScreen(
            currentUser: adminUser,
            existingEntry: existing,
            driveUploadService: DriveUploadService(uploadUrl: 'https://example.com'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Edit Riwayat'), findsOneWidget);
      expect(find.text('Tanggal Transaksi'), findsOneWidget);
      expect(find.text('Auto-Fill Customer • Jasa Desain'), findsOneWidget);
      expect(find.text('Budi Santoso'), findsOneWidget);
      expect(find.text('Simpan Perubahan'), findsOneWidget);

      await tester.drag(find.byType(ListView), const Offset(0, -750));
      await tester.pumpAndSettle();
      expect(find.text('bukti_budi.jpg'), findsOneWidget);
    });

    test('AnalyticsService computes overall & per-product metrics accurately',
        () {
      final catalog = [
        const ProductModel(
          id: 1,
          name: 'Kaos CB3',
          type: ProductType.goods,
          price: 100000,
          costPrice: 60000,
          stock: 15,
          unit: 'pcs',
          isActive: true,
        ),
        const ProductModel(
          id: 2,
          name: 'Jasa Desain',
          type: ProductType.service,
          price: 0,
          costPrice: 0,
          stock: 0,
          unit: 'jasa',
          isActive: true,
        ),
      ];

      final entries = [
        const SalesHistoryModel(
          id: 1,
          entryType: HistoryEntryType.order,
          productId: 1,
          productName: 'Kaos CB3',
          productType: ProductType.goods,
          quantity: 2,
          unit: 'pcs',
          unitPrice: 100000,
          totalAmount: 200000,
          customerName: 'Andi',
          createdBy: 1,
          transactionDate: '2026-11-29 03:00:00',
        ),
        const SalesHistoryModel(
          id: 2,
          entryType: HistoryEntryType.order,
          productId: 2,
          productName: 'Jasa Desain',
          productType: ProductType.service,
          quantity: 1,
          unit: 'paket',
          unitPrice: 300000,
          totalAmount: 300000,
          customerName: 'Budi',
          createdBy: 2,
          transactionDate: '2026-11-29 04:00:00',
        ),
        const SalesHistoryModel(
          id: 3,
          entryType: HistoryEntryType.capitalIn,
          quantity: 1,
          unitPrice: 500000,
          totalAmount: 500000,
          createdBy: 1,
          transactionDate: '2026-11-29 02:00:00',
        ),
        const SalesHistoryModel(
          id: 4,
          entryType: HistoryEntryType.withdrawal,
          quantity: 1,
          unitPrice: 150000,
          totalAmount: 150000,
          createdBy: 1,
          transactionDate: '2026-11-29 04:30:00',
        ),
      ];

      final summary = AnalyticsService.computeSummary(
        entries: entries,
        catalogProducts: catalog,
        period: AnalyticsPeriod.all,
        now: DateTime(2026, 11, 29, 12, 0),
      );

      expect(summary.totalOrderRevenue, 500000);
      expect(summary.totalOrderCount, 2);
      expect(summary.totalCapitalIn, 500000);
      expect(summary.totalWithdrawal, 150000);
      expect(summary.netCashflow, 850000);
      expect(summary.products.length, 2);
      // Sorted by revenue desc -> Jasa Desain (300k) first, Kaos CB3 (200k) second
      expect(summary.products.first.productName, 'Jasa Desain');
      expect(summary.products.first.revenueSharePercent, closeTo(60.0, 0.1));
      expect(summary.products.last.estimatedProfit, 80000); // 200k - (60k * 2)
    });

    testWidgets(
        'ProductAnalyticsDetailScreen renders product KPIs and top customer',
        (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const detail = ProductAnalytics(
        key: 'id:2',
        productId: 2,
        productName: 'Jasa Desain',
        productType: ProductType.service,
        orderCount: 2,
        totalQuantity: 2,
        unit: 'paket',
        totalRevenue: 600000,
        averageUnitPrice: 300000,
        minUnitPrice: 250000,
        maxUnitPrice: 350000,
        revenueSharePercent: 60.0,
        uniqueCustomerCount: 1,
        topCustomers: [
          CustomerSpend(
            name: 'Budi Santoso',
            phone: '081234567890',
            orderCount: 2,
            totalAmount: 600000,
          ),
        ],
        transactions: [
          SalesHistoryModel(
            id: 1,
            entryType: HistoryEntryType.order,
            productId: 2,
            productName: 'Jasa Desain',
            productType: ProductType.service,
            quantity: 1,
            unit: 'paket',
            unitPrice: 350000,
            totalAmount: 350000,
            customerName: 'Budi Santoso',
            createdBy: 1,
            createdByName: 'Administrator CB3',
          ),
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: const ProductAnalyticsDetailScreen(
            analytics: detail,
            period: AnalyticsPeriod.last30Days,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Jasa Desain'), findsOneWidget);
      expect(find.text('60.0% Omzet'), findsOneWidget);
      expect(find.text('Top Customer'), findsOneWidget);
      expect(find.text('Budi Santoso'), findsWidgets);
    });

    testWidgets('UserFormScreen renders Admin/Member selector and validates',
        (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const adminUser = UserModel(
        id: 1,
        username: 'ewangga',
        fullName: 'Administrator CB3',
        role: UserRole.admin,
        isActive: true,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: UserFormScreen(
            currentUser: adminUser,
            userService: UserService(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Tambah Pengguna'), findsWidgets);
      expect(find.text('Admin'), findsOneWidget);
      expect(find.text('Member'), findsOneWidget);

      await tester.tap(find.widgetWithText(FilledButton, 'Tambah Pengguna'));
      await tester.pump();

      expect(find.text('Nama lengkap wajib diisi'), findsOneWidget);
      expect(find.text('Username wajib diisi'), findsOneWidget);
      expect(find.text('Password wajib diisi'), findsOneWidget);
    });

    testWidgets('ChangePasswordScreen validates mismatched confirmation',
        (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const memberUser = UserModel(
        id: 2,
        username: 'member',
        fullName: 'Member CB3',
        role: UserRole.member,
        isActive: true,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: ChangePasswordScreen(
            user: memberUser,
            authService: AuthService(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'member123');
      await tester.enterText(fields.at(1), 'baru1234');
      await tester.enterText(fields.at(2), 'beda1234');

      await tester.tap(
        find.widgetWithText(FilledButton, 'Simpan Password Baru'),
      );
      await tester.pump();

      expect(find.text('Konfirmasi password tidak cocok'), findsOneWidget);
    });
  });
}
