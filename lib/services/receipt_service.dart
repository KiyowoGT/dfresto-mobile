import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../models/models.dart';
import '../theme/app_theme.dart';
import 'local_db_service.dart';

@immutable
class ReceiptConfig {
  final String storeName;
  final String address;
  final String phone;
  final String footer;

  const ReceiptConfig({
    this.storeName = "D'Fresto POS",
    this.address = '',
    this.phone = '',
    this.footer = 'Terima kasih atas kunjungan Anda.',
  });

  ReceiptConfig copyWith({
    String? storeName,
    String? address,
    String? phone,
    String? footer,
  }) {
    return ReceiptConfig(
      storeName: storeName ?? this.storeName,
      address: address ?? this.address,
      phone: phone ?? this.phone,
      footer: footer ?? this.footer,
    );
  }

  Map<String, dynamic> toMap() => {
        'storeName': storeName,
        'address': address,
        'phone': phone,
        'footer': footer,
      };

  factory ReceiptConfig.fromMap(Map<String, dynamic> m) {
    final name = (m['storeName'] ?? '').toString().trim();
    final footer = (m['footer'] ?? '').toString().trim();
    return ReceiptConfig(
      storeName: name.isEmpty ? "D'Fresto POS" : name,
      address: (m['address'] ?? '').toString().trim(),
      phone: (m['phone'] ?? '').toString().trim(),
      footer: footer.isEmpty ? 'Terima kasih atas kunjungan Anda.' : footer,
    );
  }
}

/// Mengelola identitas struk, format teks thermal, cetak PDF, simpan PDF, dan bagikan struk.
class ReceiptService extends ChangeNotifier {
  static final ReceiptService instance = ReceiptService._();
  ReceiptService._();

  static const _metaKey = 'receipt_config';
  static const _channel = MethodChannel('dfresto/receipt');
  static const int _lineWidth = 32;

  ReceiptConfig _config = const ReceiptConfig();
  ReceiptConfig get config => _config;

