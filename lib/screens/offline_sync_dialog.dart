import 'package:flutter/material.dart' hide Text;
import '../l10n/app_text.dart';

import '../shared/text.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../core/theme/app_theme_extension.dart';
import '../services/auth_service.dart';
import '../services/offline_sync_service.dart';
import 'invite_scan_screen.dart';

class OfflineSyncDialog extends StatefulWidget {
  const OfflineSyncDialog({super.key});

  static Future<void> show(BuildContext context) {
    return showDialog(
      context: context,
      builder: (_) => const OfflineSyncDialog(),
    );
  }

  @override
  State<OfflineSyncDialog> createState() => _OfflineSyncDialogState();
}

class _OfflineSyncDialogState extends State<OfflineSyncDialog> with SingleTickerProviderStateMixin {
  late TabController _tabCtrl;
  final _inputCtrl = TextEditingController();
  String _outgoingQrData = '';
  String? _statusMessage;
  bool _isSuccess = false;

  @override
  void initState() {
    super.initState();
    final isOwner = AuthService.instance.currentUser?.role == 'owner';
    _tabCtrl = TabController(length: 2, vsync: this, initialIndex: isOwner ? 0 : 1);
    _generateOutgoingData(isOwner);
  }

  void _generateOutgoingData(bool isOwner) {
    setState(() {
      if (isOwner) {
        _outgoingQrData = OfflineSyncService.createCatalogSyncPayload();
      } else {
        _outgoingQrData = OfflineSyncService.createSalesSyncPayload();
      }
    });
  }

  Future<void> _handleIncomingPayload(String rawText) async {
    final text = rawText.trim();
    if (text.isEmpty) return;

    final isOwner = AuthService.instance.currentUser?.role == 'owner';

    try {
      if (isOwner) {
        // Owner menerima transaksi dari Kasir
        final count = await OfflineSyncService.mergeSalesFromPayload(text);
        setState(() {
          _statusMessage = 'Berhasil menggabungkan $count transaksi baru dari kasir.';
          _isSuccess = true;
          _inputCtrl.clear();
        });
      } else {
        // Kasir menerima katalog dari Owner
        final check = OfflineSyncService.inspectCatalogPayload(text);
        if (check == null) {
          throw const FormatException('Format kode QR / tautan katalog tidak dikenali.');
        }

        // Pengecekan Akun & ID
        bool wipeOldData = false;
        if (!check.isUserMatched && check.incomingUser != null) {
          if (!mounted) return;
          final choice = await showDialog<String>(
            context: context,
            barrierDismissible: false,
            builder: (ctx) => AlertDialog(
              title: const Text('Akun Berbeda Terdeteksi'),
              content: Text(
                AppText.trf(
                  context,
                  'Akun dalam kode QR ({0}) berbeda dengan akun yang sedang aktif saat ini.\n\nApakah Anda ingin menghapus data akun lama secara permanen, atau hanya beralih akun?',
                  [check.incomingUsername],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, 'keep'),
                  child: const Text('Hanya Beralih'),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: context.appTokens.danger),
                  onPressed: () => Navigator.pop(ctx, 'wipe'),
                  child: const Text('Hapus Akun Lama', style: TextStyle(color: Colors.white)),
                ),
              ],
            ),
          );

          if (choice == null) return;
          wipeOldData = (choice == 'wipe');
        }

        await OfflineSyncService.applyCatalogSync(check, wipeOldAccountData: wipeOldData);

        setState(() {
          _statusMessage = 'Katalog berhasil disinkronkan (${check.incomingMenus.length} menu aktif).';
          _isSuccess = true;
          _inputCtrl.clear();
        });
      }
    } catch (e) {
      setState(() {
        _statusMessage = 'Gagal memproses: ${e.toString().replaceAll("Exception: ", "")}';
        _isSuccess = false;
      });
    }
  }

  Future<void> _openCameraScanner() async {
    final code = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => const InviteScanScreen()),
    );
    if (code != null && code.isNotEmpty) {
      _inputCtrl.text = code;
      await _handleIncomingPayload(code);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.appTokens;
    final isOwner = AuthService.instance.currentUser?.role == 'owner';

    return Dialog(
      backgroundColor: t.surface,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: t.primaryLight,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(Icons.sync_alt_rounded, color: t.adaptive(t.primary, t.primaryText)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isOwner ? 'Sinkronisasi Toko (P2P)' : 'Sinkronisasi Kasir (P2P)',
                          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16, color: t.textDark),
                        ),
                        Text(
                          isOwner ? 'Kirim katalog menu & terima setoran kasir' : 'Ambil menu dari Owner & kirim transaksi',
                          style: TextStyle(fontSize: 12, color: t.textMuted),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              TabBar(
                controller: _tabCtrl,
                indicatorColor: t.primary,
                labelColor: t.adaptive(t.primary, t.primaryText),
                unselectedLabelColor: t.textMuted,
                tabs: [
                  Tab(text: isOwner ? 'Bagikan Menu' : 'QR Penjualan'),
                  Tab(text: isOwner ? 'Terima Penjualan' : 'Scan / Ambil Menu'),
                ],
              ),
              const SizedBox(height: 16),
              SizedBox(
                height: 340,
                child: TabBarView(
                  controller: _tabCtrl,
                  children: [
                    // Tab 1: Tampilkan QR / Tautan Keluar
                    SingleChildScrollView(
                      child: Column(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: t.border),
                            ),
                            child: QrImageView(
                              data: _outgoingQrData,
                              version: QrVersions.auto,
                              size: 190,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              OutlinedButton.icon(
                                icon: const Icon(Icons.copy_rounded, size: 16),
                                label: const Text('Salin Tautan Teks'),
                                onPressed: () {
                                  Clipboard.setData(ClipboardData(text: _outgoingQrData));
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(content: Text('Tautan berhasil disalin ke clipboard!')),
                                  );
                                },
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),

                    // Tab 2: Masukkan QR / Tautan Masuk
                    SingleChildScrollView(
                      child: Column(
                        children: [
                          ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: t.primary,
                              foregroundColor: Colors.white,
                              minimumSize: const Size.fromHeight(45),
                            ),
                            icon: const Icon(Icons.qr_code_scanner_rounded),
                            label: Text(isOwner ? 'Scan QR Kasir' : 'Scan QR Menu dari Owner'),
                            onPressed: _openCameraScanner,
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              const Expanded(child: Divider()),
                              Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 8),
                                child: Text('ATAU TEMPEL TAUTAN', style: TextStyle(fontSize: 10, color: t.textMuted)),
                              ),
                              const Expanded(child: Divider()),
                            ],
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _inputCtrl,
                            maxLines: 3,
                            decoration: InputDecoration(
                              hintText: isOwner
                                  ? 'Tempel teks laporan DFRSAL1-... dari kasir di sini'
                                  : 'Tempel tautan update DFRCAT1-... atau DFRJOIN1-... di sini',
                              border: const OutlineInputBorder(),
                            ),
                          ),
                          const SizedBox(height: 12),
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(minimumSize: const Size.fromHeight(42)),
                            onPressed: () => _handleIncomingPayload(_inputCtrl.text),
                            child: const Text('Proses & Sinkronkan Data'),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (_statusMessage != null) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: _isSuccess ? t.successSoft : t.dangerSoft,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    _statusMessage!,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: _isSuccess ? t.success : t.danger,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
