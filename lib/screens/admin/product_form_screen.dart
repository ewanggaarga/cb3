import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/product_model.dart';
import '../../models/user_model.dart';
import '../../services/product_service.dart';
import '../../theme/app_theme.dart';

class ProductFormScreen extends StatefulWidget {
  const ProductFormScreen({
    super.key,
    required this.currentUser,
    required this.productService,
    this.product,
  });

  final UserModel currentUser;
  final ProductService productService;
  final ProductModel? product;

  bool get isEditing => product != null;

  @override
  State<ProductFormScreen> createState() => _ProductFormScreenState();
}

class _ProductFormScreenState extends State<ProductFormScreen> {
  final _formKey = GlobalKey<FormState>();

  late ProductType _selectedType;
  late final TextEditingController _nameController;
  late final TextEditingController _skuController;
  late final TextEditingController _categoryController;
  late final TextEditingController _priceController;
  late final TextEditingController _costPriceController;
  late final TextEditingController _stockController;
  late final TextEditingController _unitController;
  late final TextEditingController _referralCommissionController;
  late final TextEditingController _descriptionController;

  late bool _isActive;
  bool _isSaving = false;
  bool _unitTouched = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    final existing = widget.product;
    _selectedType = existing?.type ?? ProductType.goods;
    _nameController = TextEditingController(text: existing?.name ?? '');
    _skuController = TextEditingController(text: existing?.sku ?? '');
    _categoryController = TextEditingController(text: existing?.category ?? '');
    _priceController = TextEditingController(
      text: existing != null ? existing.price.toString() : '',
    );
    _costPriceController = TextEditingController(
      text: existing != null && existing.costPrice > 0
          ? existing.costPrice.toString()
          : '',
    );
    _stockController = TextEditingController(
      text: existing != null ? existing.stock.toString() : '0',
    );
    _unitController = TextEditingController(
      text: existing?.unit ?? _selectedType.defaultUnit,
    );
    _referralCommissionController = TextEditingController(
      text: existing != null && existing.referralCommissionPercent > 0
          ? existing.referralCommissionPercent
              .toStringAsFixed(2)
              .replaceFirst(RegExp(r'\.?0+$'), '')
          : '0',
    );
    _descriptionController = TextEditingController(
      text: existing?.description ?? '',
    );
    _isActive = existing?.isActive ?? true;
    _unitTouched = existing != null;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _skuController.dispose();
    _categoryController.dispose();
    _priceController.dispose();
    _costPriceController.dispose();
    _stockController.dispose();
    _unitController.dispose();
    _referralCommissionController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  void _onTypeChanged(ProductType type) {
    if (_selectedType == type) return;
    HapticFeedback.selectionClick();
    setState(() {
      _selectedType = type;
      if (!_unitTouched) {
        _unitController.text = type.defaultUnit;
      }
    });
  }

