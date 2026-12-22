import 'package:flutter/services.dart';
import 'dart:convert';
import 'package:flutter/material.dart' hide Text;

import '../shared/text.dart';
import '../core/theme/app_theme_extension.dart';
import '../models/models.dart';
import '../services/local_db_service.dart';
import '../l10n/app_text.dart';
import '../theme/app_theme.dart';

class FirebaseSettingsScreen extends StatefulWidget {
  const FirebaseSettingsScreen({super.key});

  @override
  State<FirebaseSettingsScreen> createState() => _FirebaseSettingsScreenState();
}

class _FirebaseSettingsScreenState extends State<FirebaseSettingsScreen> {
  late TextEditingController _pasteCtrl;
  late TextEditingController _projectIdCtrl;
  late TextEditingController _apiKeyCtrl;
  late TextEditingController _endpointCtrl;
  bool _isOnline = false;
  bool _autoSync = true;
  int _interval = 20;
  String _syncSchedule = 'auto'; // 'auto' | 'scheduled' | 'manual'
  int _scheduledHour = 22;
  bool _testing = false;

  static const String _sampleSnippet = '''// Import the functions you need from the SDKs you need
import { initializeApp } from "firebase/app";
// TODO: Add SDKs for Firebase products that you want to use
// https://firebase.google.com/docs/web/setup#available-libraries

// Your web app's Firebase configuration
const firebaseConfig = {
  apiKey: "AIzaSyDQ6LUJq54p49qFlIttAajwUDchEWnIsuI",
  authDomain: "studio-8544978572-a05a9.firebaseapp.com",
  projectId: "studio-8544978572-a05a9",
  storageBucket: "studio-8544978572-a05a9.firebasestorage.app",
  messagingSenderId: "370439553982",
  appId: "1:370439553982:web:7581729c784e4c8ba5afef"
};

// Initialize Firebase
const app = initializeApp(firebaseConfig);''';

  @override
  void initState() {
    super.initState();
    final cfg = LocalDbService.instance.config;
    _pasteCtrl = TextEditingController(text: cfg.rawPastedConfig);
    _projectIdCtrl = TextEditingController(text: cfg.projectId);
    _apiKeyCtrl = TextEditingController(text: cfg.apiKey);
    _endpointCtrl = TextEditingController(text: cfg.customEndpoint);
    _isOnline = cfg.isOnlineEnabled;
    _autoSync = cfg.autoSync;
    _interval = cfg.syncIntervalSeconds;
    _syncSchedule = cfg.syncSchedule;
    _scheduledHour = cfg.scheduledSyncHour;
  }

  @override
  void dispose() {
    _pasteCtrl.dispose();
    _projectIdCtrl.dispose();
    _apiKeyCtrl.dispose();
    _endpointCtrl.dispose();
    super.dispose();
  }

  void _parseFromPaste(String raw) {
    final parsed = FirebaseEndpointConfig.parseFromRawInput(
      raw,
      current: LocalDbService.instance.config,
    );
    setState(() {
      if (parsed.projectId.isNotEmpty) _projectIdCtrl.text = parsed.projectId;
      if (parsed.apiKey.isNotEmpty) _apiKeyCtrl.text = parsed.apiKey;
      if (parsed.customEndpoint.isNotEmpty) {
        _endpointCtrl.text = parsed.customEndpoint;
      }
      if (parsed.hasValidEndpoint) _isOnline = true;
    });
  }

  FirebaseEndpointConfig _buildConfig({String? connectedAtOverride, bool clearCutoff = false}) {
    final current = LocalDbService.instance.config;
    final conn = clearCutoff
        ? null
        : (connectedAtOverride ?? current.connectedAt);

    return current.copyWith(
      isOnlineEnabled: _isOnline,
      autoSync: _autoSync,
      syncIntervalSeconds: _interval,
      syncSchedule: _syncSchedule,
      scheduledSyncHour: _scheduledHour,
      connectedAt: conn,
      rawPastedConfig: _pasteCtrl.text.trim(),
      projectId: _projectIdCtrl.text.trim(),
      apiKey: _apiKeyCtrl.text.trim(),
      customEndpoint: _endpointCtrl.text.trim(),
      lastSyncMessage: _isOnline
          ? 'Cloud Firebase Aktif (${_projectIdCtrl.text.trim().isNotEmpty ? _projectIdCtrl.text.trim() : "Custom URL"})'
          : 'Mode Database Lokal (Offline)',
    );
  }

