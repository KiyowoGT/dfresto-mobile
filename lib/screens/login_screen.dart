import 'package:flutter/material.dart' hide Text;

import '../shared/text.dart';
import 'package:flutter/services.dart';
import '../core/theme/app_theme_extension.dart';
import '../l10n/app_text.dart';
import '../services/auth_service.dart';
import '../services/device_role_service.dart';
import '../services/invitation_service.dart';
import '../services/local_db_service.dart';
import '../theme/app_theme.dart';
import 'backup_restore_screen.dart';
import 'cashier_pin_login_screen.dart';
import 'forgot_credentials_screen.dart';
import 'invite_scan_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  final _passwordFocus = FocusNode();
  bool _obscurePassword = true;
  bool _isLoading = false;
  String? _errorMsg;

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  Future<void> _handleLogin() async {
    final username = _usernameController.text.trim();
    final password = _passwordController.text;

    if (username.isEmpty || password.isEmpty) {
      setState(() => _errorMsg = 'Username dan password wajib diisi');
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() {
      _isLoading = true;
      _errorMsg = null;
    });

    try {
      final user = LocalDbService.instance.authenticate(username, password);
      if (user == null) {
        final left = LocalDbService.instance.loginFailCount;
        setState(() {
          _isLoading = false;
          _errorMsg = left >= 3
              ? 'Username atau password salah ($left/5 sebelum terkunci).'
              : 'Username atau password tidak sesuai';
        });
        return;
      }
      AuthService.instance.login(user);
    } catch (e) {
      setState(() {
        _isLoading = false;
        _errorMsg = e.toString().replaceAll('Exception: ', '');
      });
    }
  }

  void _openInvitationDialog() {
    final t = context.appTokens;
    final tokenController = TextEditingController();
    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: t.primaryLight,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                Icons.qr_code_scanner_rounded,
                color: t.adaptive(t.primary, t.primaryText),
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Text(
                'Undangan Akses Staf',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Pindai QR Code dari perangkat Owner atau tempel tautan undangan di bawah:',
                style: TextStyle(fontSize: 13, color: t.textMuted),
              ),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: () async {
                  Navigator.pop(dialogCtx);
                  final code = await Navigator.push<String>(
                    context,
                    MaterialPageRoute(builder: (_) => const InviteScanScreen()),
                  );
                  if (code != null && mounted) {
                    _processInvitationToken(code);
                  }
                },
                icon: const Icon(Icons.camera_alt_rounded, size: 18),
                label: const Text('Scan QR Code dengan Kamera'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: t.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: tokenController,
                decoration: InputDecoration(
                  labelText: AppText.tr(context, 'Atau Tempel Kode Undangan'),
                  hintText: AppText.tr(context, 'dfresto://invite?...'),
                  filled: true,
                  fillColor: t.surfaceSoft,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide(color: t.border),
                  ),
                ),
                maxLines: 2,
                style: const TextStyle(fontSize: 12.5),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () {
              final token = tokenController.text.trim();
              Navigator.pop(dialogCtx);
              if (token.isNotEmpty) {
                _processInvitationToken(token);
              }
            },
            child: const Text('Gunakan Kode'),
          ),
        ],
      ),
    );
  }

  Future<void> _processInvitationToken(String token) async {
    setState(() {
      _isLoading = true;
      _errorMsg = null;
    });
    try {
      final parsed = InvitationService.parseToken(token);
      if (parsed == null) {
        throw Exception('Format kode undangan tidak dikenali.');
      }
      final user = await InvitationService.acceptInvitation(token);
      AuthService.instance.login(user);
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMsg = e.toString().replaceAll('Exception: ', '');
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: ListenableBuilder(
        listenable: LocalDbService.instance,
        builder: (context, _) {
          final isOwnerDev = DeviceRoleService.instance.isOwnerDevice();
          // Jika BUKAN device owner (perangkat kasir atau kloning), langsung
          // tampilkan layar login PIN kasir mandiri
          if (!isOwnerDev) {
            return const CashierPinLoginScreen(isStandalone: true);
          }

          final t = context.appTokens;
          final db = LocalDbService.instance;
          final canUseDefault = db.canUseDefaultCredentials;
          final isProvisioned = db.isDeviceProvisioned;
          final kbOpen = MediaQuery.of(context).viewInsets.bottom > 0;

          return Scaffold(
            backgroundColor: t.background,
            resizeToAvoidBottomInset: true,
            body: LayoutBuilder(
              builder: (context, constraints) {
                final lockScroll = !kbOpen && constraints.maxHeight >= 640;
                return SingleChildScrollView(
                  physics: lockScroll
                      ? const NeverScrollableScrollPhysics()
                      : const ClampingScrollPhysics(),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: constraints.maxHeight,
                    ),
                    child: IntrinsicHeight(
                      child: Stack(
                        children: [
                          // Top Hero Background
                          Container(
                            height: 250,
                            width: double.infinity,
                            decoration: const BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  Color(0xFF991B1B),
                                  AppColors.primary,
                                  Color(0xFFE5383B),
                                ],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              borderRadius: BorderRadius.only(
                                bottomLeft: Radius.circular(36),
                                bottomRight: Radius.circular(36),
                              ),
                            ),
                          ),
                          // Decorative subtle circle
                          Positioned(
                            top: -40,
                            right: -30,
                            child: Container(
                              width: 150,
                              height: 150,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: Colors.white.withValues(alpha: 0.07),
                              ),
                            ),
                          ),

                          // Foreground Content
                          SafeArea(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 20,
                                vertical: 10,
                              ),
                              child: Column(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  // Top Brand Section
                                  Column(
                                    children: [
                                      if (db.isStorageLocked)
                                        Container(
                                          margin: const EdgeInsets.only(
                                              bottom: 10),
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 12,
                                            vertical: 8,
                                          ),
                                          decoration: BoxDecoration(
                                            color: t.dangerSoft,
                                            borderRadius:
                                                BorderRadius.circular(12),
                                            border: Border.all(
                                              color: t.danger.withValues(alpha: 0.5),
                                            ),
                                          ),
                                          child: Row(
                                            children: [
                                              Icon(
                                                Icons.lock_rounded,
                                                color: t.danger,
                                                size: 16,
                                              ),
                                              const SizedBox(width: 8),
                                              Expanded(
                                                child: Text(
                                                  'Kunci perangkat berbeda. Gunakan "Pulihkan Data" untuk membuka cadangan.',
                                                  style: TextStyle(
                                                    fontSize: 10.5,
                                                    fontWeight: FontWeight.w700,
                                                    color: t.dangerText,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      const SizedBox(height: 4),
                                      Container(
                                        width: 68,
                                        height: 68,
                                        padding: const EdgeInsets.all(4),
                                        decoration: BoxDecoration(
                                          color: t.surface,
                                          shape: BoxShape.circle,
                                          boxShadow: [
                                            BoxShadow(
                                              color: Colors.black
                                                  .withValues(alpha: 0.18),
                                              blurRadius: 16,
                                              offset: const Offset(0, 6),
                                            ),
                                          ],
                                        ),
                                        child: ClipOval(
                                          child: Image.asset(
                                            'assets/logo.png',
                                            fit: BoxFit.cover,
                                            errorBuilder: (_, _, _) =>
                                                Icon(
                                              Icons.restaurant_rounded,
                                              size: 34,
                                              color: t.primary,
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 10),
                                      const Text(
                                        "D'Fresto POS",
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 22,
                                          fontWeight: FontWeight.w900,
                                          letterSpacing: -0.5,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        'Sistem Kasir & Inventaris Outlet Fried Chicken',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          color: Colors.white
                                              .withValues(alpha: 0.88),
                                          fontSize: 12,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ],
                                  ),

                                  // Center Card Section
                                  Center(
                                    child: ConstrainedBox(
                                      constraints:
                                          const BoxConstraints(maxWidth: 420),
                                      child: Container(
                                        padding: const EdgeInsets.fromLTRB(
                                            20, 20, 20, 14),
                                        decoration: BoxDecoration(
                                          color: t.surface,
                                          borderRadius:
                                              BorderRadius.circular(24),
                                          border: Border.all(
                                            color: t.border,
                                          ),
                                          boxShadow: [
                                            BoxShadow(
                                              color: const Color(0xFF0F172A)
                                                  .withValues(alpha: t.isDark ? 0.35 : 0.08),
                                              blurRadius: 24,
                                              offset: const Offset(0, 10),
                                            ),
                                          ],
                                        ),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            // Default Owner Banner (ONLY when defaultOwner exists)
                                            if (canUseDefault)
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 12,
                                                  vertical: 9,
                                                ),
                                                margin: const EdgeInsets.only(
                                                    bottom: 12),
                                                decoration: BoxDecoration(
                                                  color: t.accentSoft,
                                                  borderRadius:
                                                      BorderRadius.circular(12),
                                                  border: Border.all(
                                                    color: t.accent
                                                        .withValues(alpha: 0.5),
                                                  ),
                                                ),
                                                child: Row(
                                                  children: [
                                                    Icon(
                                                      Icons
                                                          .verified_user_rounded,
                                                      color: t.warningText,
                                                      size: 16,
                                                    ),
                                                    const SizedBox(width: 8),
                                                    Expanded(
                                                      child: Text(
                                                        'Perangkat Baru • Akun Awal: owner / owner',
                                                        style: TextStyle(
                                                          fontWeight:
                                                              FontWeight.w700,
                                                          fontSize: 11.5,
                                                          color:
                                                              t.warningText,
                                                        ),
                                                      ),
                                                    ),
                                                    InkWell(
                                                      onTap: () {
                                                        _usernameController
                                                            .text = 'owner';
                                                        _passwordController
                                                            .text = 'owner';
                                                      },
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              6),
                                                      child: Container(
                                                        padding:
                                                            const EdgeInsets
                                                                .symmetric(
                                                          horizontal: 8,
                                                          vertical: 3,
                                                        ),
                                                        decoration:
                                                            BoxDecoration(
                                                          color: t.warningText
                                                              .withValues(
                                                                  alpha: 0.14),
                                                          borderRadius:
                                                              BorderRadius
                                                                  .circular(6),
                                                        ),
                                                        child: Text(
                                                          'Isi Otomatis',
                                                          style: TextStyle(
                                                            fontSize: 10.5,
                                                            fontWeight:
                                                                FontWeight.w800,
                                                            color: t.warningText,
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),

                                            // Error Banner
                                            if (_errorMsg != null)
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 12,
                                                  vertical: 9,
                                                ),
                                                margin: const EdgeInsets.only(
                                                    bottom: 12),
                                                decoration: BoxDecoration(
                                                  color: t.dangerSoft,
                                                  borderRadius:
                                                      BorderRadius.circular(12),
                                                  border: Border.all(
                                                    color: t.danger
                                                        .withValues(alpha: 0.4),
                                                  ),
                                                ),
                                                child: Row(
                                                  children: [
                                                    Icon(
                                                      Icons
                                                          .error_outline_rounded,
                                                      color: t.danger,
                                                      size: 16,
                                                    ),
                                                    const SizedBox(width: 8),
                                                    Expanded(
                                                      child: Text(
                                                        _errorMsg!,
                                                        style: TextStyle(
                                                          color:
                                                              t.danger,
                                                          fontSize: 11.5,
                                                          fontWeight:
                                                              FontWeight.w600,
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),

                                            // Username Input
                                            TextField(
                                              controller: _usernameController,
                                              textInputAction:
                                                  TextInputAction.next,
                                              onSubmitted: (_) =>
                                                  _passwordFocus.requestFocus(),
                                              style: TextStyle(
                                                fontSize: 14,
                                                fontWeight: FontWeight.w600,
                                                color: t.textDark,
                                              ),
                                              decoration: InputDecoration(
                                                labelText: AppText.tr(context, 'Username'),
                                                hintText: AppText.tr(context, 'Masukkan username'),
                                                isDense: true,
                                                prefixIcon: const Icon(
                                                  Icons.person_outline_rounded,
                                                  size: 20,
                                                ),
                                                filled: true,
                                                fillColor: t.surfaceSoft,
                                                contentPadding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 14,
                                                  vertical: 13,
                                                ),
                                                border: OutlineInputBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(14),
                                                  borderSide: BorderSide(
                                                    color: t.border,
                                                  ),
                                                ),
                                              ),
                                            ),
                                            const SizedBox(height: 10),

                                            // Password Input
                                            TextField(
                                              controller: _passwordController,
                                              focusNode: _passwordFocus,
                                              obscureText: _obscurePassword,
                                              textInputAction:
                                                  TextInputAction.done,
                                              onSubmitted: (_) =>
                                                  _handleLogin(),
                                              style: TextStyle(
                                                fontSize: 14,
                                                fontWeight: FontWeight.w600,
                                                color: t.textDark,
                                              ),
                                              decoration: InputDecoration(
                                                labelText: AppText.tr(context, 'Password'),
                                                hintText: AppText.tr(context, 'Masukkan password'),
                                                isDense: true,
                                                prefixIcon: const Icon(
                                                  Icons.lock_outline_rounded,
                                                  size: 20,
                                                ),
                                                suffixIcon: IconButton(
                                                  icon: Icon(
                                                    _obscurePassword
                                                        ? Icons
                                                            .visibility_outlined
                                                        : Icons
                                                            .visibility_off_outlined,
                                                    size: 19,
                                                  ),
                                                  onPressed: () => setState(
                                                    () => _obscurePassword =
                                                        !_obscurePassword,
                                                  ),
                                                ),
                                                filled: true,
                                                fillColor: t.surfaceSoft,
                                                contentPadding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 14,
                                                  vertical: 13,
                                                ),
                                                border: OutlineInputBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(14),
                                                  borderSide: BorderSide(
                                                    color: t.border,
                                                  ),
                                                ),
                                              ),
                                            ),
                                            const SizedBox(height: 14),

                                            // Primary CTA
                                            ElevatedButton(
                                              onPressed: _isLoading
                                                  ? null
                                                  : _handleLogin,
                                              style: ElevatedButton.styleFrom(
                                                backgroundColor:
                                                    AppColors.primary,
                                                foregroundColor: Colors.white,
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  vertical: 14,
                                                ),
                                                shape: RoundedRectangleBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(14),
                                                ),
                                                elevation: 0,
                                              ),
                                              child: _isLoading
                                                  ? const SizedBox(
                                                      height: 18,
                                                      width: 18,
                                                      child:
                                                          CircularProgressIndicator(
                                                        strokeWidth: 2,
                                                        color: Colors.white,
                                                      ),
                                                    )
                                                  : Text(
                                                      AppText.tr(context, 'Masuk ke Kasir'),
                                                      style: const TextStyle(
                                                        fontSize: 14.5,
                                                        fontWeight:
                                                            FontWeight.w800,
                                                        letterSpacing: 0.2,
                                                      ),
                                                    ),
                                            ),
                                            const SizedBox(height: 10),

                                            // Staff Invite QR Button
                                            OutlinedButton.icon(
                                              onPressed: _openInvitationDialog,
                                              icon: const Icon(
                                                Icons.qr_code_scanner_rounded,
                                                size: 17,
                                              ),
                                              label: const Text(
                                                'Masuk via Undangan Staf (QR / Link)',
                                                style: TextStyle(
                                                  fontSize: 12.5,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                              style: OutlinedButton.styleFrom(
                                                foregroundColor:
                                                    t.textDark,
                                                side: BorderSide(
                                                  color: t.border,
                                                ),
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  vertical: 12,
                                                ),
                                                shape: RoundedRectangleBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(14),
                                                ),
                                              ),
                                            ),
                                            const SizedBox(height: 6),

                                            // Kasir PIN Login Button
                                            OutlinedButton.icon(
                                              onPressed: () =>
                                                  Navigator.push(
                                                context,
                                                MaterialPageRoute(
                                                  builder: (_) =>
                                                      const CashierPinLoginScreen(),
                                                ),
                                              ),
                                              icon: const Icon(
                                                Icons.dialpad_rounded,
                                                size: 17,
                                              ),
                                              label: const Text(
                                                'Login PIN Kasir (6 digit)',
                                                style: TextStyle(
                                                  fontSize: 12.5,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                              style: OutlinedButton.styleFrom(
                                                foregroundColor:
                                                    t.adaptive(t.primary, t.primaryText),
                                                side: BorderSide(
                                                  color: t.primary
                                                      .withValues(alpha: 0.45),
                                                ),
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  vertical: 12,
                                                ),
                                                shape: RoundedRectangleBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(14),
                                                ),
                                              ),
                                            ),
                                            const SizedBox(height: 6),

                                            // Secondary Utility Links
                                            Row(
                                              children: [
                                                TextButton.icon(
                                                  onPressed: () =>
                                                      Navigator.push(
                                                    context,
                                                    MaterialPageRoute(
                                                      builder: (_) =>
                                                          const BackupRestoreScreen(
                                                        isPreLogin: true,
                                                      ),
                                                    ),
                                                  ),
                                                  icon: const Icon(
                                                    Icons
                                                        .restore_page_outlined,
                                                    size: 15,
                                                  ),
                                                  label: const Text(
                                                    'Pulihkan Data',
                                                    style: TextStyle(
                                                      fontSize: 11.5,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                    ),
                                                  ),
                                                  style: TextButton.styleFrom(
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                      horizontal: 6,
                                                      vertical: 4,
                                                    ),
                                                    visualDensity:
                                                        VisualDensity.compact,
                                                  ),
                                                ),
                                                const Spacer(),
                                                Flexible(
                                                  child: TextButton(
                                                    onPressed: () =>
                                                        Navigator.push(
                                                      context,
                                                      MaterialPageRoute(
                                                        builder: (_) =>
                                                            const ForgotCredentialsScreen(),
                                                      ),
                                                    ),
                                                    style: TextButton.styleFrom(
                                                      padding: const EdgeInsets
                                                          .symmetric(
                                                        horizontal: 6,
                                                        vertical: 4,
                                                      ),
                                                      visualDensity:
                                                          VisualDensity.compact,
                                                    ),
                                                    child: const Text(
                                                      'Lupa Username / Password? Bantuan Akses',
                                                      style: TextStyle(
                                                        fontSize: 11,
                                                        fontWeight:
                                                            FontWeight.w600,
                                                      ),
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),

                                  // Compact Security Pill Footer
                                  Padding(
                                    padding: const EdgeInsets.only(top: 6),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: isProvisioned
                                            ? t.successSoft
                                            : t.surface,
                                        borderRadius:
                                            BorderRadius.circular(999),
                                        border: Border.all(
                                          color: isProvisioned
                                              ? t.success
                                                  .withValues(alpha: 0.3)
                                              : t.border,
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            isProvisioned
                                                ? Icons.verified_user_rounded
                                                : Icons.info_outline_rounded,
                                            size: 12,
                                            color: isProvisioned
                                                ? t.success
                                                : t.textMuted,
                                          ),
                                          const SizedBox(width: 5),
                                          Text(
                                            isProvisioned
                                                ? AppText.tr(context, 'Perangkat Terproteksi')
                                                : AppText.tr(context, 'Perangkat Baru'),
                                            style: TextStyle(
                                              fontSize: 10,
                                              fontWeight: FontWeight.w700,
                                              color: isProvisioned
                                                  ? t.successText
                                                  : t.textMuted,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}