  Future<void> _handleSubmit() async {
    HapticFeedback.lightImpact();
    FocusScope.of(context).unfocus();

    if (!_formKey.currentState!.validate()) {
      return;
    }

    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });

    final isService = _selectedType.isService;
    final price =
        isService ? 0 : (int.tryParse(_priceController.text.trim()) ?? 0);
    final costPrice =
        isService ? 0 : (int.tryParse(_costPriceController.text.trim()) ?? 0);
    final stock =
        isService ? 0 : (int.tryParse(_stockController.text.trim()) ?? 0);
    final unit = isService ? ProductType.service.defaultUnit : _unitController.text;
    final referralCommission = double.tryParse(
          _referralCommissionController.text.trim().replaceAll(',', '.'),
        ) ??
        0.0;

    try {
      if (widget.isEditing) {
        await widget.productService.updateProduct(
          id: widget.product!.id,
          name: _nameController.text,
          type: _selectedType,
          sku: _skuController.text,
          category: _categoryController.text,
          price: price,
          costPrice: costPrice,
          stock: stock,
          unit: unit,
          referralCommissionPercent: referralCommission,
          description: _descriptionController.text,
          isActive: _isActive,
        );
      } else {
        await widget.productService.createProduct(
          name: _nameController.text,
          type: _selectedType,
          sku: _skuController.text,
          category: _categoryController.text,
          price: price,
          costPrice: costPrice,
          stock: stock,
          unit: unit,
          referralCommissionPercent: referralCommission,
          description: _descriptionController.text,
          isActive: _isActive,
          createdBy: widget.currentUser.id,
        );
      }

      if (!mounted) return;
      HapticFeedback.mediumImpact();
      Navigator.of(context).pop(true);
    } on ProductException catch (e) {
      if (!mounted) return;
      HapticFeedback.heavyImpact();
      setState(() {
        _errorMessage = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      HapticFeedback.heavyImpact();
      setState(() {
        _errorMessage = 'Gagal menyimpan produk. Periksa koneksi Anda.';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isGoods = _selectedType.isGoods;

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
            widget.isEditing ? 'Edit Produk' : 'Tambah Produk',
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
                      const SizedBox(height: 18),
                    ],
                    Text(
                      'Tipe Produk',
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: _TypeSelectorCard(
                            icon: Icons.inventory_2_outlined,
                            title: 'Barang',
                            subtitle: 'Produk fisik dengan stok',
                            selected: isGoods,
                            onTap: _isSaving
                                ? null
                                : () => _onTypeChanged(ProductType.goods),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _TypeSelectorCard(
                            icon: Icons.design_services_outlined,
                            title: 'Layanan',
                            subtitle: 'Jasa / servis tanpa stok',
                            selected: !isGoods,
                            onTap: _isSaving
                                ? null
                                : () => _onTypeChanged(ProductType.service),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 22),
                    _FormSectionCard(
                      title: 'Informasi Utama',
                      children: [
                        _FieldLabel(
                          isGoods ? 'Nama Barang *' : 'Nama Layanan *',
                        ),
                        const SizedBox(height: 8),
                        TextFormField(
                          controller: _nameController,
                          enabled: !_isSaving,
                          textInputAction: TextInputAction.next,
                          textCapitalization: TextCapitalization.words,
                          decoration: InputDecoration(
                            hintText: isGoods
                                ? 'Contoh: Kaos Polos Hitam XL'
                                : 'Contoh: Jasa Desain Logo',
                          ),
                          validator: (value) {
                            if (value == null || value.trim().isEmpty) {
                              return 'Nama produk wajib diisi';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const _FieldLabel('SKU / Kode'),
                                  const SizedBox(height: 8),
                                  TextFormField(
                                    controller: _skuController,
                                    enabled: !_isSaving,
                                    textInputAction: TextInputAction.next,
                                    textCapitalization:
                                        TextCapitalization.characters,
                                    decoration: InputDecoration(
                                      hintText:
                                          isGoods ? 'BRG-001' : 'SRV-001',
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const _FieldLabel('Kategori'),
                                  const SizedBox(height: 8),
                                  TextFormField(
                                    controller: _categoryController,
                                    enabled: !_isSaving,
                                    textInputAction: TextInputAction.next,
                                    textCapitalization:
                                        TextCapitalization.words,
                                    decoration: InputDecoration(
                                      hintText: isGoods ? 'Apparel' : 'Jasa',
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    if (isGoods)
                      _FormSectionCard(
                        title: 'Harga & Stok',
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const _FieldLabel('Harga Jual (Rp) *'),
                                    const SizedBox(height: 8),
                                    TextFormField(
                                      controller: _priceController,
                                      enabled: !_isSaving,
                                      keyboardType: TextInputType.number,
                                      textInputAction: TextInputAction.next,
                                      inputFormatters: [
                                        FilteringTextInputFormatter.digitsOnly,
                                      ],
                                      decoration: const InputDecoration(
                                        hintText: '0',
                                        prefixText: 'Rp ',
                                      ),
                                      validator: (value) {
                                        if (value == null ||
                                            value.trim().isEmpty) {
                                          return 'Wajib diisi';
                                        }
                                        final parsed =
                                            int.tryParse(value.trim());
                                        if (parsed == null || parsed < 0) {
                                          return 'Tidak valid';
                                        }
                                        return null;
                                      },
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const _FieldLabel('Harga Modal (Rp)'),
                                    const SizedBox(height: 8),
                                    TextFormField(
                                      controller: _costPriceController,
                                      enabled: !_isSaving,
                                      keyboardType: TextInputType.number,
                                      textInputAction: TextInputAction.next,
                                      inputFormatters: [
                                        FilteringTextInputFormatter.digitsOnly,
                                      ],
                                      decoration: const InputDecoration(
                                        hintText: '0',
                                        prefixText: 'Rp ',
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const _FieldLabel('Stok'),
                                    const SizedBox(height: 8),
                                    TextFormField(
                                      controller: _stockController,
                                      enabled: !_isSaving,
                                      keyboardType: TextInputType.number,
                                      textInputAction: TextInputAction.next,
                                      inputFormatters: [
                                        FilteringTextInputFormatter.digitsOnly,
                                      ],
                                      decoration: const InputDecoration(
                                        hintText: '0',
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const _FieldLabel('Satuan'),
                                    const SizedBox(height: 8),
                                    TextFormField(
                                      controller: _unitController,
                                      enabled: !_isSaving,
                                      textInputAction: TextInputAction.next,
                                      onChanged: (_) => _unitTouched = true,
                                      decoration: const InputDecoration(
                                        hintText: 'pcs / box',
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ],
                      )
                    else
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppColors.card,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(
                              Icons.info_outline_rounded,
                              size: 20,
                              color: AppColors.obsidian,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Harga dan satuan untuk produk Layanan tidak perlu diisi di sini — akan diinput custom saat pencatatan transaksi/riwayat.',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: AppColors.textSecondary,
                                  height: 1.4,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 16),
                    _FormSectionCard(
                      title: 'Aturan Komisi Referral',
                      children: [
                        const _FieldLabel('Komisi Referral (%)'),
                        const SizedBox(height: 8),
                        TextFormField(
                          controller: _referralCommissionController,
                          enabled: !_isSaving,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          textInputAction: TextInputAction.next,
                          inputFormatters: [
                            FilteringTextInputFormatter.allow(
                              RegExp(r'[0-9.,]'),
                            ),
                          ],
                          decoration: const InputDecoration(
                            hintText: '0',
                            suffixText: '%',
                            helperText:
                                'Persentase komisi untuk user role Referral saat closing produk/layanan ini (0–100%).',
                            helperMaxLines: 2,
                          ),
                          validator: (value) {
                            final raw = (value ?? '').trim().replaceAll(',', '.');
                            if (raw.isEmpty) return null;
                            final parsed = double.tryParse(raw);
                            if (parsed == null || parsed < 0 || parsed > 100) {
                              return 'Masukkan angka antara 0 sampai 100';
                            }
                            return null;
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    _FormSectionCard(
                      title: 'Detail Tambahan',
                      children: [
                        const _FieldLabel('Deskripsi'),
                        const SizedBox(height: 8),
                        TextFormField(
                          controller: _descriptionController,
                          enabled: !_isSaving,
                          maxLines: 3,
                          textCapitalization: TextCapitalization.sentences,
                          decoration: const InputDecoration(
                            hintText: 'Catatan atau spesifikasi singkat...',
                          ),
                        ),
                        const SizedBox(height: 12),
                        const Divider(height: 1),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          activeColor: AppColors.obsidian,
                          title: Text(
                            'Status Aktif',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          subtitle: Text(
                            _isActive
                                ? 'Tampil dan dapat digunakan pada transaksi'
                                : 'Disembunyikan dari daftar transaksi',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: AppColors.textSecondary,
                            ),
                          ),
                          value: _isActive,
                          onChanged: _isSaving
                              ? null
                              : (val) => setState(() => _isActive = val),
                        ),
                      ],
                    ),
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
                      ? const Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.2,
                                color: Colors.white,
                              ),
                            ),
                            SizedBox(width: 12),
                            Text('Menyimpan...'),
                          ],
                        )
                      : Text(
                          widget.isEditing
                              ? 'Simpan Perubahan'
                              : 'Simpan Produk',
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

class _TypeSelectorCard extends StatelessWidget {
  const _TypeSelectorCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: selected ? AppColors.obsidian : AppColors.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected ? AppColors.obsidian : AppColors.border,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  icon,
                  size: 22,
                  color: selected ? Colors.white : AppColors.obsidian,
                ),
                const Spacer(),
                Icon(
                  selected
                      ? Icons.check_circle_rounded
                      : Icons.radio_button_unchecked_rounded,
                  size: 18,
                  color: selected ? Colors.white : AppColors.border,
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              title,
              style: theme.textTheme.titleSmall?.copyWith(
                color: selected ? Colors.white : AppColors.textPrimary,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: theme.textTheme.labelSmall?.copyWith(
                color: selected ? Colors.white70 : AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FormSectionCard extends StatelessWidget {
  const _FormSectionCard({
    required this.title,
    required this.children,
  });

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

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
            style: theme.textTheme.titleSmall?.copyWith(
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
