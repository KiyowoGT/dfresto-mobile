import 'dart:io';

import 'package:flutter/material.dart' hide Text;

import '../shared/text.dart';

import '../core/theme/app_theme_extension.dart';
import '../services/backup_zip_service.dart';
import '../services/local_db_service.dart';
import '../services/security_service.dart';
import '../services/owner_transfer_service.dart';
import '../l10n/app_text.dart';
import 'owner_transfer_scan_screen.dart';

/// Layar Cadangan / Pemulihan:
/// - [isPreLogin] true (sebelum login): HANYA untuk Pulihkan (Unggah) backup saat pindah HP.
/// - [isPreLogin] false (di Pengaturan setelah login): HANYA untuk Buat Backup data (.zip).
class BackupRestoreScreen extends StatefulWidget {
  final bool isPreLogin;

  const BackupRestoreScreen({super.key, this.isPreLogin = false});

  @override
  State<BackupRestoreScreen> createState() => _BackupRestoreScreenState();
}

class _BackupRestoreScreenState extends State<BackupRestoreScreen> {
  final _pasteCtrl = TextEditingController();
  final _pathCtrl = TextEditingController();
  bool _busy = false;
  List<File> _availableZipFiles = [];
  bool _loadingZips = false;

  @override
  void initState() {
    super.initState();
    if (widget.isPreLogin) {
      _refreshAvailableZips();
    }
  }

  @override
  void dispose() {
    _pasteCtrl.dispose();
    _pathCtrl.dispose();
    super.dispose();
  }

  Future<void> _refreshAvailableZips() async {
    setState(() => _loadingZips = true);
    try {
      final list = await BackupZipService.listAvailableBackups();
      if (mounted) setState(() => _availableZipFiles = list);
    } catch (_) {}
    if (mounted) setState(() => _loadingZips = false);
  }