  Future<void> _saveConfig() async {
    final db = LocalDbService.instance;
    final cfg = _buildConfig();

    if (cfg.isOnlineEnabled && !cfg.hasValidEndpoint) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
              'Tempelkan config/endpoint Firebase dulu atau matikan mode Online.'),
        ),
      );
      return;
    }

    // Jika menyalakan online & ada data lokal & belum pernah memilih kebijakan cutoff:
    if (cfg.isOnlineEnabled &&
        db.hasLocalOperationalData &&
        db.config.connectedAt == null) {
      final uploadOld = await _showOldDataDialog();
      if (uploadOld == null) return; // Batal simpan

      if (uploadOld) {
        // User mau simpan data lama ke cloud
        final finalCfg = _buildConfig(clearCutoff: true);
        await db.saveConfig(finalCfg);
        await db.markAllExistingDataForCloud();
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Firebase terhubung! Semua data lokal lama akan dikirim ke cloud.'),
          ),
        );
      } else {
        // User hanya mau data baru dari sekarang
        final nowCutoff = DateTime.now().toIso8601String();
        final finalCfg = _buildConfig(connectedAtOverride: nowCutoff);
        await db.saveConfig(finalCfg);
        await db.purgeOldOperationalQueue(DateTime.parse(nowCutoff));
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _syncSchedule == 'scheduled'
                  ? 'Tersimpan! Data lama disimpan di lokal saja. Data baru akan di-push malam jam $_scheduledHour:00.'
                  : (_syncSchedule == 'manual'
                      ? 'Tersimpan! Data lama di lokal saja. Data baru di-push saat Anda tekan Sinkronkan.'
                      : 'Tersimpan! Data lama di lokal saja. Data baru langsung di-push otomatis.'),
            ),
          ),
        );
      }
      return;
    }

    await db.saveConfig(cfg);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(cfg.isOnlineEnabled
            ? 'Endpoint Firebase & jadwal sinkronisasi tersimpan!'
            : 'Mode Database Lokal (Offline) disimpan.'),
      ),
    );
  }

  Future<bool?> _showOldDataDialog() {
    final t = context.appTokens;
    final db = LocalDbService.instance;
    final txLen = db.transactions.length;
    final expLen = db.expenses.length;

    return showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Icon(Icons.cloud_upload_rounded, color: t.adaptive(t.primary, t.primaryText)),
            const SizedBox(width: 10),
            const Expanded(
              child: Text(
                'Data Lama di Perangkat Ini',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(AppText.trf(context, 'Ditemukan {0} transaksi kasir dan {1} catatan biaya yang sudah dibuat di penyimpanan lokal perangkat ini.', [txLen, expLen]),
                style: TextStyle(fontSize: 13, height: 1.4, color: t.textDark),
              ),
              const SizedBox(height: 12),
              Text(
                'Apakah riwayat data lama ini ingin disimpan juga ke Firebase?',
                style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: t.textDark),
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: t.surfaceSoft,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: t.border),
                ),
                child: Text(
                  '• Jika "Ya": Semua data masa lalu di-upload ke Firebase.\n'
                  '• Jika "Tidak Usah": Data lama tetap di HP saja. Hanya data baru setelah saat ini yang akan dikirim ke Firebase.',
                  style: TextStyle(fontSize: 11.5, color: t.textMuted),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(
              'Tidak Usah (Hanya Data Baru)',
              style: TextStyle(fontWeight: FontWeight.w700, color: t.textDark),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: t.primary,
              foregroundColor: Colors.white,
            ),
            child: const Text('Ya, Simpan Data Lama'),
          ),
        ],
      ),
    );
  }

  Future<void> _testAndSync() async {
    final cfg = _buildConfig();
    if (!cfg.hasValidEndpoint) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Isi Project ID atau Endpoint URL terlebih dahulu.')),
      );
      return;
    }
    setState(() => _testing = true);
    try {
      await LocalDbService.instance.saveConfig(
        cfg.copyWith(isOnlineEnabled: true),
      );
      setState(() => _isOnline = true);
      await LocalDbService.instance.testConnection(cfg);
      await LocalDbService.instance.triggerSync(silent: false, force: true);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Koneksi & sinkronisasi ke Firebase berhasil!')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppText.trf(context, 'Terhubung ke lokal, tapi gagal push ke Firestore (cek Firestore Rules): {0}', [e.toString().replaceAll("Exception: ", "")]),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: LocalDbService.instance,
      builder: (context, _) {
        final t = context.appTokens;
        final db = LocalDbService.instance;
        final cfg = db.config;
        final queueCount = db.pendingSyncCount;

        return Scaffold(
          appBar: AppBar(
            title: const Text('Database & Endpoint Firebase'),
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 40),
            children: [
              // Status Card
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: _isOnline
                        ? [const Color(0xFF059669), const Color(0xFF047857)]
                        : [const Color(0xFF1E293B), const Color(0xFF0F172A)],
                  ),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          _isOnline
                              ? Icons.cloud_sync_rounded
                              : Icons.storage_rounded,
                          color: Colors.white,
                          size: 26,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _isOnline
                                ? 'Mode Hybrid: Lokal + Auto-Push Firebase'
                                : 'Mode Default: Database Lokal (Offline)',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 15.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(AppText.trf(context, 'Semua transaksi kasir selalu disimpan ke penyimpanan HP terlebih dahulu (<5ms) agar kasir tidak pernah macet saat sinyal jelek. Antrean saat ini: {0} perubahan menunggu sync.', [queueCount]),
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.88),
                        fontSize: 12.5,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.22),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(AppText.trf(context, 'Status: {0}', [cfg.lastSyncMessage]),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Banner Status Filter Data Lama
              if (cfg.connectedAt != null)
                Container(
                  margin: const EdgeInsets.only(bottom: 16),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: t.infoSoft,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: t.info.withValues(alpha: 0.4)),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.history_toggle_off_rounded,
                          color: t.infoText, size: 22),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Filter Riwayat Data Lama Aktif',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 13,
                                color: t.infoText,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(AppText.trf(context, 'Hanya transaksi & pengeluaran setelah {0} yang dikirim ke Firebase. Data lokal sebelum waktu ini tetap aman di perangkat dan tidak di-push.', [AppFormat.dateTime(cfg.connectedAt!)]),
                              style: TextStyle(fontSize: 11.5, color: t.infoText),
                            ),
                            const SizedBox(height: 6),
                            InkWell(
                              onTap: () async {
                                final confirm = await showDialog<bool>(
                                  context: context,
                                  builder: (ctx) => AlertDialog(
                                    title: const Text('Upload Data Lama Sekarang?'),
                                    content: const Text(
                                      'Ini akan menghapus filter tanggal dan meng-upload semua transaksi lokal terdahulu ke cloud Firebase.',
                                    ),
                                    actions: [
                                      TextButton(
                                        onPressed: () => Navigator.of(ctx).pop(false),
                                        child: const Text('Batal'),
                                      ),
                                      ElevatedButton(
                                        onPressed: () => Navigator.of(ctx).pop(true),
                                        style: ElevatedButton.styleFrom(backgroundColor: t.primary),
                                        child: const Text('Ya, Upload Sekarang'),
                                      ),
                                    ],
                                  ),
                                );
                                if (confirm == true) {
                                  await LocalDbService.instance.saveConfig(
                                    cfg.copyWith(connectedAt: null),
                                  );
                                  await LocalDbService.instance.markAllExistingDataForCloud();
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text('Filter dihapus! Semua data lama dimasukkan ke antrean sync.'),
                                      ),
                                    );
                                  }
                                }
                              },
                              child: Text(
                                'Ingin upload data lama sekarang? Klik di sini',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  color: t.info,
                                  decoration: TextDecoration.underline,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

              // Mode Switch Card
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text(
                          'Aktifkan Sinkronisasi Online (Firebase)',
                          style: TextStyle(
                              fontWeight: FontWeight.w800, fontSize: 14.5),
                        ),
                        subtitle: const Text(
                          'Matikan untuk murni database lokal. Nyalakan setelah menempelkan endpoint Firebase.',
                          style: TextStyle(fontSize: 12.5),
                        ),
                        value: _isOnline,
                        onChanged: (v) => setState(() => _isOnline = v),
                      ),
                      if (_isOnline) ...[
                        const Divider(height: 20),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            'Waktu Push ke Firebase',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 14,
                              color: t.textDark,
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            'Data selalu disimpan ke lokal dulu. Atur kapan data di-push ke cloud.',
                            style: TextStyle(fontSize: 12, color: t.textMuted),
                          ),
                        ),
                        const SizedBox(height: 10),
                        RadioListTile<String>(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          title: const Text('Realtime / Langsung',
                              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                          subtitle: Text(AppText.trf(context, 'Push otomatis tiap {0} detik & saat kasir selesai transaksi.', [_interval]),
                              style: const TextStyle(fontSize: 11.5)),
                          value: 'auto',
                          groupValue: _syncSchedule,
                          onChanged: (v) => setState(() => _syncSchedule = v!),
                        ),
                        RadioListTile<String>(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          title: const Text('Jam Tenang / Malam (Toko Tutup)',
                              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                          subtitle: const Text('Simpan di HP seharian, push otomatis saat malam jam sepi.',
                              style: TextStyle(fontSize: 11.5)),
                          value: 'scheduled',
                          groupValue: _syncSchedule,
                          onChanged: (v) => setState(() => _syncSchedule = v!),
                        ),
                        if (_syncSchedule == 'scheduled') ...[
                          Padding(
                            padding: const EdgeInsets.only(left: 32, bottom: 8),
                            child: Row(
                              children: [
                                const Text('Pilih Jam Push:',
                                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                                const SizedBox(width: 12),
                                DropdownButton<int>(
                                  value: _scheduledHour,
                                  isDense: true,
                                  items: [20, 21, 22, 23, 0, 1, 2].map((h) {
                                    final label = '${h.toString().padLeft(2, '0')}:00 ${h >= 20 ? 'Malam' : 'Dini Hari'}';
                                    return DropdownMenuItem(value: h, child: Text(label, style: const TextStyle(fontSize: 12.5)));
                                  }).toList(),
                                  onChanged: (v) => setState(() => _scheduledHour = v ?? 22),
                                ),
                              ],
                            ),
                          ),
                        ],
                        RadioListTile<String>(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          title: const Text('Manual Saja',
                              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                          subtitle: const Text('Simpan lokal terus. Baru push ketika Anda menekan tombol "Sinkronkan Sekarang".',
                              style: TextStyle(fontSize: 11.5)),
                          value: 'manual',
                          groupValue: _syncSchedule,
                          onChanged: (v) => setState(() => _syncSchedule = v!),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Paste Box Card
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          const Expanded(
                            child: Text(
                              'Copy-Paste Config / Endpoint Firebase',
                              style: TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          IconButton(
                            icon: Icon(Icons.paste_rounded, color: t.adaptive(t.primary, t.primaryText)),
                            tooltip: AppText.tr(context, 'Tempel dari Clipboard'),
                            onPressed: () async {
                              final data = await Clipboard.getData('text/plain');
                              if (data?.text != null && data!.text!.isNotEmpty) {
                                _pasteCtrl.text = data.text!;
                                _parseFromPaste(data.text!);
                              }
                            },
                          ),
                          TextButton.icon(
                            onPressed: () {
                              _pasteCtrl.text = _sampleSnippet;
                              _parseFromPaste(_sampleSnippet);
                            },
                            icon: const Icon(Icons.auto_fix_high_rounded,
                                size: 16),
                            label: const Text('Isi Contoh (demo)'),
                          ),
                        ],
                      ),
                      Text(
                        'Tempel langsung kode `const firebaseConfig = { ... }` dari Firebase Console atau URL Endpoint Firestore Anda di bawah ini:',
                        style: TextStyle(
                            fontSize: 12.5, color: t.textMuted),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: t.warningSoft,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(Icons.info_outline_rounded,
                                size: 16, color: t.warningText),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                'Tombol "Isi Contoh" memakai project demo milik '
                                'pengembang, bukan punya Anda. Data bisa ikut '
                                'masuk ke project itu. Untuk toko sendiri, '
                                'tempel firebaseConfig dari console Anda.',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  height: 1.4,
                                  color: t.warningText,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _pasteCtrl,
                        maxLines: 5,
                        onChanged: _parseFromPaste,
                        style: const TextStyle(
                            fontFamily: 'monospace', fontSize: 12.5),
                        decoration: InputDecoration(
                          hintText: AppText.tr(context, 'Paste firebaseConfig = { apiKey: "...", projectId: "..." } atau URL endpoint di sini...'),
                        ),
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        controller: _projectIdCtrl,
                        decoration: InputDecoration(
                          labelText: AppText.tr(context, 'Firebase Project ID (Terdeteksi Otomatis)'),
                          hintText: AppText.tr(context, 'project-id-anda'),
                          prefixIcon: Icon(Icons.folder_special_outlined),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _apiKeyCtrl,
                        decoration: InputDecoration(
                          labelText: AppText.tr(context, 'Web API Key (Opsional / Otomatis)'),
                          hintText: AppText.tr(context, 'AIzaSy...'),
                          prefixIcon: Icon(Icons.key_rounded),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _endpointCtrl,
                        decoration: InputDecoration(
                          labelText: AppText.tr(context, 'Custom Endpoint URL (Opsional)'),
                          hintText: AppText.tr(context, 'Kosongkan jika sudah mengisi Project ID di atas'),
                          prefixIcon: Icon(Icons.link_rounded),
                        ),
                      ),
                      const SizedBox(height: 18),
                      const Text(
                        'Metode Pembayaran Aktif:',
                        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        children: ['Tunai', 'QRIS', 'Transfer', 'Debit', 'E-Wallet']
                            .map((m) => FilterChip(
                                  label: Text(m),
                                  selected: _buildConfig().activePaymentMethods.contains(m),
                                  onSelected: (selected) {
                                    final current = _buildConfig().activePaymentMethods;
                                    final newList = List<String>.from(current);
                                    if (selected) {
                                      if (!newList.contains(m)) newList.add(m);
                                    } else {
                                      newList.remove(m);
                                    }
                                    final cfg = _buildConfig().copyWith(activePaymentMethods: newList);
                                    // Update internal controller atau state untuk trigger rebuild
                                    setState(() {
                                      _pasteCtrl.text = jsonEncode(cfg.toMap()); // Trick agar UI update
                                      _parseFromPaste(_pasteCtrl.text);
                                    });
                                  },
                                ))
                            .toList(),
                      ),
                      const SizedBox(height: 18),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: _testing ? null : _testAndSync,
                              icon: _testing
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                          strokeWidth: 2),
                                    )
                                  : const Icon(Icons.sync_rounded),
                              label: Text(
                                  _testing ? 'Menghubungkan…' : 'Tes & Sync'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: ElevatedButton.icon(
                              onPressed: _saveConfig,
                              icon: const Icon(Icons.save_rounded),
                              label: const Text('Simpan'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Step-by-step Tutorial Card
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Panduan Cara Mendapatkan Endpoint Firebase:',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        '1. Buka https://console.firebase.google.com dan pilih project Anda.\n'
                        '2. Klik ikon Gear (Project Settings) > gulir ke bawah ke bagian "Your apps" > pilih Web App (</>).\n'
                        '3. Copy blok kode `const firebaseConfig = { ... };` lalu Paste langsung ke kotak di atas.\n'
                        '4. Di menu kiri Firebase Console, buka "Firestore Database" > tab "Rules", ubah menjadi:\n'
                        '   allow read, write: if true;\n'
                        '   lalu klik Publish agar aplikasi mobile bisa push data otomatis.',
                        style: TextStyle(
                          fontSize: 12.8,
                          color: t.textMuted,
                          height: 1.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
