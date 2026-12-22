import 'package:flutter/material.dart' hide Text;

import '../shared/text.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../core/theme/app_theme_extension.dart';
import '../l10n/app_text.dart';
import '../models/models.dart';
import '../services/accessibility_service.dart';
import '../services/auth_service.dart';
import '../services/business_preset_service.dart';
import '../services/local_db_service.dart';
import '../services/locale_service.dart';
import '../services/receipt_service.dart';
import '../services/security_service.dart';
import '../services/theme_service.dart';
import '../widgets/accessibility_panel_sheet.dart';
import 'backup_restore_screen.dart';
import 'business_type_picker_screen.dart';
import 'owner_transfer_send_screen.dart';
import 'firebase_settings_screen.dart';

/// Halaman KHUSUS Pengaturan:
/// 1. Atur Database & Endpoint Firebase
/// 2. Backup & Restore Data
/// 3. Ganti Password & Kredensial Saya
/// 4. Info Perangkat & Status Keamanan
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _oldPassCtrl = TextEditingController();
  final _newPassCtrl = TextEditingController();
  final _confirmPassCtrl = TextEditingController();
  final _defaultOwnerUserCtrl = TextEditingController();
  final _defaultOwnerPassCtrl = TextEditingController();
  final _defaultOwnerPassConfirmCtrl = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _oldPassCtrl.dispose();
    _newPassCtrl.dispose();
    _confirmPassCtrl.dispose();
    _defaultOwnerUserCtrl.dispose();
    _defaultOwnerPassCtrl.dispose();
    _defaultOwnerPassConfirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _unlockDefaultOwner() async {
    final u = _defaultOwnerUserCtrl.text.trim().toLowerCase();
    final p = _defaultOwnerPassCtrl.text;
    final c = _defaultOwnerPassConfirmCtrl.text;

    if (u.isEmpty || p.isEmpty) {
      _snack('Username dan password baru wajib diisi.', isError: true);
      return;
    }
    if (u == 'owner' && p == 'owner') {
      _snack(
        'Username & password tidak boleh tetap "owner" / "owner"!',
        isError: true,
      );
      return;
    }
    if (p.length < 8) {
      _snack('Password baru minimal 8 karakter.', isError: true);
      return;
    }
    if (p != c) {
      _snack('Konfirmasi password tidak cocok.', isError: true);
      return;
    }

    try {
      await AuthService.instance.changeDefaultOwnerCredentials(
        newUsername: u,
        newPassword: p,
      );
      if (!mounted) return;
      _snack(
        'Kredensial owner berhasil diganti. Akses penuh & pembuatan role terbuka.',
      );
    } catch (e) {
      _snack(e.toString().replaceAll('Exception: ', ''), isError: true);
    }
  }

  void _openChangePasswordDialog() {
    _oldPassCtrl.clear();
    _newPassCtrl.clear();
    _confirmPassCtrl.clear();

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Row(
            children: [
              Icon(Icons.password_rounded, color: context.appTokens.adaptive(context.appTokens.primary, context.appTokens.primaryText)),
              const SizedBox(width: 8),
              const Text('Ganti Password Saya'),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: _oldPassCtrl,
                  obscureText: true,
                  decoration: InputDecoration(
                    labelText: AppText.tr(context, 'Password Saat Ini'),
                    prefixIcon: Icon(Icons.lock_outline_rounded),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _newPassCtrl,
                  obscureText: true,
                  decoration: InputDecoration(
                    labelText: AppText.tr(context, 'Password Baru (min. 4 karakter)'),
                    prefixIcon: Icon(Icons.key_rounded),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _confirmPassCtrl,
                  obscureText: true,
                  decoration: InputDecoration(
                    labelText: AppText.tr(context, 'Ulangi Password Baru'),
                    prefixIcon: Icon(Icons.verified_user_outlined),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Batal'),
            ),
            ElevatedButton(
              onPressed: _busy
                  ? null
                  : () async {
                      final oldP = _oldPassCtrl.text;
                      final newP = _newPassCtrl.text;
                      final confP = _confirmPassCtrl.text;

                      if (newP.length < 8) {
                        _snack(
                          'Password baru minimal 8 karakter.',
                          isError: true,
                        );
                        return;
                      }
                      if (newP != confP) {
                        _snack(
                          'Konfirmasi password tidak cocok.',
                          isError: true,
                        );
                        return;
                      }

                      final user = AuthService.instance.currentUser;
                      if (user == null) return;

                      // Verifikasi password lama (bisa melempar saat terkunci)
                      bool valid;
                      try {
                        valid = LocalDbService.instance.authenticate(
                              user.username,
                              oldP,
                            ) !=
                            null;
                      } catch (e) {
                        _snack(e.toString().replaceAll('Exception: ', ''),
                            isError: true);
                        return;
                      }
                      if (!valid) {
                        _snack('Password saat ini salah.', isError: true);
                        return;
                      }

                      setDlgState(() => _busy = true);
                      try {
                        final hashed = SecurityService.hashPassword(newP);
                        final updated = user.copyWith(
                          password: hashed,
                          mustChangeCredentials: false,
                        );
                        await LocalDbService.instance.updateUser(updated);
                        await SecurityService.provisionDevice();
                        AuthService.instance.refreshCurrentUser();

                        await LocalDbService.instance.logActivity(
                          action: 'update',
                          target: 'auth',
                          detail: 'Mengganti password akun sendiri',
                          actorId: user.id,
                          actorName: user.name,
                          actorRole: user.role,
                        );

                        if (ctx.mounted) Navigator.pop(ctx);
                        _snack('Password Anda berhasil diperbarui!');
                      } catch (e) {
                        _snack(
                          e.toString().replaceAll('Exception: ', ''),
                          isError: true,
                        );
                      } finally {
                        if (mounted) setDlgState(() => _busy = false);
                      }
                    },
              child: const Text('Simpan Password'),
            ),
          ],
        ),
      ),
    );
  }

  void _openDeleteAccountDialog() {
    final user = AuthService.instance.currentUser;
    if (user == null) return;

    final pCtrl = TextEditingController();
    bool obscure = true;
    String? errorText;

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (dialogCtx, setDlgState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              title: Row(
                children: [
                  Icon(Icons.warning_amber_rounded, color: context.appTokens.danger),
                  const SizedBox(width: 8),
                  const Text('Hapus Akun & Data'),
                ],
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Peringatan: Seluruh data lokal di perangkat ini (akun, menu, transaksi, dan riwayat) akan dihapus permanen.\n\nMasukkan password akun Anda untuk konfirmasi:',
                    style: TextStyle(fontSize: 13, height: 1.4),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: pCtrl,
                    obscureText: obscure,
                    decoration: InputDecoration(
                      labelText: AppText.trf(context, 'Password Akun (@{0})', [user.username]),
                      errorText: errorText,
                      border: const OutlineInputBorder(),
                      suffixIcon: IconButton(
                        icon: Icon(
                          obscure
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                        ),
                        onPressed: () => setDlgState(() => obscure = !obscure),
                      ),
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Batal'),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: context.appTokens.danger,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () async {
                    final enteredPassword = pCtrl.text;
                    if (enteredPassword.isEmpty) {
                      setDlgState(() => errorText = 'Password wajib diisi');
                      return;
                    }

                    final verified = LocalDbService.instance.authenticate(
                      user.username,
                      enteredPassword,
                    );
                    if (verified == null) {
                      setDlgState(() => errorText = 'Password salah!');
                      return;
                    }

                    Navigator.pop(ctx);
                    await LocalDbService.instance.wipeAllLocalData();
                    AuthService.instance.logout();
                  },
                  child: const Text('Hapus & Reset Total'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _openPhotoStorageDialog() async {
    final cfg = LocalDbService.instance.config;
    final urlCtrl = TextEditingController(text: cfg.photoStorageUrl);
    final keyCtrl = TextEditingController(text: cfg.photoStorageKey);
    final bucketCtrl = TextEditingController(text: cfg.photoStorageBucket);
    var kind = cfg.photoStorageKind;
    if (!const ['supabase', 's3', 'r2', 'custom'].contains(kind)) {
      kind = 'supabase';
    }

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(
            children: [
              Icon(Icons.cloud_upload_outlined, color: context.appTokens.adaptive(context.appTokens.primary, context.appTokens.primaryText)),
              const SizedBox(width: 8),
              const Expanded(child: Text('Storage Foto Menu')),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Opsional. Tanpa ini foto tetap bisa dipakai, tapi hanya '
                  'tampil di perangkat ini dan memakai penyimpanan lokal.\n\n'
                  'Dengan storage cloud, foto ikut tampil di HP kasir. '
                  'Bucket/prefix harus bisa dibaca publik.',
                  style: TextStyle(fontSize: 12.5, height: 1.45),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ('supabase', 'Supabase'),
                    ('s3', 'S3 / R2 / MinIO'),
                    ('custom', 'URL Sendiri'),
                  ]
                      .map((e) => ChoiceChip(
                            label: Text(e.$2),
                            selected: kind == e.$1,
                            onSelected: (_) => setD(() => kind = e.$1),
                          ))
                      .toList(),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: urlCtrl,
                  decoration: InputDecoration(
                    labelText: AppText.tr(context, 'URL Dasar'),
                    hintText: kind == 'supabase'
                        ? 'https://xxxx.supabase.co'
                        : 'https://cdn.domain-anda.com',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: keyCtrl,
                  decoration: InputDecoration(
                    labelText: AppText.tr(context, 'Kunci Akses'),
                    hintText: kind == 'supabase' ? 'anon key' : 'token Bearer',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: bucketCtrl,
                  decoration: InputDecoration(
                    labelText: kind == 'supabase'
                        ? AppText.tr(context, 'Nama Bucket')
                        : AppText.tr(context, 'Path/Prefix'),
                    hintText: AppText.tr(context, 'menu-photos'),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  kind == 'supabase'
                      ? 'Unggahan: PUT /storage/v1/object/<bucket>/<file>'
                      : 'Unggahan: PUT <URL Dasar>/<Path>/<file>. '
                          'Butuh endpoint yang menerima PUT langsung.',
                  style: TextStyle(
                      fontSize: 10.5, color: context.appTokens.textMuted),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Batal'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );
    if (saved != true || !mounted) return;
    await LocalDbService.instance.saveConfig(cfg.copyWith(
      photoStorageUrl: urlCtrl.text.trim(),
      photoStorageKey: keyCtrl.text.trim(),
      photoStorageBucket:
          bucketCtrl.text.trim().isEmpty ? 'menu-photos' : bucketCtrl.text.trim(),
      photoStorageKind: kind,
    ));
    if (mounted) _snack('Pengaturan storage foto disimpan.');
  }

  /// Minta Kunci Darurat lalu buka layar QR pindah-owner.
  Future<void> _startOwnerTransfer() async {
    final db = LocalDbService.instance;
    if (AuthService.instance.currentUser?.role.toLowerCase() != 'owner') {
      _snack('Hanya akun Owner yang bisa memindahkan perangkat.',
          isError: true);
      return;
    }
    if (!db.hasSecurityRecovery) {
      _snack(
        'Atur Kunci Darurat dulu di menu Keamanan sebelum pindah perangkat.',
        isError: true,
      );
      return;
    }
    final ctrl = TextEditingController();
    final key = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Icon(Icons.key_rounded, color: context.appTokens.adaptive(context.appTokens.primary, context.appTokens.primaryText)),
            const SizedBox(width: 8),
            const Text('Kunci Darurat'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Masukkan Kunci Darurat Anda. Kunci ini mengunci QR yang tampil '
              'dan dipakai lagi di HP baru untuk membuka data.',
              style: TextStyle(fontSize: 12.5, height: 1.4),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              autofocus: true,
              style: const TextStyle(
                fontFamily: 'monospace',
                fontWeight: FontWeight.w700,
                letterSpacing: 1.2,
              ),
              decoration: InputDecoration(
                hintText: AppText.tr(context, 'DFR-XXXX-XXXX-XXXX-XXXX'),
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(null),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(ctrl.text.trim()),
            child: const Text('Tampilkan QR'),
          ),
        ],
      ),
    );
    if (key == null || key.isEmpty || !mounted) return;

    try {
      await db.verifyRecoveryKeyOnly(key);
    } catch (e) {
      if (!mounted) return;
      _snack(e.toString().replaceAll('Exception: ', ''), isError: true);
      return;
    }
    if (!mounted) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => OwnerTransferSendScreen(recoveryKey: key),
      ),
    );
  }

  Future<void> _showAboutAppDialog() async {
    final info = await PackageInfo.fromPlatform();
    if (!mounted) return;
    showAboutDialog(
      context: context,
      applicationName: "D'Fresto POS",
      applicationVersion: '${info.version}+${info.buildNumber}',
      applicationIcon: Icon(
        Icons.storefront_rounded,
        size: 36,
        color: context.appTokens.adaptive(context.appTokens.primary, context.appTokens.primaryText),
      ),
      children: const [
        Text(
          'Aplikasi kasir & manajemen stok offline-first dengan dukungan mode gelap, lokalisasi ID/EN, dan sinkronisasi Firebase.',
        ),
      ],
    );
  }

  Future<void> _openDeleteOwnAccountDialog() async {
    final user = AuthService.instance.currentUser;
    if (user == null) return;
    if (user.role.toLowerCase() == 'owner') {
      final owners = LocalDbService.instance.users
          .where((u) => u.role.toLowerCase() == 'owner')
          .length;
      if (owners <= 1) {
        _snack(
          'Akun Owner terakhir tidak bisa dihapus agar toko tidak terkunci. Gunakan "Hapus Akun & Data (Reset Total)" jika ingin mereset perangkat.',
          isError: true,
        );
        return;
      }
    }

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Hapus Akun Saya?'),
        content: Text(AppText.trf(context, 'Akun @{0} akan dihapus permanen. Catatan transaksi yang sudah dibuat tidak otomatis terhapus.', [user.username]),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: context.appTokens.danger),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hapus Akun'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await LocalDbService.instance.deleteUser(
        user.id,
        actorId: user.id,
        actorName: user.name,
        actorRole: user.role,
      );
      AuthService.instance.logout();
    } catch (e) {
      if (mounted) {
        _snack(e.toString().replaceAll('Exception: ', ''), isError: true);
      }
    }
  }

  void _snack(String msg, {bool isError = false}) {
    final t = context.appTokens;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: isError ? t.danger : t.charcoal,
        content: Text(msg, style: const TextStyle(color: Colors.white)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        LocalDbService.instance,
        AuthService.instance,
      ]),
      builder: (context, _) {
        final t = context.appTokens;
        final primaryIcon = t.adaptive(t.primary, t.primaryText);
        final skyIcon = t.adaptive(const Color(0xFF0284C7), const Color(0xFF38BDF8));
        final user = AuthService.instance.currentUser;
        final db = LocalDbService.instance;
        final cfg = db.config;
        final cookie = SecurityService.readDeviceCookie();
        final canSync = user?.hasPermission(AppPermission.syncConfig) ?? false;

        return Scaffold(
          backgroundColor: Theme.of(context).scaffoldBackgroundColor,
          body: ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 100),
            children: [
              if (AuthService.instance.mustChangeDefaultCredentials) ...[
                _buildMandatoryCredentialCard(),
                const SizedBox(height: 18),
              ],
              // User profile banner
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF1E293B), Color(0xFF0F172A)],
                  ),
                  borderRadius: BorderRadius.circular(20),
                  border: t.isDark ? Border.all(color: t.border) : null,
                ),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 26,
                      backgroundColor: user?.role == 'owner'
                          ? t.primary
                          : const Color(0xFF334155),
                      child: Text(
                        (user?.name.isNotEmpty == true ? user!.name[0] : 'U')
                            .toUpperCase(),
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(
                                user?.name ?? 'Pengguna',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: user?.role == 'owner'
                                      ? t.primary
                                      : Colors.white24,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  (user?.role ?? '').toUpperCase(),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(AppText.trf(context, '@{0}', [user?.username]),
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),

              // Section: Profil Usaha
              if (AuthService.instance.currentUser?.role == 'owner') ...[
                _sectionTitle('Profil Usaha & Template'),
                Card(
                  child: ListTile(
                    leading: Icon(
                      Icons.storefront_rounded,
                      color: primaryIcon,
                    ),
                    title: const Text(
                      'Jenis Usaha & Template Menu',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(AppText.trf(context, 'Aktif: {0}. Ketuk untuk ubah.', [BusinessPresetService.instance.getBusinessType() == BusinessType.fnb ? "Resto / Kafe (F&B)" : "Campuran (Resto + Toko)"]),
                      style: const TextStyle(fontSize: 12),
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => const BusinessTypePickerScreen(
                            isSettingsMode: true,
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 22),
              ],

              // Section: Keamanan Akun
              _sectionTitle(AppText.tr(context, 'Akun & Keamanan')),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: Icon(
                        Icons.password_rounded,
                        color: primaryIcon,
                      ),
                      title: Text(
                        AppText.tr(context, 'Ganti Password Akun Saya'),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        AppText.tr(context, 'Ubah password login Anda saat ini.'),
                        style: const TextStyle(fontSize: 12),
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: _openChangePasswordDialog,
                    ),
                    const Divider(height: 1),
                    if (AuthService.instance.currentUser?.role == 'owner')
                      ListTile(
                        leading: Icon(
                          Icons.delete_forever_rounded,
                          color: t.danger,
                        ),
                        title: Text(
                          AppText.tr(context, 'Hapus Akun & Data'),
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: t.danger,
                          ),
                        ),
                        subtitle: Text(
                          AppText.tr(context, 'Hapus akun ini secara permanen'),
                          style: const TextStyle(fontSize: 12),
                        ),
                        trailing: Icon(
                          Icons.chevron_right_rounded,
                          color: t.danger,
                        ),
                        onTap: _openDeleteAccountDialog,
                      )
                    else
                      ListTile(
                        leading: Icon(
                          Icons.person_remove_rounded,
                          color: t.danger,
                        ),
                        title: Text(
                          AppText.tr(context, 'Hapus Akun & Data'),
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: t.danger,
                          ),
                        ),
                        subtitle: Text(
                          AppText.tr(context, 'Hapus akun ini secara permanen'),
                          style: const TextStyle(fontSize: 12),
                        ),
                        trailing: Icon(
                          Icons.chevron_right_rounded,
                          color: t.danger,
                        ),
                        onTap: _openDeleteOwnAccountDialog,
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // Section: Metode Pembayaran
              if (user?.role.toLowerCase() == 'owner' ||
                  (user?.hasPermission(AppPermission.syncConfig) ?? false)) ...[
                _sectionTitle('Metode Pembayaran'),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Pilih metode yang tampil di layar kasir. Minimal satu '
                          'harus aktif.',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: t.textMuted,
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final m in const [
                              'Tunai',
                              'QRIS',
                              'Transfer',
                              'Debit',
                              'E-Wallet',
                            ])
                              FilterChip(
                                label: Text(m),
                                selected: cfg.activePaymentMethods.contains(m),
                                onSelected: (on) async {
                                  final next =
                                      List<String>.from(cfg.activePaymentMethods);
                                  if (on) {
                                    if (!next.contains(m)) next.add(m);
                                  } else {
                                    if (next.length == 1) {
                                      _snack(
                                        'Minimal satu metode pembayaran harus aktif.',
                                        isError: true,
                                      );
                                      return;
                                    }
                                    next.remove(m);
                                  }
                                  await db
                                      .saveConfig(cfg.copyWith(activePaymentMethods: next));
                                },
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),
              ],

              // Section: Database & Sinkronisasi
              _sectionTitle('Penyimpanan & Database Cloud'),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: Icon(
                        cfg.isOnlineEnabled
                            ? Icons.cloud_done_rounded
                            : Icons.storage_rounded,
                        color: cfg.isOnlineEnabled
                            ? t.success
                            : t.warning,
                      ),
                      title: const Text(
                        'Atur Database & Endpoint Firebase',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        cfg.isOnlineEnabled
                            ? 'Online • Firebase: ${cfg.projectId.isNotEmpty ? cfg.projectId : cfg.customEndpoint}'
                            : 'Lokal (Offline) • Semua data disimpan di HP ini',
                        style: const TextStyle(fontSize: 12),
                      ),
                      trailing: canSync
                          ? const Icon(Icons.chevron_right_rounded)
                          : Icon(
                              Icons.lock_outline_rounded,
                              size: 18,
                              color: t.textLight,
                            ),
                      onTap: canSync
                          ? () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => const FirebaseSettingsScreen(),
                              ),
                            )
                          : () => _snack(
                              'Akun Anda tidak memiliki hak akses pengaturan database.',
                              isError: true,
                            ),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: Icon(
                        cfg.hasPhotoStorage
                            ? Icons.image_rounded
                            : Icons.broken_image_outlined,
                        color: cfg.hasPhotoStorage
                            ? t.success
                            : t.textMuted,
                      ),
                      title: const Text('Storage Foto Menu',
                          style: TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Text(
                        cfg.hasPhotoStorage
                            ? 'Aktif • foto ikut tampil di HP kasir'
                            : 'Belum aktif • foto hanya di perangkat ini',
                        style: const TextStyle(fontSize: 12),
                      ),
                      trailing: canSync
                          ? const Icon(Icons.chevron_right_rounded)
                          : Icon(
                              Icons.lock_outline_rounded,
                              size: 18,
                              color: t.textLight,
                            ),
                      onTap: canSync
                          ? _openPhotoStorageDialog
                          : () => _snack(
                              'Akun Anda tidak memiliki hak akses storage foto.',
                              isError: true,
                            ),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: Icon(
                        Icons.phone_iphone_rounded,
                        color: skyIcon,
                      ),
                      title: const Text(
                        'Pindahkan Owner ke HP Baru',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: const Text(
                        'QR dinamis + Kunci Darurat. Seluruh data ikut pindah, tanpa file backup.',
                        style: TextStyle(fontSize: 12),
                      ),
                      trailing: canSync
                          ? const Icon(Icons.chevron_right_rounded)
                          : Icon(
                              Icons.lock_outline_rounded,
                              size: 18,
                              color: t.textLight,
                            ),
                      onTap: canSync
                          ? _startOwnerTransfer
                          : () => _snack(
                              'Akun Anda tidak memiliki hak akses pemindahan owner.',
                              isError: true,
                            ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // Section: Tampilan & Bahasa (Modul 10 & 11)
              _sectionTitle(AppText.tr(context, 'Tampilan & Bahasa')),
              Card(
                child: Column(
                  children: [
                    ValueListenableBuilder<ThemeMode>(
                      valueListenable: ThemeService.mode,
                      builder: (context, mode, _) => SwitchListTile(
                        secondary: Icon(
                          mode == ThemeMode.dark
                              ? Icons.dark_mode_rounded
                              : Icons.light_mode_rounded,
                          color: primaryIcon,
                        ),
                        title: Text(
                          AppText.tr(context, 'Mode Gelap'),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          AppText.tr(context, 'Gunakan tema gelap agar nyaman di kondisi redup'),
                          style: const TextStyle(fontSize: 12),
                        ),
                        value: mode == ThemeMode.dark,
                        onChanged: (v) => ThemeService.setDark(v),
                      ),
                    ),
                    const Divider(height: 1),
                    ValueListenableBuilder<Locale>(
                      valueListenable: LocaleService.locale,
                      builder: (context, loc, _) => ListTile(
                        leading: Icon(
                          Icons.language_rounded,
                          color: t.info,
                        ),
                        title: Text(
                          AppText.tr(context, 'Bahasa Aplikasi'),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          AppText.tr(context, 'Pilih bahasa antarmuka (Indonesia / English)'),
                          style: const TextStyle(fontSize: 12),
                        ),
                        trailing: DropdownButton<String>(
                          value: loc.languageCode,
                          underline: const SizedBox.shrink(),
                          items: const [
                            DropdownMenuItem(
                              value: 'id',
                              child: Text('Indonesia'),
                            ),
                            DropdownMenuItem(
                              value: 'en',
                              child: Text('English'),
                            ),
                          ],
                          onChanged: (v) {
                            if (v != null) LocaleService.update(v);
                          },
                        ),
                      ),
                    ),
                    const Divider(height: 1),
                    ListenableBuilder(
                      listenable: AccessibilityService.instance,
                      builder: (context, _) {
                        final a11y = AccessibilityService.instance.state;
                        return ListTile(
                          leading: Icon(
                            Icons.accessibility_new_rounded,
                            color: primaryIcon,
                          ),
                          title: Text(
                            AppText.tr(context, 'Aksesibilitas Disabilitas'),
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(
                            a11y.hasAnyActive
                                ? AppText.trf(
                                    context,
                                    '{0} fitur disabilitas aktif',
                                    [a11y.activeCount],
                                  )
                                : AppText.tr(
                                    context,
                                    'Ukuran teks, kontras tinggi, monokrom, dan pembaca suara',
                                  ),
                            style: const TextStyle(fontSize: 12),
                          ),
                          trailing: const Icon(Icons.chevron_right_rounded),
                          onTap: () => AccessibilityPanelSheet.show(context),
                        );
                      },
                    ),
                    const Divider(height: 1),
                    ListenableBuilder(
                      listenable: ReceiptService.instance,
                      builder: (context, _) {
                        final rcfg = ReceiptService.instance.config;
                        return ListTile(
                          leading: Icon(
                            Icons.receipt_long_rounded,
                            color: primaryIcon,
                          ),
                          title: Text(
                            AppText.tr(context, 'Identitas Struk'),
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(
                            rcfg.address.isNotEmpty
                                ? '${rcfg.storeName} · ${rcfg.address}'
                                : rcfg.storeName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12),
                          ),
                          trailing: const Icon(Icons.chevron_right_rounded),
                          onTap: _showReceiptConfigDialog,
                        );
                      },
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: Icon(
                        Icons.info_outline_rounded,
                        color: t.textMuted,
                      ),
                      title: Text(
                        AppText.tr(context, 'Tentang Aplikasi'),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        AppText.tr(context, 'Versi, lisensi, dan informasi pengembang'),
                        style: const TextStyle(fontSize: 12),
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: _showAboutAppDialog,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // Section: Backup & Restore
              _sectionTitle('Backup & Keamanan Data'),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: Icon(
                        Icons.archive_rounded,
                        color: skyIcon,
                      ),
                      title: const Text(
                        'Cadangkan Data Toko (Backup .zip)',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: const Text(
                        'Simpan akun, menu, dan transaksi ke file .zip untuk cadangan atau pindah ke HP baru.',
                        style: TextStyle(fontSize: 12),
                      ),
                      trailing: canSync
                          ? const Icon(Icons.chevron_right_rounded)
                          : Icon(
                              Icons.lock_outline_rounded,
                              size: 18,
                              color: t.textLight,
                            ),
                      onTap: canSync
                          ? () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => const BackupRestoreScreen(),
                              ),
                            )
                          : () => _snack(
                              'Akun Anda tidak memiliki hak akses untuk mencadangkan data.',
                              isError: true,
                            ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // Section: Info Perangkat & Sistem
              _sectionTitle(AppText.tr(context, 'Informasi Perangkat & Keamanan')),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _infoRow(
                        AppText.tr(context, 'Antrean Sync Lokal'),
                        AppText.trf(context, '{0} perubahan menunggu dikirim ke cloud', [db.pendingSyncCount]),
                      ),
                      const Divider(height: 16),
                      FutureBuilder<PackageInfo>(
                        future: PackageInfo.fromPlatform(),
                        builder: (_, snap) => _infoRow(
                          AppText.tr(context, 'Versi Aplikasi'),
                          snap.hasData
                              ? '${snap.data!.version}+${snap.data!.buildNumber}'
                              : '-',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 26),

              // Logout Button
              SizedBox(
                height: 52,
                child: OutlinedButton.icon(
                  onPressed: () => AuthService.instance.logout(),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: t.danger,
                    side: BorderSide(color: t.danger, width: 1.4),
                  ),
                  icon: const Icon(Icons.logout_rounded),
                  label: Text(AppText.tr(context, 'Keluar dari Akun (Logout)')),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _showReceiptConfigDialog() async {
    final current = ReceiptService.instance.config;
    final nameCtrl = TextEditingController(text: current.storeName);
    final addrCtrl = TextEditingController(text: current.address);
    final phoneCtrl = TextEditingController(text: current.phone);
    final footerCtrl = TextEditingController(text: current.footer);

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(AppText.tr(ctx, 'Identitas Struk')),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                AppText.tr(
                  ctx,
                  'Atur nama gerai, alamat, nomor telepon, dan pesan penutup pada struk.',
                ),
                style: TextStyle(fontSize: 12.5, color: ctx.appTokens.textMuted),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: nameCtrl,
                decoration: InputDecoration(
                  labelText: AppText.tr(ctx, 'Nama Toko / Gerai'),
                  hintText: "D'Fresto POS",
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: addrCtrl,
                maxLines: 2,
                decoration: InputDecoration(
                  labelText: AppText.tr(ctx, 'Alamat (opsional)'),
                  hintText: AppText.tr(ctx, 'Jl. Contoh No. 1, Kota'),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: phoneCtrl,
                keyboardType: TextInputType.phone,
                decoration: InputDecoration(
                  labelText: AppText.tr(ctx, 'No. Telepon (opsional)'),
                  hintText: '08xxxxxxxxxx',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: footerCtrl,
                maxLines: 2,
                decoration: InputDecoration(
                  labelText: AppText.tr(ctx, 'Pesan Footer Struk'),
                  hintText: AppText.tr(ctx, 'Terima kasih atas kunjungan Anda.'),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              nameCtrl.text = const ReceiptConfig().storeName;
              addrCtrl.clear();
              phoneCtrl.clear();
              footerCtrl.text = const ReceiptConfig().footer;
            },
            child: Text(AppText.tr(ctx, 'Reset')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(AppText.tr(ctx, 'Batal')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(AppText.tr(ctx, 'Simpan')),
          ),
        ],
      ),
    );

    if (saved == true) {
      await ReceiptService.instance.saveConfig(
        ReceiptConfig(
          storeName: nameCtrl.text,
          address: addrCtrl.text,
          phone: phoneCtrl.text,
          footer: footerCtrl.text,
        ),
      );
      if (mounted) _snack(AppText.tr(context, 'Identitas struk disimpan.'));
    }

    nameCtrl.dispose();
    addrCtrl.dispose();
    phoneCtrl.dispose();
    footerCtrl.dispose();
  }

  Widget _buildMandatoryCredentialCard() {
    final t = context.appTokens;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: t.warning, width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: t.warningSoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.lock_reset_rounded,
                  color: t.warning,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Wajib Ganti Username & Password Default',
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 15.5,
                        color: t.textDark,
                      ),
                    ),
                    Text(
                      'Anda masih memakai "owner" / "owner". Ganti sekarang sebelum membuat akun & role staf.',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: t.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _defaultOwnerUserCtrl,
            decoration: InputDecoration(
              labelText: AppText.tr(context, 'Username Owner Baru'),
              hintText: AppText.tr(context, 'Contoh: syahid_owner'),
              prefixIcon: Icon(Icons.person_outline_rounded),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _defaultOwnerPassCtrl,
            obscureText: true,
            decoration: InputDecoration(
              labelText: AppText.tr(context, 'Password Owner Baru'),
              hintText: AppText.tr(context, 'Minimal 4 karakter, jangan "owner"'),
              prefixIcon: Icon(Icons.lock_outline_rounded),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _defaultOwnerPassConfirmCtrl,
            obscureText: true,
            decoration: InputDecoration(
              labelText: AppText.tr(context, 'Ulangi Password Baru'),
              prefixIcon: Icon(Icons.verified_user_outlined),
            ),
          ),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            onPressed: _unlockDefaultOwner,
            icon: const Icon(Icons.check_circle_outline_rounded),
            label: const Text('Simpan Kredensial Owner & Buka Akses'),
          ),
        ],
      ),
    );
  }

  Widget _sectionTitle(String title) {
    final t = context.appTokens;
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w800,
          color: t.textMuted,
          letterSpacing: 0.2,
        ),
      ),
    );
  }

  Widget _infoRow(String label, String value, {Color? color}) {
    final t = context.appTokens;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 130,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: t.textMuted,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: color ?? t.textDark,
            ),
          ),
        ),
      ],
    );
  }
}
