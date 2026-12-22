import 'package:flutter/material.dart' hide Text;

import '../shared/text.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../core/theme/app_theme_extension.dart';
import '../models/models.dart';
import '../services/auth_service.dart';
import '../services/invitation_service.dart';
import '../services/local_db_service.dart';
import '../services/security_service.dart';
import '../l10n/app_text.dart';
import '../theme/app_theme.dart';

/// Halaman Khusus Akun & Hak Akses yang menyatu dengan Log Aktivitas Tim.
class UsersScreen extends StatefulWidget {
  final VoidCallback? onGoToSettings;
  final int initialTabIndex;

  const UsersScreen({
    super.key,
    this.onGoToSettings,
    this.initialTabIndex = 0,
  });

  @override
  State<UsersScreen> createState() => _UsersScreenState();
}

class _UsersScreenState extends State<UsersScreen> {
  String _logFilter = 'Semua';

  void _snack(String msg, {bool isError = false}) {
    final t = context.appTokens;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: isError ? t.danger : t.charcoal,
        content: Text(msg, style: const TextStyle(color: Colors.white)),
      ),
    );
  }

  void _openUserForm({AppUser? existing}) {
    final me = AuthService.instance.currentUser;
    // Tanpa izin kelola akun (mis. pemegang izin audit saja) form read-only.
    if (!(me?.hasPermission(AppPermission.users) ?? false)) {
      _snack('Akun Anda hanya bisa melihat daftar akun.', isError: true);
      return;
    }
    if (AuthService.instance.mustChangeDefaultCredentials) {
      _snack(
        'Wajib ganti username & password default "owner" terlebih dahulu!',
        isError: true,
      );
      return;
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _UserFormSheet(existing: existing),
    );
  }

  void _showInviteDialog(AppUser user) {
    final cfg = LocalDbService.instance.config;
    final token = InvitationService.createToken(user: user, config: cfg);
    final waText = 'Halo ${user.name},\n'
        'Silakan buka aplikasi D\'Fresto POS di HP Anda dan gunakan token berikut untuk langsung masuk sebagai ${user.role.toUpperCase()}:\n\n'
        '$token';

    final t = context.appTokens;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Icon(Icons.qr_code_2_rounded, color: t.adaptive(t.primary, t.primaryText)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(AppText.trf(context, 'Undangan Akses: @{0}', [user.username]),
                style: const TextStyle(fontSize: 16),
              ),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Karyawan cukup scan QR code ini dari layar login HP mereka, atau kirimkan tautan lewat WhatsApp.',
                style: TextStyle(fontSize: 12.5, color: t.textMuted),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),

              // Kartu QR
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: t.border),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.05),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: SizedBox(
                  width: 200,
                  height: 200,
                  child: QrImageView(
                    data: token,
                    version: QrVersions.auto,
                    size: 200,
                    gapless: true,
                  ),
                ),
              ),
              const SizedBox(height: 12),

              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: t.primaryLight,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(AppText.trf(context, '{0} • {1}', [user.role.toUpperCase(), user.name]),
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: t.adaptive(t.primary, t.primaryText),
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // Tombol Salin Pesan WA
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF16A34A),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: waText));
                    Navigator.pop(ctx);
                    _snack('Pesan undangan WhatsApp disalin ke clipboard!');
                  },
                  icon: const Icon(Icons.share_rounded, size: 18),
                  label: const Text('Salin Pesan WhatsApp'),
                ),
              ),
              const SizedBox(height: 6),

              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: token));
                    Navigator.pop(ctx);
                    _snack('Kode token undangan disalin!');
                  },
                  icon: const Icon(Icons.copy_rounded, size: 16),
                  label: const Text('Salin Kode Token Saja'),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Tutup'),
          ),
        ],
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
        final mustChange = AuthService.instance.mustChangeDefaultCredentials;
        final users = LocalDbService.instance.users;
        final logs = LocalDbService.instance.activityLogs;

        final currentUser = AuthService.instance.currentUser;
        final canSeeAudit =
            currentUser?.hasPermission(AppPermission.audit) ?? false;
        // Layar ini bisa dibuka dari pintasan "Akun & Log" hanya dengan izin
        // audit. Tanpa izin kelola akun, daftar akun harus read-only.
        final canManage =
            currentUser?.hasPermission(AppPermission.users) ?? false;
        final tabCount = canSeeAudit ? 2 : 1;

        final t = context.appTokens;
        return DefaultTabController(
          initialIndex: (canSeeAudit && widget.initialTabIndex == 1) ? 1 : 0,
          length: tabCount,
          child: Scaffold(
            backgroundColor: t.background,
            appBar: PreferredSize(
              preferredSize: const Size.fromHeight(48),
              child: Container(
                color: t.surface,
                child: TabBar(
                  labelColor: t.adaptive(t.primary, t.primaryText),
                  unselectedLabelColor: t.textMuted,
                  indicatorColor: t.primary,
                  tabs: [
                    const Tab(
                      icon: Icon(Icons.manage_accounts_rounded, size: 20),
                      text: 'Akun & Role',
                    ),
                    if (canSeeAudit)
                      const Tab(
                        icon: Icon(Icons.history_rounded, size: 20),
                        text: 'Log Aktivitas',
                      ),
                  ],
                ),
              ),
            ),
            body: TabBarView(
              children: [
                _buildAccountsTab(mustChange, users, canManage),
                if (canSeeAudit) _buildAuditLogTab(logs),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildAccountsTab(
      bool mustChange, List<AppUser> users, bool canManage) {
    final t = context.appTokens;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 100),
      children: [
        if (mustChange)
          _buildMandatoryCredentialCard()
        else
          _buildUnlockedHeaderCard(),
        const SizedBox(height: 18),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(AppText.trf(context, 'Daftar Akun Tim ({0})', [users.length]),
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: t.textDark,
              ),
            ),
            if (!mustChange && canManage)
              ElevatedButton.icon(
                onPressed: () => _openUserForm(),
                style: ElevatedButton.styleFrom(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
                label: const Text('Buat Akun'),
              ),
          ],
        ),
        const SizedBox(height: 12),
        ...users.map((u) => _buildUserCard(u, mustChange, canManage)),
      ],
    );
  }

  Widget _buildUserCard(AppUser u, bool mustChange, bool canManage) {
    final t = context.appTokens;
    final isOwner = u.role.toLowerCase() == 'owner';
    final isCurrent = u.id == AuthService.instance.currentUser?.id;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Card(
        elevation: 1,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: t.border),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 20,
                    backgroundColor: isOwner
                        ? t.primary
                        : const Color(0xFF0284C7),
                    child: Text(
                      (u.name.isNotEmpty ? u.name[0] : u.username[0])
                          .toUpperCase(),
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              u.name,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 14.5,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: isOwner
                                    ? t.primaryLight
                                    : t.accentSoft,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                u.role.toUpperCase(),
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  color: isOwner
                                      ? t.adaptive(t.primary, t.primaryText)
                                      : t.warningText,
                                ),
                              ),
                            ),
                          ],
                        ),
                        Text(AppText.trf(context, '@{0}', [u.username]),
                          style: TextStyle(
                            fontSize: 12,
                            color: t.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (!mustChange && canManage) ...[
                    // Undangan QR hanya untuk staf. Owner punya jalur sendiri
                    // (QR dinamis + Kunci Darurat) agar token statis tidak bocor.
                    if (!isOwner)
                      IconButton(
                        tooltip: AppText.tr(context, 'Undang via QR / WA'),
                        onPressed: () => _showInviteDialog(u),
                        icon: Icon(Icons.qr_code_rounded,
                            size: 20, color: t.adaptive(const Color(0xFF0284C7), const Color(0xFF38BDF8))),
                      ),
                    IconButton(
                      tooltip: AppText.tr(context, 'Edit Akun'),
                      onPressed: () => _openUserForm(existing: u),
                      icon: const Icon(Icons.edit_outlined, size: 20),
                    ),
                    if (!isCurrent)
                      IconButton(
                        tooltip: AppText.tr(context, 'Hapus Akun'),
                        onPressed: () async {
                          try {
                            final current = AuthService.instance.currentUser;
                            await LocalDbService.instance.deleteUser(
                              u.id,
                              actorId: current?.id,
                              actorName: current?.name,
                              actorRole: current?.role,
                            );
                            _snack('Akun @${u.username} dihapus.');
                          } catch (e) {
                            _snack(
                              e.toString().replaceAll('Exception: ', ''),
                              isError: true,
                            );
                          }
                        },
                        icon: Icon(
                          Icons.delete_outline_rounded,
                          color: t.danger,
                          size: 20,
                        ),
                      ),
                  ],
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: u.permissions
                    .map(
                      (p) => Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: t.surfaceSoft,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: t.border),
                        ),
                        child: Text(
                          AppPermission.labels[p] ?? p,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: t.textMuted,
                          ),
                        ),
                      ),
                    )
                    .toList(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAuditLogTab(List<ActivityLogModel> logs) {
    final t = context.appTokens;
    final filtered = logs.where((l) {
      if (_logFilter == 'Semua') return true;
      if (_logFilter == 'Hapus Data') return l.action == 'delete';
      if (_logFilter == 'Ubah Data') return l.action == 'update';
      if (_logFilter == 'Tambah Data') return l.action == 'create';
      if (_logFilter == 'Menu') return l.target == 'menu';
      if (_logFilter == 'Stok') return l.target == 'stock';
      if (_logFilter == 'Biaya') return l.target == 'expense';
      if (_logFilter == 'Akun') return l.target == 'user' || l.target == 'auth';
      return true;
    }).toList();

    return Column(
      children: [
        Container(
          height: 48,
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            children: [
              'Semua',
              'Hapus Data',
              'Ubah Data',
              'Tambah Data',
              'Menu',
              'Stok',
              'Biaya',
              'Akun',
            ]
                .map((f) => Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: FilterChip(
                        label: Text(f),
                        selected: _logFilter == f,
                        onSelected: (_) => setState(() => _logFilter = f),
                      ),
                    ))
                .toList(),
          ),
        ),
        Expanded(
          child: filtered.isEmpty
              ? const Center(child: Text('Belum ada log aktivitas.'))
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 100),
                  itemCount: filtered.length,
                  itemBuilder: (context, i) {
                    final item = filtered[i];
                    final isDelete = item.action == 'delete';
                    return Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            CircleAvatar(
                              radius: 16,
                              backgroundColor: isDelete
                                  ? t.dangerSoft
                                  : t.infoSoft,
                              child: Icon(
                                isDelete
                                    ? Icons.delete_forever_rounded
                                    : Icons.receipt_long_rounded,
                                size: 16,
                                color: isDelete
                                    ? t.danger
                                    : t.info,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Text(
                                        item.actorName,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13,
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Text(AppText.trf(context, '({0})', [item.actorRole]),
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: t.textMuted,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    item.detail,
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: isDelete
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                      color: isDelete
                                          ? t.danger
                                          : t.textDark,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(AppText.trf(context, '{0} • {1}', [item.targetLabel, AppFormat.dateTime(item.createdAt)]),
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: t.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildMandatoryCredentialCard() {
    final t = context.appTokens;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: t.warningSoft,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: t.warning),
      ),
      child: Row(
        children: [
          Icon(Icons.lock_reset_rounded,
              color: t.warningText, size: 26),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Kredensial Default Masih Aktif',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                    color: t.warningText,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Ganti username & password "owner" di menu Pengaturan sebelum membuat staf/role.',
                  style: TextStyle(fontSize: 12, color: t.warningText),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          ElevatedButton(
            onPressed: widget.onGoToSettings,
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFB45309),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            ),
            child: const Text('Buka Pengaturan', style: TextStyle(fontSize: 12)),
          ),
        ],
      ),
    );
  }

  Widget _buildUnlockedHeaderCard() {
    final t = context.appTokens;
    final user = AuthService.instance.currentUser;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: t.successSoft,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: t.success.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          Icon(Icons.verified_rounded, color: t.success),
          const SizedBox(width: 10),
          Expanded(
            child: Text(AppText.trf(context, 'Kredensial Owner (@{0}) sudah aman. Anda dapat membuat akun staf baru & memantau aktivitas tim pada tab Log Aktivitas.', [user?.username]),
              style: TextStyle(
                fontSize: 12.8,
                fontWeight: FontWeight.w600,
                color: t.successText,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Form Pembuatan / Edit Akun Staf dengan Desain Modern & Grouped Permissions
class _UserFormSheet extends StatefulWidget {
  final AppUser? existing;
  const _UserFormSheet({this.existing});

  @override
  State<_UserFormSheet> createState() => _UserFormSheetState();
}

class _UserFormSheetState extends State<_UserFormSheet> {
  late TextEditingController _nameCtrl;
  late TextEditingController _usernameCtrl;
  late TextEditingController _passwordCtrl;
  late TextEditingController _roleCtrl;
  late TextEditingController _pinCtrl;
  late Set<String> _perms;
  bool _obscurePass = true;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _nameCtrl = TextEditingController(text: e?.name ?? '');
    _usernameCtrl = TextEditingController(text: e?.username ?? '');
    // Password lama tidak boleh ditampilkan di form (hanya hash)
    _passwordCtrl = TextEditingController(text: '');
    _roleCtrl = TextEditingController(text: e?.role ?? 'kasir');
    // PIN tidak di-decrypt; owner hanya bisa set ulang. Kosongkan untuk edit.
    _pinCtrl = TextEditingController(text: '');
    _perms = Set<String>.from(
      e?.permissions ?? AppPermission.presetForRole('kasir'),
    );
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _usernameCtrl.dispose();
    _passwordCtrl.dispose();
    _roleCtrl.dispose();
    _pinCtrl.dispose();
    super.dispose();
  }

  /// Sudah ada akun owner lain di perangkat ini?
  bool get _ownerExists => LocalDbService.instance.users
      .any((u) => u.role.toLowerCase() == 'owner' && u.id != widget.existing?.id);

  void _selectPresetRole(String role) {
    setState(() {
      _roleCtrl.text = role;
      _perms = Set<String>.from(AppPermission.presetForRole(role));
    });
  }

  Future<void> _save() async {
    final u = _usernameCtrl.text.trim();
    final p = _passwordCtrl.text;
    final n = _nameCtrl.text.trim();
    final r = _roleCtrl.text.trim().isEmpty ? 'kasir' : _roleCtrl.text.trim();

    if (u.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Username wajib diisi.')),
      );
      return;
    }

    final isNew = widget.existing == null;
    // Kasir cukup PIN; password hanya wajib untuk role yang bisa login di
    // perangkat baru / memegang izin tinggi.
    const privilegedRoles = [
      'owner',
      'manajer',
      'supervisor',
      'admin',
    ];
    final needsPassword = privilegedRoles.contains(r.toLowerCase());
    if (isNew && p.isEmpty && needsPassword) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(AppText.trf(context, 'Role {0} wajib punya password. Kasir boleh cukup PIN saja.', [r]))),
      );
      return;
    }
    if (isNew && p.isEmpty && _pinCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Isi password atau PIN: keduanya kosong membuat '
                'akun ini tidak bisa login.')),
      );
      return;
    }

    if (p.isNotEmpty && p.length < 8) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Password minimal 8 karakter.')),
      );
      return;
    }

    final actor = AuthService.instance.currentUser;

    try {
      final pinInput = _pinCtrl.text.trim();
      if (pinInput.isNotEmpty && !RegExp(r'^\d{6}$').hasMatch(pinInput)) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('PIN harus tepat 6 digit angka.'),
          ),
        );
        return;
      }

      if (isNew) {
        await LocalDbService.instance.createUser(
          username: u,
          // Kosong = tidak bisa login via username/password (kasir -> PIN).
          password: p,
          name: n.isEmpty ? u : n,
          role: r,
          permissions: _perms.toList(),
          actorId: actor?.id,
          actorName: actor?.name,
          actorRole: actor?.role,
          pin: pinInput.isNotEmpty ? pinInput : null,
        );
      } else {
        // Password kosong = pertahankan hash lama
        await LocalDbService.instance.updateUser(
          widget.existing!.copyWith(
            username: u,
            password: p.isEmpty
                ? widget.existing!.password
                : SecurityService.hashPassword(p),
            name: n.isEmpty ? u : n,
            role: r,
            permissions: _perms.toList(),
          ),
        );
        await LocalDbService.instance.logActivity(
          action: 'update',
          target: 'user',
          detail: 'Mengubah akun @$u ($r)',
          actorId: actor?.id,
          actorName: actor?.name,
          actorRole: actor?.role,
        );
        // Update PIN (jika diisi) hanya untuk role non-owner
        if (pinInput.isNotEmpty && r.toLowerCase() != 'owner') {
          await LocalDbService.instance.setUserPin(
            userId: widget.existing!.id,
            pin: pinInput,
            actorId: actor?.id,
            actorName: actor?.name,
            actorRole: actor?.role,
          );
        }
      }
      if (!mounted) return;
      Navigator.of(context).pop();
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceAll('Exception: ', ''))),
      );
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
        left: 20,
        right: 20,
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
            const SizedBox(height: 14),

            Row(
              children: [
                Icon(Icons.manage_accounts_rounded,
                    color: t.adaptive(t.primary, t.primaryText), size: 24),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    widget.existing == null
                        ? 'Buat Akun & Atur Hak Akses'
                        : 'Edit Akun @${widget.existing!.username}',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: t.textDark,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Tentukan jabatan staf dan beri centang modul yang boleh diakses.',
              style: TextStyle(fontSize: 12, color: t.textMuted),
            ),
            const SizedBox(height: 16),

            // Card Input Kredensial
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: t.surfaceSoft,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: t.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Identitas Staf',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: t.textDark,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _nameCtrl,
                    decoration: InputDecoration(
                      labelText: AppText.tr(context, 'Nama Lengkap Staf'),
                      hintText: AppText.tr(context, 'Contoh: Budi Santoso'),
                      prefixIcon: Icon(Icons.badge_outlined),
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _usernameCtrl,
                    decoration: InputDecoration(
                      labelText: AppText.tr(context, 'Username Login'),
                      hintText: AppText.tr(context, 'budi_kasir'),
                      prefixIcon: Icon(Icons.alternate_email_rounded),
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _passwordCtrl,
                    obscureText: _obscurePass,
                    decoration: InputDecoration(
                      labelText: widget.existing == null
                          ? 'Password Login (min 8, kosong = pakai PIN)'
                          : 'Password Baru (kosongkan jika tidak diubah)',
                      prefixIcon: const Icon(Icons.lock_outline_rounded),
                      isDense: true,
                      suffixIcon: IconButton(
                        icon: Icon(_obscurePass
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined),
                        onPressed: () =>
                            setState(() => _obscurePass = !_obscurePass),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Card Pilihan Role
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: t.surfaceSoft,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: t.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Pilih Role / Jabatan',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: t.textDark,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ('kasir', 'Kasir (POS)', Icons.point_of_sale_rounded),
                      ('manajer', 'Manajer', Icons.assessment_rounded),
                      ('gudang', 'Gudang', Icons.inventory_2_rounded),
                      ('supervisor', 'Supervisor', Icons.verified_user_rounded),
                      // Hanya 1 owner per perangkat; chip disembunyikan bila
                      // akun yang diedit bukan owner dan owner sudah ada.
                      if (_ownerExists && widget.existing?.role.toLowerCase() != 'owner')
                        ('owner', 'Owner', Icons.shield_rounded),
                    ]
                        .map(
                          (item) => ChoiceChip(
                            avatar: Icon(item.$3, size: 16),
                            label: Text(item.$2),
                            selected: _roleCtrl.text.toLowerCase() == item.$1,
                            onSelected: (_) => _selectPresetRole(item.$1),
                          ),
                        )
                        .toList(),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _roleCtrl,
                    decoration: InputDecoration(
                      labelText: AppText.tr(context, 'Nama Role Khusus (Bebas)'),
                      hintText: AppText.tr(context, 'Kasir Shift Pagi, Barista, dll.'),
                      isDense: true,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // PIN 6-digit (hanya untuk non-owner)
            if (_roleCtrl.text.toLowerCase() != 'owner') ...[
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: t.infoSoft,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: t.info.withValues(alpha: 0.3),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.dialpad_rounded,
                          size: 18,
                          color: t.info,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'PIN Login Kasir (6 digit)',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: t.textDark,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'PIN ini dipakai kasir untuk login cepat tanpa username/password. Beritahu PIN ini secara langsung ke kasir.',
                      style: TextStyle(
                        fontSize: 11,
                        color: t.textMuted,
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _pinCtrl,
                      keyboardType: TextInputType.number,
                      maxLength: 6,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                      ],
                      obscureText: true,
                      decoration: InputDecoration(
                        labelText: widget.existing == null
                            ? 'PIN 6 digit (disarankan untuk kasir)'
                            : 'PIN baru (kosongkan untuk mempertahankan)',
                        hintText: AppText.tr(context, '123456'),
                        counterText: '',
                        filled: true,
                        fillColor: t.surface,
                        isDense: true,
                        prefixIcon: const Icon(Icons.pin_rounded, size: 20),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
            ],

            // Grouped Hak Akses
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: t.surfaceSoft,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: t.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Rincian Hak Akses Modul',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: t.textDark,
                    ),
                  ),
                  const SizedBox(height: 10),

                  _buildPermGroup(
                    t: t,
                    title: 'Operasional Kasir',
                    icon: Icons.storefront_rounded,
                    perms: [AppPermission.pos, AppPermission.menu],
                  ),
                  const Divider(height: 20),

                  _buildPermGroup(
                    t: t,
                    title: 'Gudang & Keuangan Harian',
                    icon: Icons.inventory_rounded,
                    perms: [AppPermission.stok, AppPermission.operasional],
                  ),
                  const Divider(height: 20),

                  _buildPermGroup(
                    t: t,
                    title: 'Manajemen & Keamanan Toko',
                    icon: Icons.admin_panel_settings_rounded,
                    perms: [
                      AppPermission.laporan,
                      AppPermission.users,
                      AppPermission.audit,
                      AppPermission.syncConfig,
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            SizedBox(
              height: 48,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: _save,
                icon: const Icon(Icons.check_circle_rounded),
                label: const Text('Simpan Akun & Hak Akses'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPermGroup({
    required AppThemeTokens t,
    required String title,
    required IconData icon,
    required List<String> perms,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 16, color: t.adaptive(t.primary, t.primaryText)),
            const SizedBox(width: 6),
            Text(
              title,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: t.adaptive(t.primary, t.primaryText),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ...perms.map((p) {
          final checked = _perms.contains(p);
          return CheckboxListTile(
            dense: true,
            visualDensity: VisualDensity.compact,
            contentPadding: EdgeInsets.zero,
            value: checked,
            title: Text(
              AppPermission.labels[p] ?? p,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
            onChanged: (v) {
              setState(() {
                if (v == true) {
                  _perms.add(p);
                } else {
                  _perms.remove(p);
                }
              });
            },
          );
        }),
      ],
    );
  }
}

class UsersScreenPage extends StatelessWidget {
  final VoidCallback? onGoToSettings;
  const UsersScreenPage({super.key, this.onGoToSettings});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Akun, Role & Log Aktivitas'),
      ),
      body: UsersScreen(onGoToSettings: onGoToSettings),
    );
  }
}
