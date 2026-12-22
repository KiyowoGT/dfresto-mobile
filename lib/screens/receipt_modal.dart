import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';

import '../core/theme/app_theme_extension.dart';
import '../l10n/app_text.dart';
import '../models/models.dart';
import '../services/auth_service.dart';
import '../services/local_db_service.dart';
import '../services/receipt_service.dart';
import '../shared/text.dart';
import '../theme/app_theme.dart';
import '../widgets/thermal_receipt_card.dart';

class ReceiptModal extends StatefulWidget {
  final TransactionModel transaction;
  final bool fromHistory;

  const ReceiptModal({
    super.key,
    required this.transaction,
    this.fromHistory = false,
  });

  @override
  State<ReceiptModal> createState() => _ReceiptModalState();
}

class _ReceiptModalState extends State<ReceiptModal> {
  final _captureKey = GlobalKey();
  bool _busy = false;

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _printPdf() async {
    setState(() => _busy = true);
    try {
      await ReceiptService.instance.printReceipt(widget.transaction);
    } on MissingPluginException {
      if (!mounted) return;
      _toast(AppText.tr(context, 'Fitur cetak PDF hanya tersedia di perangkat Android.'));
    } catch (e) {
      if (!mounted) return;
      _toast(AppText.trf(context, 'Gagal mencetak struk: {0}', [e]));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _savePdf() async {
    setState(() => _busy = true);
    try {
      final saved = await ReceiptService.instance.saveReceiptPdf(widget.transaction);
      if (saved != null && mounted) {
        _toast(AppText.trf(context, 'Struk PDF disimpan: {0}', [saved]));
      }
    } on MissingPluginException {
      if (!mounted) return;
      _toast(AppText.tr(context, 'Fitur simpan PDF hanya tersedia di perangkat Android.'));
    } catch (e) {
      if (!mounted) return;
      _toast(AppText.trf(context, 'Gagal menyimpan PDF: {0}', [e]));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _shareText() async {
    setState(() => _busy = true);
    try {
      await ReceiptService.instance.shareText(widget.transaction);
    } on MissingPluginException {
      await _copyText();
    } catch (e) {
      if (!mounted) return;
      _toast(AppText.trf(context, 'Gagal membagikan struk: {0}', [e]));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _shareImage() async {
    setState(() => _busy = true);
    try {
      final bytes = await ReceiptService.captureWidgetPng(_captureKey);
      if (!mounted) return;
      if (bytes == null) {
        _toast(AppText.tr(context, 'Gagal membuat gambar struk.'));
        return;
      }
      await ReceiptService.instance.shareImage(
        pngBytes: bytes,
        tx: widget.transaction,
      );
    } on MissingPluginException {
      if (!mounted) return;
      _toast(AppText.tr(context, 'Fitur bagikan gambar hanya tersedia di perangkat Android.'));
    } catch (e) {
      if (!mounted) return;
      _toast(AppText.trf(context, 'Gagal membagikan gambar struk: {0}', [e]));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _copyText() async {
    final text = ReceiptService.formatPlainText(
      widget.transaction,
      ReceiptService.instance.config,
    );
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    _toast(AppText.tr(context, 'Teks struk disalin ke clipboard.'));
  }

  void _openShareOptions() {
    final t = context.appTokens;
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheetCtx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              AppText.tr(sheetCtx, 'Bagikan Struk'),
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: t.textDark,
              ),
            ),
            const SizedBox(height: 8),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.image_outlined, color: t.primaryText),
              title: Text(
                AppText.tr(sheetCtx, 'Bagikan Gambar Struk (PNG)'),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                AppText.tr(sheetCtx, 'Cocok dikirim ke WhatsApp pembeli'),
                style: const TextStyle(fontSize: 12),
              ),
              onTap: () {
                Navigator.of(sheetCtx).pop();
                _shareImage();
              },
            ),
            const Divider(height: 1),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.text_snippet_outlined, color: t.textDark),
              title: Text(
                AppText.tr(sheetCtx, 'Bagikan Teks Struk'),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                AppText.tr(sheetCtx, 'Kirim rincian pesanan sebagai pesan teks'),
                style: const TextStyle(fontSize: 12),
              ),
              onTap: () {
                Navigator.of(sheetCtx).pop();
                _shareText();
              },
            ),
            const Divider(height: 1),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.copy_rounded, color: t.textDark),
              title: Text(
                AppText.tr(sheetCtx, 'Salin Teks Struk'),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                AppText.tr(sheetCtx, 'Tempel ke aplikasi chat atau catatan'),
                style: const TextStyle(fontSize: 12),
              ),
              onTap: () {
                Navigator.of(sheetCtx).pop();
                _copyText();
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.appTokens;
    final tx = widget.transaction;
    final isVoid = tx.voided;

    return Dialog(
      backgroundColor: t.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 420,
          maxHeight: MediaQuery.of(context).size.height * 0.88,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
              decoration: BoxDecoration(
                color: isVoid ? const Color(0xFF991B1B) : const Color(0xFF047857),
                borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.2),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      isVoid ? Icons.undo_rounded : Icons.receipt_long_rounded,
                      color: Colors.white,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isVoid
                              ? AppText.tr(context, 'Struk Dibatalkan')
                              : widget.fromHistory
                                  ? AppText.tr(context, 'Struk Transaksi')
                                  : AppText.tr(context, 'Transaksi Berhasil!'),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          AppText.trf(context, 'Tersimpan di database lokal • {0}', [tx.invoice]),
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.92),
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: AppText.tr(context, 'Tutup'),
                    onPressed: () => Navigator.of(context).pop(),
                    constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                    icon: const Icon(Icons.close_rounded, color: Colors.white),
                  ),
                ],
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                child: ListenableBuilder(
                  listenable: ReceiptService.instance,
                  builder: (context, _) => RepaintBoundary(
                    key: _captureKey,
                    child: ThermalReceiptCard(
                      transaction: tx,
                      config: ReceiptService.instance.config,
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _busy ? null : _printPdf,
                          icon: const Icon(Icons.print_rounded, size: 18),
                          label: Text(AppText.tr(context, 'Cetak / PDF')),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 48),
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _busy ? null : _savePdf,
                          icon: const Icon(Icons.picture_as_pdf_rounded, size: 18),
                          label: Text(AppText.tr(context, 'Simpan PDF')),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 48),
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: _busy ? null : _openShareOptions,
                    icon: const Icon(Icons.share_rounded, size: 18),
                    label: Text(AppText.tr(context, 'Bagikan Struk')),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(double.infinity, 48),
                    ),
                  ),
                  if (!tx.voided && _canVoid()) ...[
                    const SizedBox(height: 8),
                    TextButton.icon(
                      onPressed: _busy ? null : () => _void(context, tx),
                      icon: Icon(Icons.undo_rounded, size: 18, color: t.dangerText),
                      label: Text(
                        AppText.tr(context, 'Batalkan Transaksi (Void)'),
                        style: TextStyle(color: t.dangerText),
                      ),
                      style: TextButton.styleFrom(
                        minimumSize: const Size(double.infinity, 44),
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  ElevatedButton.icon(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: Icon(
                      widget.fromHistory ? Icons.check_rounded : Icons.add_rounded,
                      size: 20,
                    ),
                    label: Text(
                      widget.fromHistory
                          ? AppText.tr(context, 'Tutup')
                          : AppText.tr(context, 'Transaksi Baru'),
                    ),
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size(double.infinity, 50),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  static bool _canVoid() {
    final u = AuthService.instance.currentUser;
    return u != null &&
        (u.role == 'owner' ||
            u.role == 'manajer' ||
            u.hasPermission(AppPermission.laporan));
  }

  static Future<void> _void(BuildContext context, TransactionModel tx) async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('Batalkan Transaksi?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              AppText.trf(
                context,
                '{0} senilai {1} akan dibatalkan. Stok dikembalikan dan omzet dikurangi.',
                [tx.invoice, AppFormat.rupiah(tx.total)],
              ),
              style: const TextStyle(fontSize: 12.5, height: 1.4),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              autofocus: true,
              decoration: InputDecoration(
                labelText: AppText.tr(context, 'Alasan pembatalan'),
                hintText: AppText.tr(context, 'salah input, pembeli batal…'),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Tidak'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Batalkan Transaksi'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;

    final actor = AuthService.instance.currentUser;
    if (actor == null) return;
    try {
      await LocalDbService.instance.voidTransaction(
        id: tx.id,
        reason: ctrl.text.trim().isEmpty ? 'Tanpa alasan' : ctrl.text.trim(),
        actor: actor,
      );
      if (!context.mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppText.trf(context, 'Transaksi {0} dibatalkan.', [tx.invoice]),
          ),
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceAll('Exception: ', ''))),
      );
    }
  }
}
