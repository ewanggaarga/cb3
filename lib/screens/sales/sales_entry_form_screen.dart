import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../models/product_model.dart';
import '../../models/sales_history_model.dart';
import '../../models/user_model.dart';
import '../../services/drive_upload_service.dart';
import '../../services/product_service.dart';
import '../../services/sales_history_service.dart';
import '../../theme/app_theme.dart';

class _PickedAttachment {
  const _PickedAttachment({
    required this.name,
    required this.bytes,
  });

  final String name;
  final Uint8List bytes;

  int get size => bytes.lengthInBytes;
}

class SalesEntryFormScreen extends StatefulWidget {
  const SalesEntryFormScreen({
    super.key,
    required this.currentUser,
    SalesHistoryService? historyService,
    ProductService? productService,
    DriveUploadService? driveUploadService,
    this.initialEntryType = HistoryEntryType.order,
    this.existingEntry,
  })  : _historyService = historyService,
        _productService = productService,
        _driveUploadService = driveUploadService;

  final UserModel currentUser;
  final SalesHistoryService? _historyService;
  final ProductService? _productService;
  final DriveUploadService? _driveUploadService;
  final HistoryEntryType initialEntryType;
  final SalesHistoryModel? existingEntry;

  bool get isEditing => existingEntry != null;

  @override
  State<SalesEntryFormScreen> createState() => _SalesEntryFormScreenState();
}

