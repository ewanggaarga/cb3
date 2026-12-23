import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/user_model.dart';
import '../../services/user_service.dart';
import '../../theme/app_theme.dart';

class UserFormScreen extends StatefulWidget {
  const UserFormScreen({
    super.key,
    required this.currentUser,
    required this.userService,
    this.existingUser,
  });

  final UserModel currentUser;
  final UserService userService;
  final UserModel? existingUser;

  bool get isEditing => existingUser != null;

  @override
  State<UserFormScreen> createState() => _UserFormScreenState();
}

class _UserFormScreenState extends State<UserFormScreen> {
  final _formKey = GlobalKey<FormState>();

  late UserRole _selectedRole;
  late final TextEditingController _fullNameController;
  late final TextEditingController _usernameController;
  final _passwordController = TextEditingController();

  late bool _isActive;
  bool _obscurePassword = true;
  bool _isSaving = false;
  String? _errorMessage;

  bool get _isEditingSelf =>
      widget.isEditing && widget.existingUser!.id == widget.currentUser.id;

  @override
  void initState() {
    super.initState();
    final existing = widget.existingUser;
    _selectedRole = existing?.role ?? UserRole.member;
    _fullNameController = TextEditingController(text: existing?.fullName ?? '');
    _usernameController = TextEditingController(text: existing?.username ?? '');
    _isActive = existing?.isActive ?? true;
  }

  @override
  void dispose() {
    _fullNameController.dispose();
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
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

    try {
      if (widget.isEditing) {
        await widget.userService.updateUser(
          id: widget.existingUser!.id,
          username: _usernameController.text,
          fullName: _fullNameController.text,
          newPassword: _passwordController.text.isEmpty
              ? null
              : _passwordController.text,
          role: _selectedRole,
          isActive: _isActive,
        );
      } else {
        await widget.userService.createUser(
          username: _usernameController.text,
          fullName: _fullNameController.text,
          password: _passwordController.text,
          role: _selectedRole,
          isActive: _isActive,
        );
      }

      if (!mounted) return;
      HapticFeedback.mediumImpact();
      Navigator.of(context).pop(true);
    } on UserManagementException catch (e) {
      if (!mounted) return;
      HapticFeedback.heavyImpact();
      setState(() => _errorMessage = e.message);
    } catch (_) {
      if (!mounted) return;
      HapticFeedback.heavyImpact();
      setState(() {
        _errorMessage = 'Gagal menyimpan pengguna. Periksa koneksi Anda.';
      });
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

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
            widget.isEditing ? 'Edit Pengguna' : 'Tambah Pengguna',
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
                    Text(
                      'Role Pengguna',
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: _RoleSelectorCard(
                            icon: Icons.verified_user_outlined,
                            title: 'Admin',
                            subtitle: 'Akses penuh',
                            selected: _selectedRole == UserRole.admin,
                            onTap: (_isSaving || _isEditingSelf)
                                ? null
                                : () => setState(
                                      () => _selectedRole = UserRole.admin,
                                    ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _RoleSelectorCard(
                            icon: Icons.person_outline_rounded,
                            title: 'Member',
                            subtitle: 'Catat & pantau',
                            selected: _selectedRole == UserRole.member,
                            onTap: (_isSaving || _isEditingSelf)
                                ? null
                                : () => setState(
                                      () => _selectedRole = UserRole.member,
                                    ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _RoleSelectorCard(
                            icon: Icons.share_outlined,
                            title: 'Referral',
                            subtitle: 'Riwayat sendiri',
                            selected: _selectedRole == UserRole.referral,
                            onTap: (_isSaving || _isEditingSelf)
                                ? null
                                : () => setState(
                                      () => _selectedRole = UserRole.referral,
                                    ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    Container(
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
                            'Informasi Akun',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 14),
                          const _Label('Nama Lengkap *'),
                          const SizedBox(height: 8),
                          TextFormField(
                            controller: _fullNameController,
                            enabled: !_isSaving,
                            textCapitalization: TextCapitalization.words,
                            textInputAction: TextInputAction.next,
                            decoration: const InputDecoration(
                              hintText: 'Contoh: Budi Santoso',
                              prefixIcon: Icon(
                                Icons.badge_outlined,
                                color: AppColors.textSecondary,
                                size: 20,
                              ),
                            ),
                            validator: (v) {
                              if (v == null || v.trim().isEmpty) {
                                return 'Nama lengkap wajib diisi';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 16),
                          const _Label('Username *'),
                          const SizedBox(height: 8),
                          TextFormField(
                            controller: _usernameController,
                            enabled: !_isSaving,
                            autocorrect: false,
                            textInputAction: TextInputAction.next,
                            decoration: const InputDecoration(
                              hintText: 'Contoh: budi01 (tanpa spasi)',
                              prefixIcon: Icon(
                                Icons.alternate_email_rounded,
                                color: AppColors.textSecondary,
                                size: 20,
                              ),
                            ),
                            validator: (v) {
                              if (v == null || v.trim().isEmpty) {
                                return 'Username wajib diisi';
                              }
                              if (v.trim().contains(' ')) {
                                return 'Username tidak boleh ada spasi';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 16),
                          _Label(
                            widget.isEditing
                                ? 'Password Baru (Opsional)'
                                : 'Password *',
                          ),
                          const SizedBox(height: 8),
                          TextFormField(
                            controller: _passwordController,
                            enabled: !_isSaving,
                            obscureText: _obscurePassword,
                            textInputAction: TextInputAction.done,
                            decoration: InputDecoration(
                              hintText: widget.isEditing
                                  ? 'Kosongkan jika tidak ingin mengubah'
                                  : 'Minimal 6 karakter',
                              prefixIcon: const Icon(
                                Icons.lock_outline_rounded,
                                color: AppColors.textSecondary,
                                size: 20,
                              ),
                              suffixIcon: IconButton(
                                onPressed: () => setState(
                                  () => _obscurePassword = !_obscurePassword,
                                ),
                                icon: Icon(
                                  _obscurePassword
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                  color: AppColors.textSecondary,
                                  size: 20,
                                ),
                              ),
                            ),
                            validator: (v) {
                              final text = v ?? '';
                              if (!widget.isEditing && text.isEmpty) {
                                return 'Password wajib diisi';
                              }
                              if (text.isNotEmpty && text.length < 6) {
                                return 'Password minimal 6 karakter';
                              }
                              return null;
                            },
                          ),
                          if (!_isEditingSelf) ...[
                            const SizedBox(height: 14),
                            const Divider(height: 1),
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              activeColor: AppColors.obsidian,
                              title: Text(
                                'Akun Aktif',
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              subtitle: Text(
                                _isActive
                                    ? 'Pengguna dapat login ke aplikasi CB3'
                                    : 'Pengguna tidak dapat login',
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
                        ],
                      ),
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
                              : 'Tambah Pengguna',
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

class _RoleSelectorCard extends StatelessWidget {
  const _RoleSelectorCard({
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
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: selected ? AppColors.obsidian : AppColors.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected ? AppColors.obsidian : AppColors.border,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  icon,
                  size: 20,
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

class _Label extends StatelessWidget {
  const _Label(this.text);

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
