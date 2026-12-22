import 'package:flutter/material.dart' hide Text;

import '../l10n/app_text.dart';
import '../models/models.dart';
import '../services/receipt_service.dart';
import '../shared/text.dart';
import '../theme/app_theme.dart';

/// Tampilan kertas struk thermal (hitam di atas putih) agar tetap terbaca jelas
/// baik di layar (mode terang/gelap) maupun saat ditangkap sebagai gambar PNG.
class ThermalReceiptCard extends StatelessWidget {
  final TransactionModel transaction;
  final ReceiptConfig config;

  const ThermalReceiptCard({
    super.key,
    required this.transaction,
    required this.config,
  });

  static const _paper = Colors.white;
  static const _ink = Color(0xFF111827);
  static const _inkMuted = Color(0xFF374151);
  static const _voidBg = Color(0xFFFEE2E2);
  static const _voidInk = Color(0xFF991B1B);

  @override
  Widget build(BuildContext context) {
    final tx = transaction;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      decoration: BoxDecoration(
        color: _paper,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFCBD5E1), width: 1.2),
      ),
      child: DefaultTextStyle(
        style: const TextStyle(
          fontFamily: 'monospace',
          color: _ink,
          fontSize: 12.5,
          height: 1.38,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              config.storeName,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 15.5,
                fontWeight: FontWeight.w900,
                color: _ink,
              ),
            ),
            if (config.address.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                config.address,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 11.5,
                  color: _inkMuted,
                ),
              ),
            ],
            if (config.phone.isNotEmpty) ...[
              const SizedBox(height: 1),
              Text(
                config.phone,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 11.5,
                  color: _inkMuted,
                ),
              ),
            ],
            const SizedBox(height: 10),
            const _DashedRule(),
            const SizedBox(height: 8),
            _metaRow(AppText.tr(context, 'No. Struk'), tx.invoice),
            _metaRow(AppText.tr(context, 'Waktu'), AppFormat.dateTime(tx.date)),
            _metaRow(AppText.tr(context, 'Kasir'), tx.cashierName),
            _metaRow(
              AppText.tr(context, 'Status'),
              tx.takeaway
                  ? AppText.tr(context, 'Dibungkus')
                  : AppText.tr(context, 'Makan di Tempat'),
            ),
            const SizedBox(height: 8),
            const _DashedRule(),
            const SizedBox(height: 8),
            ...tx.items.map(
              (item) => Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      item.name,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: _ink,
                      ),
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            AppText.trf(context, '{0} x {1}', [
                              item.qty.toString(),
                              AppFormat.rupiah(item.price),
                            ]),
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 11.5,
                              color: _inkMuted,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          AppFormat.rupiah(item.subtotal),
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: _ink,
                          ),
                        ),
                      ],
                    ),
                    if (item.note.trim().isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(left: 8, top: 1),
                        child: Text(
                          AppText.trf(context, 'Catatan: {0}', [item.note.trim()]),
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 11,
                            fontStyle: FontStyle.italic,
                            color: _inkMuted,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 4),
            const _DashedRule(),
            const SizedBox(height: 8),
            if (tx.discount > 0) ...[
              _totalRow(
                AppText.tr(context, 'Subtotal'),
                AppFormat.rupiah(tx.total + tx.discount),
              ),
              const SizedBox(height: 3),
              _totalRow(
                AppText.tr(context, 'Diskon'),
                '-${AppFormat.rupiah(tx.discount)}',
              ),
              const SizedBox(height: 4),
            ],
            _totalRow(
              AppText.tr(context, 'TOTAL'),
              AppFormat.rupiah(tx.total),
              bold: true,
              fontSize: 14,
            ),
            const SizedBox(height: 4),
            _totalRow(
              AppText.trf(context, 'Bayar ({0})', [tx.paymentMethod]),
              AppFormat.rupiah(tx.cashReceived),
            ),
            const SizedBox(height: 3),
            _totalRow(
              AppText.tr(context, 'Kembalian'),
              AppFormat.rupiah(tx.changeAmount),
            ),
            if (tx.voided) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: _voidBg,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: _voidInk),
                ),
                child: Column(
                  children: [
                    Text(
                      AppText.tr(context, 'TRANSAKSI DIBATALKAN'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 11.5,
                        fontWeight: FontWeight.w900,
                        color: _voidInk,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      AppText.trf(
                        context,
                        '{0} • oleh {1}',
                        [tx.voidReason, tx.voidedBy],
                      ),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 11,
                        color: _voidInk,
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 10),
            const _DashedRule(),
            const SizedBox(height: 8),
            Text(
              config.footer,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 11.5,
                color: _inkMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _metaRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontFamily: 'monospace',
              fontSize: 11.5,
              color: _inkMuted,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: _ink,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _totalRow(
    String label,
    String value, {
    bool bold = false,
    double fontSize = 12,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontFamily: 'monospace',
              fontSize: fontSize,
              fontWeight: bold ? FontWeight.w900 : FontWeight.w600,
              color: bold ? _ink : _inkMuted,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          value,
          style: TextStyle(
            fontFamily: 'monospace',
            fontSize: fontSize,
            fontWeight: bold ? FontWeight.w900 : FontWeight.w700,
            color: _ink,
          ),
        ),
      ],
    );
  }
}

class _DashedRule extends StatelessWidget {
  const _DashedRule();

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final count = (constraints.maxWidth / 7).floor().clamp(10, 80);
        return Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: List.generate(
            count,
            (_) => Container(
              width: 4,
              height: 1,
              color: const Color(0xFF94A3B8),
            ),
          ),
        );
      },
    );
  }
}