class _SalesEntryFormScreenState extends State<SalesEntryFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _imagePicker = ImagePicker();

  late final SalesHistoryService _historyService;
  late final ProductService _productService;
  late final DriveUploadService _driveUploadService;

  late HistoryEntryType _entryType;
  late DateTime _selectedDate;
  List<ProductModel> _products = const [];
  bool _loadingProducts = true;
  ProductModel? _selectedProduct;

  List<CustomerSuggestion> _customerSuggestions = const [];
  bool _loadingCustomers = false;
  CustomerSuggestion? _selectedCustomerSuggestion;

  late final TextEditingController _quantityController;
  late final TextEditingController _unitController;
  late final TextEditingController _unitPriceController;
  late final TextEditingController _amountController;
  late final TextEditingController _customerNameController;
  late final TextEditingController _customerPhoneController;
  late final TextEditingController _notesController;

  // Lampiran baru yang dipilih dari HP
  _PickedAttachment? _pickedAttachment;
  // Lampiran lama dari Google Drive (saat mode edit)
  String? _existingAttachmentUrl;
  String? _existingAttachmentName;

  bool _isSaving = false;
  String? _statusMessage;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _historyService = widget._historyService ?? SalesHistoryService();
    _productService = widget._productService ?? ProductService();
    _driveUploadService = widget._driveUploadService ?? DriveUploadService();

    final existing = widget.existingEntry;
    _entryType = widget.currentUser.role.isReferral
        ? HistoryEntryType.order
        : (existing?.entryType ?? widget.initialEntryType);
    _selectedDate = SalesHistoryModel.parseDate(
          existing?.transactionDate ?? existing?.createdAt,
        ) ??
        DateTime.now();

    _quantityController = TextEditingController(
      text: existing != null ? existing.quantity.toString() : '1',
    );
    _unitController = TextEditingController(text: existing?.unit ?? '');
    _unitPriceController = TextEditingController(
      text: existing != null && existing.entryType.isOrder
          ? existing.unitPrice.toString()
          : '',
    );
    _amountController = TextEditingController(
      text: existing != null && !existing.entryType.isOrder
          ? existing.totalAmount.toString()
          : '',
    );
    _customerNameController = TextEditingController(
      text: existing?.customerName ?? '',
    );
    _customerPhoneController = TextEditingController(
      text: existing?.customerPhone ?? '',
    );
    _notesController = TextEditingController(text: existing?.notes ?? '');

    _existingAttachmentUrl = existing?.attachmentUrl;
    _existingAttachmentName = existing?.attachmentName;

    if (existing != null && existing.entryType.isOrder && existing.productName != null) {
      _selectedProduct = ProductModel(
        id: existing.productId ?? 0,
        name: existing.productName!,
        type: existing.productType ?? ProductType.goods,
        price: existing.unitPrice,
        costPrice: 0,
        stock: 0,
        unit: existing.unit ?? 'pcs',
        isActive: true,
      );
    }

    _loadProducts();
  }

  @override
  void dispose() {
    _quantityController.dispose();
    _unitController.dispose();
    _unitPriceController.dispose();
    _amountController.dispose();
    _customerNameController.dispose();
    _customerPhoneController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _loadProducts() async {
    try {
      final all = await _productService.getProducts();
      if (!mounted) return;
      final active = all.where((p) => p.isActive).toList(growable: false);
      ProductModel? matched = _selectedProduct;
      if (widget.existingEntry?.productId != null) {
        for (final p in all) {
          if (p.id == widget.existingEntry!.productId) {
            matched = p;
            break;
          }
        }
      }
      setState(() {
        _products = active;
        _selectedProduct = matched;
      });
      if (matched != null) {
        await _loadCustomerSuggestions(matched);
      }
    } catch (_) {
      // Tetap bisa buka form meski gagal memuat daftar produk
    } finally {
      if (mounted) {
        setState(() => _loadingProducts = false);
      }
    }
  }

  Future<void> _loadCustomerSuggestions(ProductModel product) async {
    setState(() {
      _loadingCustomers = true;
      _customerSuggestions = const [];
    });
    try {
      final suggestions =
          await _historyService.getCustomerSuggestionsByProduct(
        productId: product.id,
        productName: product.name,
        createdByUserId:
            widget.currentUser.role.isReferral ? widget.currentUser.id : null,
      );
      if (!mounted) return;
      if (_selectedProduct?.id == product.id &&
          _selectedProduct?.name == product.name) {
        setState(() {
          _customerSuggestions = suggestions;
        });
      }
    } catch (_) {
      // Abaikan jika gagal memuat saran customer, user tetap bisa input manual
    } finally {
      if (mounted) {
        setState(() => _loadingCustomers = false);
      }
    }
  }

  void _applyCustomerSuggestion(CustomerSuggestion customer) {
    HapticFeedback.selectionClick();
    setState(() {
      _selectedCustomerSuggestion = customer;
      _customerNameController.text = customer.name;
      _customerPhoneController.text = customer.phone ?? '';
    });
  }

  void _switchToNewCustomer() {
    HapticFeedback.selectionClick();
    setState(() {
      _selectedCustomerSuggestion = null;
      _customerNameController.clear();
      _customerPhoneController.clear();
    });
  }

  Future<void> _openCustomerPicker() async {
    if (_selectedProduct == null) return;
    HapticFeedback.selectionClick();
    final result = await showModalBottomSheet<_CustomerPickerResult>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _CustomerPickerSheet(
        productName: _selectedProduct!.name,
        customers: _customerSuggestions,
      ),
    );
    if (result == null || !mounted) return;
    if (result.isNewCustomer) {
      _switchToNewCustomer();
    } else if (result.customer != null) {
      _applyCustomerSuggestion(result.customer!);
    }
  }

  List<CustomerSuggestion> get _inlineCustomerMatches {
    if (_customerSuggestions.isEmpty) return const [];
    final nameQuery = _customerNameController.text.trim().toLowerCase();
    final phoneQuery = _customerPhoneController.text.trim().toLowerCase();
    if (nameQuery.isEmpty && phoneQuery.isEmpty) return const [];

    return _customerSuggestions.where((c) {
      final exactSame = c.name.toLowerCase() == nameQuery &&
          (c.phone ?? '').toLowerCase() == phoneQuery;
      if (exactSame) return false;
      final matchName =
          nameQuery.isNotEmpty && c.name.toLowerCase().contains(nameQuery);
      final matchPhone = phoneQuery.isNotEmpty &&
          (c.phone ?? '').toLowerCase().contains(phoneQuery);
      return matchName || matchPhone;
    }).take(3).toList(growable: false);
  }

  int get _computedOrderTotal {
    final qty = int.tryParse(_quantityController.text.trim()) ?? 0;
    final price = int.tryParse(_unitPriceController.text.trim()) ?? 0;
    return qty * price;
  }

  void _onSelectProduct(ProductModel product) {
    setState(() {
      _selectedProduct = product;
      _selectedCustomerSuggestion = null;
      _quantityController.text = '1';
      if (product.type.isGoods) {
        _unitPriceController.text = product.price.toString();
        _unitController.text = product.unit;
      } else {
        _unitPriceController.clear();
        _unitController.text = product.unit;
      }
    });
    _loadCustomerSuggestions(product);
  }

  Future<void> _openProductPicker() async {
    HapticFeedback.selectionClick();
    final selected = await showModalBottomSheet<ProductModel>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _ProductPickerSheet(products: _products),
    );
    if (selected != null) {
      _onSelectProduct(selected);
    }
  }

  Future<void> _showAttachmentSourceSheet() async {
    HapticFeedback.selectionClick();
    final source = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        final theme = Theme.of(ctx);
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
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
                  'Pilih Sumber Lampiran',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 12),
                ListTile(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  leading: const CircleAvatar(
                    backgroundColor: AppColors.inputFill,
                    child: Icon(
                      Icons.photo_library_outlined,
                      color: AppColors.obsidian,
                    ),
                  ),
                  title: const Text(
                    'Galeri Foto',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: const Text('Pilih screenshot / foto bukti transfer'),
                  onTap: () => Navigator.of(ctx).pop('gallery'),
                ),
                ListTile(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  leading: const CircleAvatar(
                    backgroundColor: AppColors.inputFill,
                    child: Icon(
                      Icons.camera_alt_outlined,
                      color: AppColors.obsidian,
                    ),
                  ),
                  title: const Text(
                    'Ambil Foto (Kamera)',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: const Text('Foto struk atau bukti bayar langsung'),
                  onTap: () => Navigator.of(ctx).pop('camera'),
                ),
                ListTile(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  leading: const CircleAvatar(
                    backgroundColor: AppColors.inputFill,
                    child: Icon(
                      Icons.insert_drive_file_outlined,
                      color: AppColors.obsidian,
                    ),
                  ),
                  title: const Text(
                    'Pilih File / PDF',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: const Text('Pilih dokumen PDF atau gambar dari HP'),
                  onTap: () => Navigator.of(ctx).pop('file'),
                ),
              ],
            ),
          ),
        );
      },
    );

    if (source == null || !mounted) return;
    if (source == 'gallery') {
      await _pickFromImageSource(ImageSource.gallery);
    } else if (source == 'camera') {
      await _pickFromImageSource(ImageSource.camera);
    } else if (source == 'file') {
      await _pickFromFileManager();
    }
  }

  Future<void> _pickFromImageSource(ImageSource source) async {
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
        _pickedAttachment = _PickedAttachment(name: picked.name, bytes: bytes);
        _errorMessage = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Gagal mengambil gambar: $e';
      });
    }
  }

  Future<void> _pickFromFileManager() async {
    try {
      // Gunakan FileType.any agar tidak terkena bug filter MIME di beberapa HP Android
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
      if (bytes == null) {
        throw Exception('File tidak dapat dibaca.');
      }

      if (!mounted) return;
      setState(() {
        _pickedAttachment = _PickedAttachment(name: file.name, bytes: bytes!);
        _errorMessage = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Gagal memilih file: $e';
      });
    }
  }

  Future<void> _pickDate() async {
    HapticFeedback.selectionClick();
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2020, 1, 1),
      lastDate: DateTime(2100, 12, 31),
      helpText: 'Pilih Tanggal Transaksi',
      cancelText: 'Batal',
      confirmText: 'Pilih',
      builder: (ctx, child) {
        return Theme(
          data: Theme.of(ctx).copyWith(
            colorScheme: const ColorScheme.light(
              primary: AppColors.obsidian,
              onPrimary: Colors.white,
              surface: AppColors.card,
              onSurface: AppColors.textPrimary,
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked == null || !mounted) return;
    setState(() {
      _selectedDate = DateTime(
        picked.year,
        picked.month,
        picked.day,
        _selectedDate.hour,
        _selectedDate.minute,
        _selectedDate.second,
      );
    });
  }

  Future<void> _handleSubmit() async {
    HapticFeedback.lightImpact();
    FocusScope.of(context).unfocus();

    if (!_formKey.currentState!.validate()) {
      return;
    }

    if (_entryType.isOrder && _selectedProduct == null) {
      setState(() {
        _errorMessage = 'Pilih Master Barang atau Layanan terlebih dahulu.';
      });
      return;
    }

    setState(() {
      _isSaving = true;
      _errorMessage = null;
      _statusMessage = null;
    });

    try {
      String? attachmentUrl = _existingAttachmentUrl;
      String? attachmentName = _existingAttachmentName;

      if (_pickedAttachment != null) {
        setState(() => _statusMessage = 'Mengunggah lampiran ke Google Drive...');
        final uploaded = await _driveUploadService.uploadBytes(
          bytes: _pickedAttachment!.bytes,
          fileName: _pickedAttachment!.name,
        );
        attachmentUrl = uploaded.url;
        attachmentName = uploaded.name;
      }

      setState(() => _statusMessage = 'Menyimpan riwayat ke database...');

      final isOrder = _entryType.isOrder;
      final qty = isOrder
          ? (int.tryParse(_quantityController.text.trim()) ?? 1)
          : 1;
      final unitPrice = isOrder
          ? (int.tryParse(_unitPriceController.text.trim()) ?? 0)
          : (int.tryParse(_amountController.text.trim()) ?? 0);
      final totalAmount = isOrder ? qty * unitPrice : unitPrice;
      final isReferralOrder = isOrder &&
          (widget.isEditing
              ? widget.existingEntry!.isReferralEntry
              : widget.currentUser.role.isReferral);
      final commissionPct = isReferralOrder
          ? (_selectedProduct?.referralCommissionPercent ?? 0.0)
          : 0.0;
      final commissionAmt = isReferralOrder
          ? ((totalAmount * commissionPct) / 100).round()
          : 0;

      if (widget.isEditing) {
        await _historyService.updateEntry(
          previous: widget.existingEntry!,
          entryType: _entryType,
          product: isOrder ? _selectedProduct : null,
          quantity: qty,
          unit: isOrder ? _unitController.text : null,
          unitPrice: unitPrice,
          totalAmount: totalAmount,
          customerName: _customerNameController.text,
          customerPhone: _customerPhoneController.text,
          notes: _notesController.text,
          attachmentUrl: attachmentUrl,
          attachmentName: attachmentName,
          transactionDate: _selectedDate,
          referralCommissionPercent: commissionPct,
          referralCommissionAmount: commissionAmt,
        );
      } else {
        await _historyService.createEntry(
          entryType: _entryType,
          product: isOrder ? _selectedProduct : null,
          quantity: qty,
          unit: isOrder ? _unitController.text : null,
          unitPrice: unitPrice,
          totalAmount: totalAmount,
          customerName: _customerNameController.text,
          customerPhone: _customerPhoneController.text,
          notes: _notesController.text,
          attachmentUrl: attachmentUrl,
          attachmentName: attachmentName,
          transactionDate: _selectedDate,
          createdBy: widget.currentUser.id,
          createdByName: widget.currentUser.fullName,
          createdByRole: widget.currentUser.role.name,
          referralCommissionPercent: commissionPct,
          referralCommissionAmount: commissionAmt,
        );
      }

      if (!mounted) return;
      HapticFeedback.mediumImpact();
      Navigator.of(context).pop(true);
    } on DriveUploadException catch (e) {
      if (!mounted) return;
      HapticFeedback.heavyImpact();
      setState(() => _errorMessage = e.message);
    } on SalesHistoryException catch (e) {
      if (!mounted) return;
      HapticFeedback.heavyImpact();
      setState(() => _errorMessage = e.message);
    } catch (_) {
      if (!mounted) return;
      HapticFeedback.heavyImpact();
      setState(() {
        _errorMessage = 'Gagal menyimpan riwayat. Periksa koneksi Anda.';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
          _statusMessage = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isOrder = _entryType.isOrder;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
        systemNavigationBarColor: AppColors.card,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: AppColors.surface,
        appBar: AppBar(
          title: Text(
            widget.isEditing ? 'Edit Riwayat' : 'Catat Riwayat',
            style: theme.textTheme.titleMedium?.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.2,
            ),
          ),
        ),
        body: Form(
          key: _formKey,
          child: Column(
            children: [
              Expanded(
                child: ListView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
                  children: [
                    if (_errorMessage != null) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.dangerBg,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: AppColors.dangerBorder),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.error_outline_rounded,
                              color: AppColors.danger,
                              size: 20,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                _errorMessage!,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: const Color(0xFF991B1B),
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                    if (!widget.currentUser.role.isReferral) ...[
                      Text(
                        'Jenis Pencatatan',
                        style: theme.textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: _EntryTypeTile(
                              icon: Icons.shopping_bag_outlined,
                              label: 'Order /\nClosing',
                              selected: _entryType == HistoryEntryType.order,
                              onTap: _isSaving
                                  ? null
                                  : () => setState(() {
                                        _entryType = HistoryEntryType.order;
                                        _errorMessage = null;
                                      }),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _EntryTypeTile(
                              icon: Icons.add_card_rounded,
                              label: 'Tambah\nModal',
                              selected:
                                  _entryType == HistoryEntryType.capitalIn,
                              onTap: _isSaving
                                  ? null
                                  : () => setState(() {
                                        _entryType = HistoryEntryType.capitalIn;
                                        _errorMessage = null;
                                      }),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _EntryTypeTile(
                              icon: Icons.account_balance_wallet_outlined,
                              label: 'WD /\nTarik Dana',
                              selected:
                                  _entryType == HistoryEntryType.withdrawal,
                              onTap: _isSaving
                                  ? null
                                  : () => setState(() {
                                        _entryType =
                                            HistoryEntryType.withdrawal;
                                        _errorMessage = null;
                                      }),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                    ],
                    _buildDateSection(theme),
                    const SizedBox(height: 16),
                    if (isOrder)
                      _buildOrderProductSection(theme)
                    else
                      _buildCashflowSection(theme),
                    const SizedBox(height: 16),
                    _buildCustomerAndNotesSection(theme, isOrder),
                    const SizedBox(height: 16),
                    _buildAttachmentSection(theme),
                  ],
                ),
              ),
              Container(
                padding: EdgeInsets.fromLTRB(
                  20,
                  14,
                  20,
                  MediaQuery.of(context).padding.bottom + 14,
                ),
                decoration: const BoxDecoration(
                  color: AppColors.card,
                  border: Border(top: BorderSide(color: AppColors.border)),
                ),
                child: FilledButton(
                  onPressed: _isSaving ? null : _handleSubmit,
                  child: _isSaving
                      ? Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.2,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Text(_statusMessage ?? 'Menyimpan...'),
                          ],
                        )
                      : Text(
                          widget.isEditing
                              ? 'Simpan Perubahan'
                              : 'Simpan ${_entryType.label}',
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDateSection(ThemeData theme) {
    return _SectionCard(
      title: 'Tanggal Transaksi',
      children: [
        InkWell(
          onTap: _isSaving ? null : _pickDate,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            decoration: BoxDecoration(
              color: AppColors.inputFill,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.calendar_today_rounded,
                  size: 19,
                  color: AppColors.obsidian,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    SalesHistoryModel.formatDisplayDate(_selectedDate),
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.card,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Text(
                    'Ubah',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: AppColors.obsidian,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildOrderProductSection(ThemeData theme) {
    final selected = _selectedProduct;
    final isService = selected?.type.isService ?? false;

    return _SectionCard(
      title: 'Master Barang / Layanan',
      children: [
        InkWell(
          onTap: _isSaving || _loadingProducts ? null : _openProductPicker,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.inputFill,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: selected != null ? AppColors.obsidian : AppColors.border,
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: selected != null
                        ? AppColors.obsidian
                        : AppColors.card,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    selected == null
                        ? Icons.inventory_2_outlined
                        : (isService
                            ? Icons.design_services_outlined
                            : Icons.inventory_2_outlined),
                    size: 20,
                    color: selected != null
                        ? Colors.white
                        : AppColors.textSecondary,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _loadingProducts
                      ? Text(
                          'Memuat Master Produk...',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: AppColors.textSecondary,
                          ),
                        )
                      : selected == null
                          ? Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Pilih Barang atau Layanan *',
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  '${_products.length} produk aktif tersedia',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ],
                            )
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  selected.name,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  isService
                                      ? 'Layanan • Input harga & satuan custom'
                                      : 'Barang • Stok tersedia: ${selected.stock} ${selected.unit}',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                ),
                const Icon(
                  Icons.keyboard_arrow_down_rounded,
                  color: AppColors.textSecondary,
                ),
              ],
            ),
          ),
        ),
        if (selected != null) ...[
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                flex: 2,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _FieldLabel(
                      isService
                          ? 'Harga Custom (Rp) *'
                          : 'Harga Satuan (Rp) *',
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _unitPriceController,
                      enabled: !_isSaving,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        hintText: '0',
                        prefixText: 'Rp ',
                      ),
                      validator: (v) {
                        if (!_entryType.isOrder) return null;
                        final parsed = int.tryParse(v?.trim() ?? '');
                        if (parsed == null || parsed <= 0) {
                          return 'Wajib > 0';
                        }
                        return null;
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const _FieldLabel('Qty *'),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _quantityController,
                      enabled: !_isSaving,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(hintText: '1'),
                      validator: (v) {
                        if (!_entryType.isOrder) return null;
                        final parsed = int.tryParse(v?.trim() ?? '');
                        if (parsed == null || parsed <= 0) {
                          return 'Min 1';
                        }
                        return null;
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const _FieldLabel('Satuan'),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _unitController,
                      enabled: !_isSaving,
                      decoration: InputDecoration(
                        hintText: isService ? 'jasa' : 'pcs',
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: AppColors.obsidian,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    Text(
                      'Total Closing',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: Colors.white70,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        ProductModel.formatRupiah(_computedOrderTotal),
                        textAlign: TextAlign.right,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
                if (widget.currentUser.role.isReferral) ...[
                  const SizedBox(height: 8),
                  Divider(color: Colors.white.withOpacity(0.14), height: 1),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Text(
                        'Komisi Referral (${selected.formattedReferralCommission})',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: Colors.white70,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          ProductModel.formatRupiah(
                            selected.calculateReferralCommission(
                              _computedOrderTotal,
                            ),
                          ),
                          textAlign: TextAlign.right,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: const Color(0xFF4ADE80),
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildCashflowSection(ThemeData theme) {
    final isWd = _entryType.isWithdrawal;

    return _SectionCard(
      title: isWd ? 'Detail Penarikan (WD)' : 'Detail Tambah Modal',
      children: [
        _FieldLabel(isWd ? 'Nominal WD (Rp) *' : 'Nominal Modal (Rp) *'),
        const SizedBox(height: 8),
        TextFormField(
          controller: _amountController,
          enabled: !_isSaving,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: const InputDecoration(
            hintText: '0',
            prefixText: 'Rp ',
          ),
          validator: (v) {
            if (_entryType.isOrder) return null;
            final parsed = int.tryParse(v?.trim() ?? '');
            if (parsed == null || parsed <= 0) {
              return 'Nominal wajib lebih dari 0';
            }
            return null;
          },
        ),
      ],
    );
  }

  Widget _buildCustomerAndNotesSection(ThemeData theme, bool isOrder) {
    final inlineMatches = isOrder ? _inlineCustomerMatches : const <CustomerSuggestion>[];

    return _SectionCard(
      title:
          isOrder ? 'Data Customer & Keterangan' : 'Pihak Terkait & Keterangan',
      children: [
        if (isOrder) ...[
          _buildCustomerAutofillBar(theme),
          const SizedBox(height: 14),
        ],
        _FieldLabel(isOrder ? 'Nama Customer *' : 'Nama / Sumber (Opsional)'),
        const SizedBox(height: 8),
        TextFormField(
          controller: _customerNameController,
          enabled: !_isSaving,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          onChanged: (_) {
            if (isOrder) {
              setState(() {
                if (_selectedCustomerSuggestion != null &&
                    _customerNameController.text.trim() !=
                        _selectedCustomerSuggestion!.name) {
                  _selectedCustomerSuggestion = null;
                }
              });
            }
          },
          decoration: InputDecoration(
            hintText: isOrder
                ? 'Masukkan nama customer'
                : 'Misal: Owner / Rekening BCA',
            prefixIcon: const Icon(
              Icons.person_outline_rounded,
              color: AppColors.textSecondary,
              size: 20,
            ),
          ),
          validator: (v) {
            if (isOrder && (v == null || v.trim().isEmpty)) {
              return 'Nama customer wajib diisi';
            }
            return null;
          },
        ),
        const SizedBox(height: 14),
        _FieldLabel(isOrder ? 'No HP Customer' : 'No HP / Kontak (Opsional)'),
        const SizedBox(height: 8),
        TextFormField(
          controller: _customerPhoneController,
          enabled: !_isSaving,
          keyboardType: TextInputType.phone,
          textInputAction: TextInputAction.next,
          onChanged: (_) {
            if (isOrder) {
              setState(() {
                if (_selectedCustomerSuggestion != null &&
                    _customerPhoneController.text.trim() !=
                        (_selectedCustomerSuggestion!.phone ?? '')) {
                  _selectedCustomerSuggestion = null;
                }
              });
            }
          },
          decoration: const InputDecoration(
            hintText: 'Contoh: 081234567890',
            prefixIcon: Icon(
              Icons.phone_outlined,
              color: AppColors.textSecondary,
              size: 20,
            ),
          ),
        ),
        if (inlineMatches.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(
            'Saran Auto-Fill (ketuk untuk isi Nama & No HP):',
            style: theme.textTheme.labelSmall?.copyWith(
              color: AppColors.textSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: inlineMatches.map((c) {
              return InkWell(
                onTap: _isSaving ? null : () => _applyCustomerSuggestion(c),
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.inputFill,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.obsidian),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.auto_awesome_rounded,
                        size: 13,
                        color: AppColors.obsidian,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          c.phone != null ? '${c.name} • ${c.phone}' : c.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: AppColors.textPrimary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
        ],
        const SizedBox(height: 14),
        const _FieldLabel('Keterangan'),
        const SizedBox(height: 8),
        TextFormField(
          controller: _notesController,
          enabled: !_isSaving,
          maxLines: 3,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            hintText: 'Catatan tambahan transaksi...',
          ),
        ),
      ],
    );
  }

  Widget _buildCustomerAutofillBar(ThemeData theme) {
    final selectedProduct = _selectedProduct;
    if (selectedProduct == null) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: AppColors.inputFill,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.history_rounded,
              size: 17,
              color: AppColors.textSecondary,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Pilih Master Barang / Layanan dulu untuk mengaktifkan auto-fill customer.',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ),
          ],
        ),
      );
    }

    final isUsingAutofill = _selectedCustomerSuggestion != null;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.inputFill,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isUsingAutofill ? AppColors.obsidian : AppColors.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.people_alt_outlined,
                size: 16,
                color: AppColors.obsidian,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Auto-Fill Customer • ${selectedProduct.name}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              if (_loadingCustomers)
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.obsidian,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: (_isSaving || _loadingCustomers)
                      ? null
                      : _openCustomerPicker,
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: isUsingAutofill
                          ? AppColors.obsidian
                          : AppColors.card,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: isUsingAutofill
                            ? AppColors.obsidian
                            : AppColors.border,
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.history_rounded,
                          size: 15,
                          color: isUsingAutofill
                              ? Colors.white
                              : AppColors.obsidian,
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            _loadingCustomers
                                ? 'Memuat...'
                                : 'Customer Lama (${_customerSuggestions.length})',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: isUsingAutofill
                                  ? Colors.white
                                  : AppColors.textPrimary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              InkWell(
                onTap: _isSaving ? null : _switchToNewCustomer,
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: !isUsingAutofill
                        ? AppColors.obsidian
                        : AppColors.card,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: !isUsingAutofill
                          ? AppColors.obsidian
                          : AppColors.border,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.person_add_alt_1_rounded,
                        size: 15,
                        color: !isUsingAutofill
                            ? Colors.white
                            : AppColors.obsidian,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        'Baru',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: !isUsingAutofill
                              ? Colors.white
                              : AppColors.textPrimary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildAttachmentSection(ThemeData theme) {
    final driveReady = _driveUploadService.isConfigured;
    final hasExisting =
        _existingAttachmentUrl != null && _existingAttachmentUrl!.isNotEmpty;

    return _SectionCard(
      title: 'Lampiran Bukti Pembayaran (Opsional)',
      children: [
        if (!driveReady)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.inputFill,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.cloud_upload_outlined,
                  size: 18,
                  color: AppColors.textSecondary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Google Drive belum terhubung. Isi GOOGLE_DRIVE_UPLOAD_URL di .env agar upload bukti bayar aktif.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        if (_pickedAttachment != null)
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.inputFill,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.obsidian),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.cloud_upload_outlined,
                  color: AppColors.obsidian,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _pickedAttachment!.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        '${(_pickedAttachment!.size / 1024).toStringAsFixed(1)} KB • Siap unggah ke Google Drive',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: _isSaving ? null : _showAttachmentSourceSheet,
                  tooltip: 'Ganti file',
                  icon: const Icon(Icons.swap_horiz_rounded, size: 20),
                ),
                IconButton(
                  onPressed: _isSaving
                      ? null
                      : () => setState(() => _pickedAttachment = null),
                  tooltip: 'Batalkan file baru',
                  icon: const Icon(Icons.close_rounded, size: 20),
                ),
              ],
            ),
          )
        else if (hasExisting)
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.inputFill,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.obsidian),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.check_circle_outline_rounded,
                  color: AppColors.success,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _existingAttachmentName ?? 'Lampiran Google Drive',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        'Tersimpan di Google Drive • Ketuk ikon untuk ganti/hapus',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: _isSaving ? null : _showAttachmentSourceSheet,
                  tooltip: 'Ganti lampiran',
                  icon: const Icon(Icons.edit_outlined, size: 20),
                ),
                IconButton(
                  onPressed: _isSaving
                      ? null
                      : () => setState(() {
                            _existingAttachmentUrl = null;
                            _existingAttachmentName = null;
                          }),
                  tooltip: 'Hapus lampiran',
                  icon: const Icon(
                    Icons.delete_outline_rounded,
                    size: 20,
                    color: AppColors.danger,
                  ),
                ),
              ],
            ),
          )
        else
          InkWell(
            onTap: _isSaving ? null : _showAttachmentSourceSheet,
            borderRadius: BorderRadius.circular(14),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
              decoration: BoxDecoration(
                color: AppColors.inputFill,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                children: [
                  const Icon(
                    Icons.attach_file_rounded,
                    size: 26,
                    color: AppColors.obsidian,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Lampirkan Foto / PDF Bukti Pembayaran',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Pilih dari Galeri, Kamera, atau File HP • Simpan ke Google Drive',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _EntryTypeTile extends StatelessWidget {
  const _EntryTypeTile({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        decoration: BoxDecoration(
          color: selected ? AppColors.obsidian : AppColors.card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? AppColors.obsidian : AppColors.border,
          ),
        ),
        child: Column(
          children: [
            Icon(
              icon,
              size: 20,
              color: selected ? Colors.white : AppColors.obsidian,
            ),
            const SizedBox(height: 6),
            Text(
              label,
              textAlign: TextAlign.center,
              style: theme.textTheme.labelSmall?.copyWith(
                color: selected ? Colors.white : AppColors.textPrimary,
                fontWeight: FontWeight.w700,
                height: 1.2,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProductPickerSheet extends StatefulWidget {
  const _ProductPickerSheet({required this.products});

  final List<ProductModel> products;

  @override
  State<_ProductPickerSheet> createState() => _ProductPickerSheetState();
}

class _ProductPickerSheetState extends State<_ProductPickerSheet> {
  String _query = '';
  ProductType? _filter;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final filtered = widget.products.where((p) {
      if (_filter != null && p.type != _filter) return false;
      if (_query.isNotEmpty) {
        final q = _query.toLowerCase();
        return p.name.toLowerCase().contains(q) ||
            (p.sku ?? '').toLowerCase().contains(q) ||
            (p.category ?? '').toLowerCase().contains(q);
      }
      return true;
    }).toList(growable: false);

    return DraggableScrollableSheet(
      initialChildSize: 0.72,
      minChildSize: 0.45,
      maxChildSize: 0.92,
      expand: false,
      builder: (_, scrollController) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
          child: Column(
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
              const SizedBox(height: 14),
              Text(
                'Pilih Master Produk',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                onChanged: (v) => setState(() => _query = v.trim()),
                decoration: const InputDecoration(
                  hintText: 'Cari barang atau layanan...',
                  prefixIcon: Icon(Icons.search_rounded),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  _SheetChip(
                    label: 'Semua',
                    selected: _filter == null,
                    onTap: () => setState(() => _filter = null),
                  ),
                  const SizedBox(width: 8),
                  _SheetChip(
                    label: 'Barang',
                    selected: _filter == ProductType.goods,
                    onTap: () => setState(() => _filter = ProductType.goods),
                  ),
                  const SizedBox(width: 8),
                  _SheetChip(
                    label: 'Layanan',
                    selected: _filter == ProductType.service,
                    onTap: () => setState(() => _filter = ProductType.service),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Expanded(
                child: filtered.isEmpty
                    ? Center(
                        child: Text(
                          'Belum ada produk aktif yang cocok.',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: AppColors.textSecondary,
                          ),
                        ),
                      )
                    : ListView.separated(
                        controller: scrollController,
                        itemCount: filtered.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (_, index) {
                          final p = filtered[index];
                          return ListTile(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 4,
                            ),
                            leading: Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: p.type.isGoods
                                    ? AppColors.obsidian
                                    : AppColors.inputFill,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(
                                p.type.isGoods
                                    ? Icons.inventory_2_outlined
                                    : Icons.design_services_outlined,
                                size: 20,
                                color: p.type.isGoods
                                    ? Colors.white
                                    : AppColors.obsidian,
                              ),
                            ),
                            title: Text(
                              p.name,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            subtitle: Text(
                              p.type.isGoods
                                  ? '${ProductModel.formatRupiah(p.price)} / ${p.unit} • Stok: ${p.stock}'
                                  : 'Layanan • Harga custom saat input',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: AppColors.textSecondary,
                              ),
                            ),
                            onTap: () => Navigator.of(context).pop(p),
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _SheetChip extends StatelessWidget {
  const _SheetChip({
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
          color: selected ? AppColors.obsidian : AppColors.inputFill,
          borderRadius: BorderRadius.circular(100),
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

class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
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
            title,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: AppColors.textPrimary,
                ),
          ),
          const SizedBox(height: 14),
          ...children,
        ],
      ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: Theme.of(context).textTheme.labelMedium?.copyWith(
            fontWeight: FontWeight.w600,
            color: AppColors.textPrimary,
          ),
    );
  }
}

class _CustomerPickerResult {
  const _CustomerPickerResult.selected(this.customer) : isNewCustomer = false;
  const _CustomerPickerResult.newCustomer()
      : customer = null,
        isNewCustomer = true;

  final CustomerSuggestion? customer;
  final bool isNewCustomer;
}

class _CustomerPickerSheet extends StatefulWidget {
  const _CustomerPickerSheet({
    required this.productName,
    required this.customers,
  });

  final String productName;
  final List<CustomerSuggestion> customers;

  @override
  State<_CustomerPickerSheet> createState() => _CustomerPickerSheetState();
}

class _CustomerPickerSheetState extends State<_CustomerPickerSheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final filtered = widget.customers.where((c) {
      if (_query.isEmpty) return true;
      final q = _query.toLowerCase();
      return c.name.toLowerCase().contains(q) ||
          (c.phone ?? '').toLowerCase().contains(q);
    }).toList(growable: false);

    return DraggableScrollableSheet(
      initialChildSize: 0.72,
      minChildSize: 0.45,
      maxChildSize: 0.92,
      expand: false,
      builder: (_, scrollController) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
          child: Column(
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
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Auto-Fill Customer',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          'Riwayat customer untuk ${widget.productName}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () => Navigator.of(context)
                        .pop(const _CustomerPickerResult.newCustomer()),
                    icon: const Icon(Icons.person_add_alt_1_rounded, size: 17),
                    label: const Text(
                      'Customer Baru',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                onChanged: (v) => setState(() => _query = v.trim()),
                decoration: const InputDecoration(
                  hintText: 'Cari nama atau no HP customer...',
                  prefixIcon: Icon(Icons.search_rounded),
                ),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: filtered.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.people_outline_rounded,
                              size: 40,
                              color: AppColors.textSecondary,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              widget.customers.isEmpty
                                  ? 'Belum ada riwayat customer untuk produk ini.'
                                  : 'Customer tidak ditemukan.',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: AppColors.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 12),
                            OutlinedButton.icon(
                              onPressed: () => Navigator.of(context).pop(
                                const _CustomerPickerResult.newCustomer(),
                              ),
                              icon: const Icon(
                                Icons.person_add_alt_1_rounded,
                                size: 18,
                              ),
                              label: const Text('Input Customer Baru'),
                            ),
                          ],
                        ),
                      )
                    : ListView.separated(
                        controller: scrollController,
                        itemCount: filtered.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (_, index) {
                          final c = filtered[index];
                          return ListTile(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 4,
                            ),
                            leading: CircleAvatar(
                              backgroundColor: AppColors.obsidian,
                              child: Text(
                                c.name.isNotEmpty
                                    ? c.name[0].toUpperCase()
                                    : 'C',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            title: Text(
                              c.name,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            subtitle: Text(
                              c.phone ?? 'Tanpa nomor HP',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: AppColors.textSecondary,
                              ),
                            ),
                            trailing: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.inputFill,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                '${c.orderCount}x order',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.obsidian,
                                ),
                              ),
                            ),
                            onTap: () => Navigator.of(context)
                                .pop(_CustomerPickerResult.selected(c)),
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}