  Future<void> load() async {
    try {
      final raw = LocalDbService.instance.readMeta(_metaKey);
      if (raw == null || raw.isEmpty) {
        _config = const ReceiptConfig();
        return;
      }
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        _config = ReceiptConfig.fromMap(decoded);
        notifyListeners();
      }
    } catch (_) {
      _config = const ReceiptConfig();
    }
  }

  Future<void> saveConfig(ReceiptConfig next) async {
    final clean = ReceiptConfig(
      storeName: next.storeName.trim().isEmpty ? "D'Fresto POS" : next.storeName.trim(),
      address: next.address.trim(),
      phone: next.phone.trim(),
      footer: next.footer.trim().isEmpty
          ? 'Terima kasih atas kunjungan Anda.'
          : next.footer.trim(),
    );
    _config = clean;
    notifyListeners();
    try {
      await LocalDbService.instance.writeMeta(_metaKey, jsonEncode(clean.toMap()));
    } catch (_) {
      // Abaikan bila DB lokal belum diinisialisasi pada tes terisolasi.
    }
  }

  Future<void> resetConfig() => saveConfig(const ReceiptConfig());

  static String _center(String text, int width) {
    final trimmed = text.trim();
    if (trimmed.length >= width) return trimmed;
    final pad = (width - trimmed.length) ~/ 2;
    return '${' ' * pad}$trimmed';
  }

  static String _pair(String left, String right, int width) {
    final l = left.trim();
    final r = right.trim();
    final space = width - l.length - r.length;
    if (space >= 1) return '$l${' ' * space}$r';
    final maxLeft = (width - r.length - 1).clamp(1, width);
    final clipped = l.length > maxLeft ? l.substring(0, maxLeft) : l;
    return '$clipped $r';
  }

  static List<String> _wrap(String text, int width) {
    final words = text.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
    final out = <String>[];
    var current = '';
    for (final w in words) {
      if (current.isEmpty) {
        current = w;
      } else if (current.length + 1 + w.length <= width) {
        current = '$current $w';
      } else {
        out.add(current);
        current = w;
      }
    }
    if (current.isNotEmpty) out.add(current);
    return out;
  }

  /// Menghasilkan teks struk thermal 32 kolom untuk PDF, print, dan berbagi teks.
  static String formatPlainText(TransactionModel tx, ReceiptConfig cfg) {
    final sep = '-' * _lineWidth;
    final lines = <String>[];

    for (final l in _wrap(cfg.storeName, _lineWidth)) {
      lines.add(_center(l, _lineWidth));
    }
    if (cfg.address.isNotEmpty) {
      for (final l in _wrap(cfg.address, _lineWidth)) {
        lines.add(_center(l, _lineWidth));
      }
    }
    if (cfg.phone.isNotEmpty) {
      lines.add(_center(cfg.phone, _lineWidth));
    }

    lines.add(sep);
    lines.add(_pair('No.', tx.invoice, _lineWidth));
    lines.add(_pair('Waktu', AppFormat.dateTime(tx.date), _lineWidth));
    lines.add(_pair('Kasir', tx.cashierName, _lineWidth));
    lines.add(_pair('Tipe', tx.takeaway ? 'Dibungkus' : 'Makan di Tempat', _lineWidth));
    lines.add(sep);

    for (final item in tx.items) {
      lines.add(item.name);
      final left = '${item.qty} x ${AppFormat.rupiah(item.price)}';
      lines.add(_pair(left, AppFormat.rupiah(item.subtotal), _lineWidth));
      if (item.note.trim().isNotEmpty) {
        for (final nl in _wrap('Catatan: ${item.note.trim()}', _lineWidth - 2)) {
          lines.add('  $nl');
        }
      }
    }

    lines.add(sep);
    if (tx.discount > 0) {
      lines.add(_pair('Subtotal', AppFormat.rupiah(tx.total + tx.discount), _lineWidth));
      lines.add(_pair('Diskon', '-${AppFormat.rupiah(tx.discount)}', _lineWidth));
    }
    lines.add(_pair('TOTAL', AppFormat.rupiah(tx.total), _lineWidth));
    lines.add(_pair('Bayar (${tx.paymentMethod})', AppFormat.rupiah(tx.cashReceived), _lineWidth));
    lines.add(_pair('Kembali', AppFormat.rupiah(tx.changeAmount), _lineWidth));

    if (tx.voided) {
      lines.add(sep);
      lines.add(_center('*** TRANSAKSI DIBATALKAN ***', _lineWidth));
      if (tx.voidReason.trim().isNotEmpty) {
        for (final l in _wrap('Alasan: ${tx.voidReason.trim()}', _lineWidth)) {
          lines.add(_center(l, _lineWidth));
        }
      }
      if (tx.voidedBy.trim().isNotEmpty) {
        lines.add(_center('Oleh: ${tx.voidedBy.trim()}', _lineWidth));
      }
    }

    lines.add(sep);
    if (cfg.footer.isNotEmpty) {
      for (final l in _wrap(cfg.footer, _lineWidth)) {
        lines.add(_center(l, _lineWidth));
      }
    }
    return lines.join('\n');
  }

  /// Tangkap widget ThermalReceiptCard menjadi PNG bytes beresolusi tinggi.
  static Future<Uint8List?> captureWidgetPng(GlobalKey boundaryKey) async {
    final obj = boundaryKey.currentContext?.findRenderObject();
    if (obj is! RenderRepaintBoundary) return null;
    final img = await obj.toImage(pixelRatio: 3.0);
    final byteData = await img.toByteData(format: ui.ImageByteFormat.png);
    return byteData?.buffer.asUint8List();
  }

  static String safeFileSlug(String invoice) =>
      invoice.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');

  Future<bool> printReceipt(TransactionModel tx, {ReceiptConfig? config}) async {
    final cfg = config ?? _config;
    final text = formatPlainText(tx, cfg);
    final ok = await _channel.invokeMethod<bool>('printReceipt', {
      'title': 'Struk_${safeFileSlug(tx.invoice)}',
      'text': text,
    });
    return ok ?? false;
  }

  /// Mengembalikan nama file bila berhasil disimpan, atau null jika pengguna membatalkan.
  Future<String?> saveReceiptPdf(TransactionModel tx, {ReceiptConfig? config}) async {
    final cfg = config ?? _config;
    final text = formatPlainText(tx, cfg);
    return _channel.invokeMethod<String>('saveReceiptPdf', {
      'name': 'struk_${safeFileSlug(tx.invoice)}.pdf',
      'text': text,
    });
  }

  Future<bool> shareText(TransactionModel tx, {ReceiptConfig? config}) async {
    final cfg = config ?? _config;
    final text = formatPlainText(tx, cfg);
    final ok = await _channel.invokeMethod<bool>('shareText', {
      'subject': 'Struk ${tx.invoice}',
      'text': text,
    });
    return ok ?? false;
  }

  Future<bool> shareImage({
    required Uint8List pngBytes,
    required TransactionModel tx,
    ReceiptConfig? config,
  }) async {
    final cfg = config ?? _config;
    final ok = await _channel.invokeMethod<bool>('shareImage', {
      'bytes': pngBytes,
      'fileName': 'struk_${safeFileSlug(tx.invoice)}.png',
      'text': 'Struk ${tx.invoice} - ${cfg.storeName} (${AppFormat.rupiah(tx.total)})',
    });
    return ok ?? false;
  }
}