  /// Buka File Explorer bawaan HP / Desktop untuk memilih file ZIP
  Future<void> _pickFileAndRestore() async {
    setState(() => _busy = true);
    try {
      final picked = await BackupZipService.pickFileViaExplorer();
      if (picked == null) {
        setState(() => _busy = false);
        return; // user batal
      }

      String? recoveryKey;
      try {
        final summary = await BackupZipService.restoreFromZipBytes(
          picked.bytes,
        );
        if (!mounted) return;
        setState(() => _busy = false);
        await _showSummary(summary);
      } catch (e) {
        if (e.toString().contains('NEED_RECOVERY_KEY')) {
          recoveryKey = await _askRecoveryKey();
          if (recoveryKey == null) {
            setState(() => _busy = false);
            return;
          }
          final summary = await BackupZipService.restoreFromZipBytes(
            picked.bytes,
            recoveryKey: recoveryKey,
          );
          if (!mounted) return;
          setState(() => _busy = false);
          await _showSummary(summary);
        } else {
          rethrow;
        }
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _snack(
        'Gagal memulihkan file: ${e.toString().replaceAll('Exception: ', '')}',
        isError: true,
      );
    }
  }

  /// Konfirmasi sebelum menimpa data perangkat jika sudah ada data tersimpan
  Future<bool> _confirmOverwriteIfNeeded() async {
    final db = LocalDbService.instance;
    final hasData =
        db.users.isNotEmpty ||
        db.menus.isNotEmpty ||
        db.transactions.isNotEmpty;
    if (!hasData) return true;

    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: context.appTokens.warning),
            const SizedBox(width: 8),
            const Text('Timpa Data Perangkat?'),
          ],
        ),
        content: const Text(
          'Perangkat ini sudah memiliki data tersimpan. '
          'Memulihkan backup akan MENIMPA seluruh data akun, menu, stok, '
          'dan riwayat transaksi dengan data dari file backup.\n\n'
          'Apakah Anda yakin ingin melanjutkan?',
          style: TextStyle(fontSize: 13, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: context.appTokens.danger,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Ya, Timpa & Pulihkan'),
          ),
        ],
      ),
    );
    return ok == true;
  }

  /// Pulihkan dari file ZIP yang dipilih dari daftar
  Future<void> _restoreZipFile(File file) async {
    final proceed = await _confirmOverwriteIfNeeded();
    if (!proceed) return;

    String? recoveryKey;

    setState(() => _busy = true);
    try {
      try {
        final summary = await BackupZipService.restoreFromZip(file);
        if (!mounted) return;
        setState(() => _busy = false);
        await _showSummary(summary);
        return;
      } catch (e) {
        if (e.toString().contains('NEED_RECOVERY_KEY')) {
          recoveryKey = await _askRecoveryKey();
          if (recoveryKey == null) {
            setState(() => _busy = false);
            return;
          }
          final summary = await BackupZipService.restoreFromZip(
            file,
            recoveryKey: recoveryKey,
          );
          if (!mounted) return;
          setState(() => _busy = false);
          await _showSummary(summary);
          return;
        } else {
          rethrow;
        }
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _snack(
        'Gagal memulihkan file ZIP: ${e.toString().replaceAll('Exception: ', '')}',
        isError: true,
      );
    }
  }

  /// Simpan backup lewat dialog "Simpan Sebagai" native (SAF)
  Future<void> _saveBackupViaDialog() async {
    final db = LocalDbService.instance;
    String key = '';

    if (db.hasSecurityRecovery) {
      final result = await _askExportKey();
      if (result == null) return;
      key = result;
      if (key.isNotEmpty) {
        final ok = SecurityService.verifyRecoveryKey(
          key,
          db.securityRecovery!.masterKeyHash,
        );
        if (!ok) {
          _snack('Kunci Darurat salah. Backup dibatalkan.', isError: true);
          return;
        }
      }
    }

    setState(() => _busy = true);
    try {
      final savedName = await BackupZipService.saveBackupViaExplorer(
        recoveryKey: key.isEmpty ? null : key,
      );
      if (!mounted) return;
      setState(() => _busy = false);

      if (savedName == null) return; // user batal

      await _showBackupSuccessDialog(savedName);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _snack('Gagal menyimpan file backup: $e', isError: true);
    }
  }

  /// Cadangkan cepat langsung ke folder Download publik
  Future<void> _saveBackupDirect() async {
    final db = LocalDbService.instance;
    String key = '';

    if (db.hasSecurityRecovery) {
      final result = await _askExportKey();
      if (result == null) return;
      key = result;
      if (key.isNotEmpty) {
        final ok = SecurityService.verifyRecoveryKey(
          key,
          db.securityRecovery!.masterKeyHash,
        );
        if (!ok) {
          _snack('Kunci Darurat salah. Backup dibatalkan.', isError: true);
          return;
        }
      }
    }

    setState(() => _busy = true);
    try {
      final file = await BackupZipService.createBackupArchive(
        recoveryKey: key.isEmpty ? null : key,
      );
      if (!mounted) return;
      setState(() => _busy = false);

      await _showBackupSuccessDialog(
        file.path.split('/').last,
        path: file.path,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _snack('Gagal membuat file backup: $e', isError: true);
    }
  }

  Future<void> _showBackupSuccessDialog(String fileName, {String? path}) async {
    final t = context.appTokens;
    await showDialog(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Icon(Icons.check_circle_rounded, color: t.success),
            const SizedBox(width: 8),
            const Text('Backup Berhasil'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Seluruh data toko (akun, menu, stok, omzet, dan cookie perangkat) '
              'telah tersimpan dalam file cadangan .zip.',
              style: TextStyle(fontSize: 13, height: 1.4),
            ),
            const SizedBox(height: 14),
            _row('Nama File', fileName),
            if (path != null) _row('Lokasi', path),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: t.infoSoft,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                'File ini siap dipindah via kabel USB, Bluetooth, Google Drive, atau WA '
                'ke perangkat baru Anda.',
                style: TextStyle(fontSize: 11.5, color: t.infoText),
              ),
            ),
          ],
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Tutup'),
          ),
        ],
      ),
    );
  }

  /// Pulihkan dari teks JSON manual (opsi cadangan sekunder)
  Future<void> _importText() async {
    final raw = _pasteCtrl.text.trim();
    if (raw.isEmpty) {
      _snack('Tempelkan teks backup terlebih dahulu.', isError: true);
      return;
    }

    final proceed = await _confirmOverwriteIfNeeded();
    if (!proceed) return;

    String? key;
    if (SecurityService.backupIsEncrypted(raw)) {
      key = await _askRecoveryKey();
      if (key == null) return;
    }

    setState(() => _busy = true);
    try {
      final summary = await LocalDbService.instance.importBackupJson(
        raw,
        recoveryKey: key,
      );
      if (!mounted) return;
      setState(() {
        _busy = false;
        _pasteCtrl.clear();
      });
      await _showSummary(summary);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _snack(
        'Gagal memulihkan teks backup: ${e.toString().replaceAll('Exception: ', '')}',
        isError: true,
      );
    }
  }

  /// Pulihkan langsung dari QR HP Owner (tanpa file .zip).
  Future<void> _scanOwnerQr() async {
    final chunks = await Navigator.push<List<String>>(
      context,
      MaterialPageRoute(builder: (_) => const OwnerTransferScanScreen()),
    );
    if (chunks == null || chunks.isEmpty || !mounted) return;

    final proceed = await _confirmOverwriteIfNeeded();
    if (!proceed) return;
    final key = await _askRecoveryKey();
    if (key == null || !mounted) return;

    setState(() => _busy = true);
    try {
      final decoded = OwnerTransferService.decode(chunks, key);
      final summary = await LocalDbService.instance.importBackupJson(
        decoded.json,
      );
      if (!mounted) return;
      setState(() => _busy = false);
      await _showSummary(summary);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _snack(
        'Gagal memulihkan dari QR: '
        '${e.toString().replaceAll('Exception: ', '').replaceAll('FormatException: ', '')}',
        isError: true,
      );
    }
  }

  Future<String?> _askRecoveryKey() async {
    final t = context.appTokens;
    final ctrl = TextEditingController();
    return showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Icon(Icons.lock_rounded, color: t.adaptive(t.primary, t.primaryText)),
            const SizedBox(width: 8),
            const Text('Backup Terenkripsi'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'File backup ini diamankan dengan Kunci Darurat.\n'
              'Masukkan Kunci Darurat (Master Recovery Key) yang dipakai di '
              'perangkat lama untuk membukanya:',
              style: TextStyle(fontSize: 13, height: 1.4),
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
                labelText: AppText.tr(context, 'Kunci Darurat'),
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
            child: const Text('Buka & Pulihkan'),
          ),
        ],
      ),
    );
  }

  Future<String?> _askExportKey() async {
    final t = context.appTokens;
    final ctrl = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Icon(Icons.enhanced_encryption_rounded, color: t.adaptive(t.primary, t.primaryText)),
            const SizedBox(width: 8),
            const Text('Amankan File Backup?'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Disarankan: enkripsi backup dengan Kunci Darurat Anda.\n'
              'Backup yang terenkripsi aman mutlak dari pembobolan tanpa kunci tersebut.',
              style: TextStyle(fontSize: 12.5, height: 1.4),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              style: const TextStyle(
                fontFamily: 'monospace',
                fontWeight: FontWeight.w700,
              ),
              decoration: InputDecoration(
                hintText: AppText.tr(context, 'DFR-XXXX-XXXX-XXXX-XXXX'),
                labelText: AppText.tr(context, 'Kunci Darurat (opsional)'),
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
          ],
        ),
        actionsOverflowButtonSpacing: 8,
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(null),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(''),
            child: const Text('Tanpa Enkripsi'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(ctrl.text.trim()),
            child: const Text('Enkripsi & Buat'),
          ),
        ],
      ),
    );
  }

  Future<void> _showSummary(Map<String, dynamic> s) async {
    final cfg = LocalDbService.instance.config;
    final projectId = cfg.projectId.trim();
    final endpoint = cfg.customEndpoint.trim();
    final storageLabel = cfg.isOnlineEnabled
        ? 'Firebase Cloud'
              '${projectId.isNotEmpty ? ' • $projectId' : (endpoint.isNotEmpty ? ' • $endpoint' : '')}'
        : 'Lokal (Offline) di perangkat ini';

    if (!mounted) return;
    final t = context.appTokens;
    await showDialog(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Icon(Icons.check_circle_rounded, color: t.success),
            const SizedBox(width: 8),
            const Text('Backup Dipulihkan'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Perangkat ini sekarang memakai data dari backup. Silakan login '
              'langsung dengan username & password yang Anda pakai di '
              'perangkat lama.',
              style: TextStyle(fontSize: 13, height: 1.4),
            ),
            const SizedBox(height: 14),
            _row('Penyimpanan', storageLabel),
            _row('Akun', '${s['users_count']} akun'),
            _row('Menu', '${s['menus_count']} item'),
            _row('Bahan/Stok', '${s['stock_items_count']} item'),
            _row('Transaksi', '${s['transactions_count']} transaksi'),
            _row('Biaya', '${s['expenses_count']} catatan'),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: t.infoSoft,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                'Akun default owner/owner sudah tidak berlaku di perangkat ini.',
                style: TextStyle(fontSize: 11.5, color: t.infoText),
              ),
            ),
          ],
        ),
        actions: [
          ElevatedButton(
            onPressed: () {
              Navigator.of(context).pop();
              Navigator.of(context).pop();
            },
            child: const Text('Ke Halaman Login'),
          ),
        ],
      ),
    );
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

  Widget _row(String label, String value) {
    final t = context.appTokens;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 90,
            child: Text(
              label,
              style: TextStyle(fontSize: 12, color: t.textMuted),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: t.textDark),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: LocalDbService.instance,
      builder: (context, _) {
        final t = context.appTokens;
        final skyColor = t.adaptive(const Color(0xFF0284C7), const Color(0xFF38BDF8));
        final db = LocalDbService.instance;
        final provisioned = SecurityService.isDeviceProvisioned();
        final cookie = SecurityService.readDeviceCookie();

        return Scaffold(
          backgroundColor: t.background,
          appBar: AppBar(
            title: Text(
              widget.isPreLogin
                  ? 'Pulihkan Data (Restore Backup)'
                  : 'Cadangkan Data (Backup)',
            ),
            actions: [
              if (widget.isPreLogin)
                IconButton(
                  icon: const Icon(Icons.refresh_rounded),
                  tooltip: AppText.tr(context, 'Pindai Ulang File'),
                  onPressed: _busy ? null : _refreshAvailableZips,
                ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
            children: [
              // ========================================================
              // KASUS 1: SEBELUM LOGIN (HANYA PEMULIHAN / UNGGAH BACKUP)
              // ========================================================
              if (widget.isPreLogin) ...[
                // Status perangkat
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: provisioned
                        ? t.successSoft
                        : t.warningSoft,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color:
                          (provisioned ? t.success : t.warning)
                              .withValues(alpha: 0.4),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            provisioned
                                ? Icons.verified_user_rounded
                                : Icons.fiber_new_rounded,
                            color: provisioned
                                ? t.success
                                : t.warningText,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              provisioned
                                  ? 'Perangkat Sudah Berisi Data'
                                  : 'Perangkat Baru (Kosong)',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 14.5,
                                color: provisioned
                                    ? t.successText
                                    : t.warningText,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        provisioned
                            ? 'Device cookie terdeteksi. Mengunggah backup akan mengganti data toko saat ini.'
                            : 'Belum ada data toko. Pilih file backup (.zip) dari perangkat lama untuk langsung siap pakai.',
                        style: TextStyle(
                          fontSize: 12.5,
                          height: 1.4,
                          color: provisioned
                              ? t.successText
                              : t.warningText,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // Kartu Pemulihan via Explorer
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.upload_file_rounded,
                              color: skyColor,
                            ),
                            const SizedBox(width: 8),
                            const Text(
                              'Pilih File Cadangan (.zip)',
                              style: TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Buka penyimpanan HP Anda dan pilih file arsip cadangan resto.',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: t.textMuted,
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: 14),

                        // Tombol Utama: Explorer Native
                        SizedBox(
                          height: 50,
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF0284C7),
                              foregroundColor: Colors.white,
                              elevation: 1,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            onPressed: _busy ? null : _pickFileAndRestore,
                            icon: _busy
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(
                                    Icons.folder_open_rounded,
                                    size: 22,
                                  ),
                            label: const Text(
                              'Pilih File Backup (.zip)',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),

                        SizedBox(
                          height: 50,
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: skyColor,
                              side: BorderSide(
                                color: skyColor,
                                width: 1.4,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            onPressed: _busy ? null : _scanOwnerQr,
                            icon: const Icon(Icons.qr_code_scanner_rounded),
                            label: const Text(
                              'Pindai QR dari HP Owner',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),

                        // Daftar ZIP di Download/Documents
                        if (_loadingZips)
                          const Center(
                            child: Padding(
                              padding: EdgeInsets.all(12),
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          )
                        else if (_availableZipFiles.isNotEmpty) ...[
                          Text(
                            'File Backup Terdeteksi di Download:',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: t.textMuted,
                            ),
                          ),
                          const SizedBox(height: 8),
                          ..._availableZipFiles.take(3).map((f) {
                            final name = f.path.split('/').last;
                            final sizeKb = (f.lengthSync() / 1024)
                                .toStringAsFixed(1);
                            return Card(
                              elevation: 0,
                              color: t.surfaceSoft,
                              margin: const EdgeInsets.only(bottom: 6),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                                side: BorderSide(color: t.border),
                              ),
                              child: ListTile(
                                dense: true,
                                leading: Icon(
                                  Icons.archive_rounded,
                                  color: skyColor,
                                ),
                                title: Text(
                                  name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12.5,
                                  ),
                                ),
                                subtitle: Text(AppText.trf(context, '{0} KB', [sizeKb])),
                                trailing: ElevatedButton(
                                  style: ElevatedButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                    ),
                                    minimumSize: const Size(60, 32),
                                  ),
                                  onPressed: _busy
                                      ? null
                                      : () => _restoreZipFile(f),
                                  child: const Text('Pulihkan'),
                                ),
                              ),
                            );
                          }),
                        ],

                        const SizedBox(height: 10),

                        // Input manual path file
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _pathCtrl,
                                style: const TextStyle(fontSize: 12),
                                decoration: InputDecoration(
                                  hintText: AppText.tr(context, 'Path file .zip (opsional)'),
                                  labelText: AppText.tr(context, 'Atau path file .zip'),
                                  isDense: true,
                                  border: OutlineInputBorder(),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                minimumSize: const Size(60, 42),
                              ),
                              onPressed: _busy
                                  ? null
                                  : () {
                                      final p = _pathCtrl.text.trim();
                                      if (p.isEmpty) return;
                                      _restoreZipFile(File(p));
                                    },
                              child: const Text('Buka'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),

                // Opsi Cadangan Teks JSON
                ExpansionTile(
                  title: Text(
                    'Opsi Cadangan: Input Manual Teks JSON',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: t.textMuted,
                    ),
                  ),
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        children: [
                          TextField(
                            controller: _pasteCtrl,
                            maxLines: 4,
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 11,
                            ),
                            decoration: InputDecoration(
                              hintText: AppText.tr(context, 'Tempelkan teks JSON cadangan...'),
                            ),
                          ),
                          const SizedBox(height: 10),
                          SizedBox(
                            width: double.infinity,
                            child: OutlinedButton.icon(
                              onPressed: _busy ? null : _importText,
                              icon: const Icon(Icons.text_snippet_rounded),
                              label: const Text('Pulihkan Teks JSON'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],

              // ========================================================
              // KASUS 2: SETELAH LOGIN DI PENGATURAN (HANYA BUAT BACKUP)
              // ========================================================
              if (!widget.isPreLogin) ...[
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.archive_rounded,
                              color: t.adaptive(t.primary, t.primaryText),
                            ),
                            const SizedBox(width: 8),
                            const Text(
                              'Cadangkan Data Toko (.zip)',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Kemas akun, menu, resep, stok, riwayat transaksi kasir, '
                          'dan cookie perangkat ke satu file .zip.',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: t.textMuted,
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: 18),

                        // Tombol 1: Simpan Lewat Explorer (SAF)
                        SizedBox(
                          height: 50,
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: t.primary,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            onPressed: _busy ? null : _saveBackupViaDialog,
                            icon: _busy
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(Icons.save_as_rounded, size: 22),
                            label: const Text(
                              'Simpan File Backup (.zip)',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),

                        // Tombol 2: Backup Cepat ke Download
                        SizedBox(
                          height: 44,
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            onPressed: _busy ? null : _saveBackupDirect,
                            icon: const Icon(Icons.download_rounded, size: 18),
                            label: const Text(
                              'Simpan Langsung ke Folder Download',
                              style: TextStyle(fontSize: 12.5),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // Ringkasan data yang dicadangkan
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Rincian Data yang Dicadangkan:',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 12),
                        _row('Akun Pengguna', '${db.users.length} akun'),
                        _row('Daftar Menu', '${db.menus.length} item'),
                        _row('Bahan & Stok', '${db.stockItems.length} item'),
                        _row(
                          'Transaksi POS',
                          '${db.transactions.length} transaksi',
                        ),
                        _row('Catatan Biaya', '${db.expenses.length} catatan'),
                        _row(
                          'Device Cookie',
                          provisioned ? 'Tersedia' : 'Belum provisi',
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
