import 'package:flutter/material.dart' hide Text;

import '../shared/text.dart';
import '../core/theme/app_theme_extension.dart';
import '../services/auth_service.dart';
import '../services/invitation_service.dart';
import '../services/local_db_service.dart';
import '../l10n/app_text.dart';
import 'backup_restore_screen.dart';
import 'invite_scan_screen.dart';

/// Modal / Halaman Login Owner Override
/// Dipakai saat Owner perlu masuk di HP kasir (device cookie berbeda).
/// Menerima kredensial username & password resmi akun Owner.
class OwnerOverrideLoginSheet extends StatefulWidget {
  const OwnerOverrideLoginSheet({super.key});

  @override
  State<OwnerOverrideLoginSheet> createState() =>
      _OwnerOverrideLoginSheetState();
}

class _OwnerOverrideLoginSheetState extends State<OwnerOverrideLoginSheet> {
  final _usernameCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _passwordFocus = FocusNode();
  bool _obscurePassword = true;
  bool _isLoading = false;
  String? _errorMsg;

  @override
  void dispose() {
    _usernameCtrl.dispose();
    _passwordCtrl.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  Future<void> _handleLogin() async {
    final username = _usernameCtrl.text.trim();
    final password = _passwordCtrl.text;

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
        setState(() {
          _isLoading = false;
          _errorMsg = 'Username atau password tidak sesuai';
        });
        return;
      }

      // Pastikan hanya role owner yang boleh menggunakan override ini
      if (user.role.toLowerCase() != 'owner') {
        setState(() {
          _isLoading = false;
          _errorMsg =
              'Akses khusus Owner. Staf/Kasir silakan gunakan PIN login.';
        });
        return;
      }

      if (mounted) {
        Navigator.of(context).pop(); // Tutup sheet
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
                'Jika Anda baru saja menerima link atau kode QR dari Owner, '
                'pindai langsung menggunakan kamera atau tempelkan kodenya di bawah.',
                style: TextStyle(
                  fontSize: 13,
                  color: t.textMuted,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: () async {
                  final scanned = await Navigator.push<String>(
                    context,
                    MaterialPageRoute(builder: (_) => const InviteScanScreen()),
                  );
                  if (scanned != null && scanned.isNotEmpty) {
                    tokenController.text = scanned;
                  }
                },
                icon: const Icon(Icons.qr_code_scanner_rounded, size: 20),
                label: const Text('Buka Pemindai QR Kamera'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: t.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(child: Divider(color: t.border)),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Text(
                      'ATAU TEMPEL TEKS',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        color: t.textMuted,
                      ),
                    ),
                  ),
                  Expanded(child: Divider(color: t.border)),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: tokenController,
                maxLines: 2,
                style: const TextStyle(fontSize: 12.5),
                decoration: InputDecoration(
                  hintText: AppText.tr(context, 'Tempel teks token DFRJOIN1-... di sini'),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  contentPadding: const EdgeInsets.all(12),
                ),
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
              final raw = tokenController.text.trim();
              if (raw.isNotEmpty) {
                Navigator.pop(dialogCtx);
                _processInvitationToken(raw);
              }
            },
            child: const Text('Terapkan'),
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
      if (mounted) {
        Navigator.of(context).pop();
      }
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
    final t = context.appTokens;
    return Container(
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.only(
        left: 24,
        right: 24,
        top: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            // Handle bar
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: t.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 18),

            // Title & Icon
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: t.primaryLight,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    Icons.admin_panel_settings_rounded,
                    color: t.adaptive(t.primary, t.primaryText),
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Login Khusus Owner',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: t.textDark,
                        ),
                      ),
                      Text(
                        'Masuk dengan username & password resmi Owner',
                        style: TextStyle(
                          fontSize: 12,
                          color: t.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),

            if (_errorMsg != null) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: t.dangerSoft,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: t.danger.withValues(alpha: 0.3),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.error_outline_rounded,
                      color: t.danger,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _errorMsg!,
                        style: TextStyle(
                          color: t.danger,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
            ],

            // Username
            TextField(
              controller: _usernameCtrl,
              autocorrect: false,
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(
                labelText: AppText.tr(context, 'Username Owner'),
                hintText: AppText.tr(context, 'owner'),
                prefixIcon: const Icon(Icons.person_rounded, size: 20),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
            const SizedBox(height: 12),

            // Password
            TextField(
              controller: _passwordCtrl,
              focusNode: _passwordFocus,
              obscureText: _obscurePassword,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _handleLogin(),
              decoration: InputDecoration(
                labelText: AppText.tr(context, 'Password Owner'),
                hintText: AppText.tr(context, '••••••••'),
                prefixIcon: const Icon(Icons.lock_rounded, size: 20),
                suffixIcon: IconButton(
                  icon: Icon(
                    _obscurePassword
                        ? Icons.visibility_rounded
                        : Icons.visibility_off_rounded,
                    size: 20,
                  ),
                  onPressed: () =>
                      setState(() => _obscurePassword = !_obscurePassword),
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
            const SizedBox(height: 18),

            // Submit Button
            ElevatedButton(
              onPressed: _isLoading ? null : _handleLogin,
              style: ElevatedButton.styleFrom(
                backgroundColor: t.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: _isLoading
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor:
                            AlwaysStoppedAnimation<Color>(Colors.white),
                      ),
                    )
                  : const Text(
                      'Masuk sebagai Owner',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
            ),
            const SizedBox(height: 10),

            // Opsi Tambahan: Pulihkan Data & Scan Undangan
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const BackupRestoreScreen(
                          isPreLogin: true,
                        ),
                      ),
                    ),
                    icon: const Icon(Icons.restore_page_outlined, size: 16),
                    label: const Text(
                      'Pulihkan Data',
                      style: TextStyle(fontSize: 11.5),
                    ),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _openInvitationDialog,
                    icon: const Icon(Icons.qr_code_scanner_rounded, size: 16),
                    label: const Text(
                      'Scan Undangan',
                      style: TextStyle(fontSize: 11.5),
                    ),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
