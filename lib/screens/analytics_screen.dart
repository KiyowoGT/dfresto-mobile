import 'package:flutter/material.dart' hide Text;
import '../l10n/app_text.dart';

import '../core/theme/app_theme_extension.dart';
import '../shared/text.dart';
import '../models/models.dart';
import '../services/local_db_service.dart';
import '../theme/app_theme.dart';
import 'receipt_modal.dart';

/// Halaman Laporan Keuangan Lengkap D'Fresto:
/// 1. Filter Rentang Waktu (Hari Ini, 7 Hari, 30 Hari, Semua)
/// 2. Ringkasan 5 KPI (Omzet, Pengeluaran, Laba Bersih, Nilai Aset Stok, Total Transaksi)
/// 3. Grafik Bar Performa Harian (Pendapatan vs Pengeluaran vs Laba)
/// 4. Rincian Pemasukan Kasir & Menu Terlaris
/// 5. Rincian Pengeluaran: Pembelian Stok vs Biaya Operasional Toko
/// 6. Status & Estimasi Nilai Stok Bahan
class AnalyticsScreen extends StatefulWidget {
  const AnalyticsScreen({super.key});

  @override
  State<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends State<AnalyticsScreen> {
  String _range = '7d'; // 'today' | '7d' | '30d' | 'all'

  DateTime? _getStartDate() {
    final now = DateTime.now();
    switch (_range) {
      case 'today':
        return DateTime(now.year, now.month, now.day);
      case '7d':
        return DateTime(now.year, now.month, now.day)
            .subtract(const Duration(days: 6));
      case '30d':
        return DateTime(now.year, now.month, now.day)
            .subtract(const Duration(days: 29));
      case 'all':
      default:
        return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: LocalDbService.instance,
      builder: (context, _) {
        final db = LocalDbService.instance;
        final allTxs = db.allTransactions();
        final allExps = db.expenses;
        final allStocks = db.stockItems;

        final startDate = _getStartDate();

        final ranged = startDate == null
            ? allTxs
            : allTxs.where((t) {
                final d = DateTime.tryParse(t.date);
                return d != null && !d.isBefore(startDate);
              }).toList();
        // Transaksi void tidak dihitung omzet, hanya ditampilkan terpisah.
        final voidedTxs = ranged.where((t) => t.voided).toList();
        final txs = ranged.where((t) => !t.voided).toList();

        final exps = startDate == null
            ? allExps
            : allExps.where((e) {
                final d = DateTime.tryParse(e.date);
                return d != null && !d.isBefore(startDate);
              }).toList();

        // 1. KPI Calculations
        final totalOmzet = txs.fold<int>(0, (s, t) => s + t.total);
        final totalVoid = voidedTxs.fold<int>(0, (s, t) => s + t.total);
        final totalPengeluaran = exps.fold<int>(0, (s, e) => s + e.amount);
        final labaBersih = totalOmzet - totalPengeluaran;
        final totalNilaiStok = allStocks.fold<int>(
            0, (s, item) => s + (item.currentStock * item.pricePerUnit));

        // 2. Breakdown Pengeluaran: Pembelian Stok vs Biaya Operasional Toko
        final stockExpenses = exps
            .where((e) =>
                e.name.toLowerCase().contains('stok') ||
                e.description.toLowerCase().contains('beli') ||
                e.description.toLowerCase().contains('supplier'))
            .toList();
        final operationalExpenses = exps
            .where((e) => !stockExpenses.contains(e))
            .toList();

        final totalBeliStok =
            stockExpenses.fold<int>(0, (s, e) => s + e.amount);
        final totalBiayaOps =
            operationalExpenses.fold<int>(0, (s, e) => s + e.amount);

        // 3. Rekap Harian untuk Grafik (Group by YYYY-MM-DD)
        final dailyMap = <String, _DailyStat>{};
        for (final t in txs) {
          final day = t.date.length >= 10 ? t.date.substring(0, 10) : t.date;
          final stat = dailyMap.putIfAbsent(day, () => _DailyStat(day));
          stat.income += t.total;
          stat.txCount++;
        }
        for (final e in exps) {
          final day = e.date.length >= 10 ? e.date.substring(0, 10) : e.date;
          final stat = dailyMap.putIfAbsent(day, () => _DailyStat(day));
          stat.expense += e.amount;
        }

        final dailyList = dailyMap.values.toList()
          ..sort((a, b) => a.date.compareTo(b.date));

        // 4. Menu Terlaris
        final itemSales = <String, _ItemSaleStat>{};
        for (final t in txs) {
          for (final item in t.items) {
            final stat = itemSales.putIfAbsent(
                item.menuId, () => _ItemSaleStat(item.name));
            stat.qtySold += item.qty;
            stat.revenue += item.subtotal;
          }
        }
        final topItems = itemSales.values.toList()
          ..sort((a, b) => b.qtySold.compareTo(a.qtySold));

        // 5. Metode Bayar
        final cashTxs = txs
            .where((t) => t.paymentMethod.toLowerCase() == 'tunai')
            .length;
        final nonCashTxs = txs.length - cashTxs;

        final t = context.appTokens;
        return Scaffold(
          backgroundColor: t.background,
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
            children: [
              // Filter Chips
              _buildFilterChips(),
              const SizedBox(height: 12),

              if (voidedTxs.isNotEmpty) ...[
                Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: t.dangerSoft,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.undo_rounded,
                          color: t.danger, size: 18),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          AppText.trf(
                            context,
                            '{0} transaksi dibatalkan ({1}) — tidak masuk omzet.',
                            [voidedTxs.length, AppFormat.rupiah(totalVoid)],
                          ),
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: t.danger,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              // KPI Summary Banner
              _buildMainKpiCard(
                totalOmzet: totalOmzet,
                totalPengeluaran: totalPengeluaran,
                labaBersih: labaBersih,
                totalNilaiStok: totalNilaiStok,
                txCount: txs.length,
              ),
              const SizedBox(height: 18),

              // Breakdown Biaya: Stok vs Operasional Toko
              _buildExpenseBreakdownCard(
                totalPengeluaran: totalPengeluaran,
                totalBeliStok: totalBeliStok,
                totalBiayaOps: totalBiayaOps,
              ),
              const SizedBox(height: 18),

              // Grafik Bar Performa Keuangan
              _buildChartSection(dailyList),
              const SizedBox(height: 18),

              // Menu Terlaris & Metode Pembayaran
              _buildSalesBreakdown(topItems, cashTxs, nonCashTxs, txs.length),
              const SizedBox(height: 18),

              // Riwayat Pengeluaran Detail (Pembelian Stok vs Biaya Operasional)
              _buildExpenseDetailSection(
                stockExpenses: stockExpenses,
                operationalExpenses: operationalExpenses,
              ),
              const SizedBox(height: 18),

              // Riwayat Transaksi Kasir
              _buildTransactionList([...voidedTxs, ...txs]),
            ],
          ),
        );
      },
    );
  }

  Widget _buildFilterChips() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          _filterChip('Hari Ini', 'today'),
          const SizedBox(width: 8),
          _filterChip('7 Hari Terakhir', '7d'),
          const SizedBox(width: 8),
          _filterChip('30 Hari Terakhir', '30d'),
          const SizedBox(width: 8),
          _filterChip('Semua Waktu', 'all'),
        ],
      ),
    );
  }

  Widget _filterChip(String label, String value) {
    final active = _range == value;
    return ChoiceChip(
      label: Text(label),
      selected: active,
      showCheckmark: false,
      onSelected: (_) => setState(() => _range = value),
    );
  }

  Widget _buildMainKpiCard({
    required int totalOmzet,
    required int totalPengeluaran,
    required int labaBersih,
    required int totalNilaiStok,
    required int txCount,
  }) {
    final isProfit = labaBersih >= 0;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF1E293B), Color(0xFF0F172A)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Estimasi Laba Bersih Periode Ini',
            style: TextStyle(color: Colors.white70, fontSize: 12),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Text(
                AppFormat.rupiah(labaBersih),
                style: TextStyle(
                  color: isProfit
                      ? const Color(0xFF34D399)
                      : const Color(0xFFF87171),
                  fontSize: 26,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: isProfit
                      ? const Color(0xFF065F46)
                      : const Color(0xFF7F1D1D),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  isProfit ? 'SURPLUS' : 'DEFISIT',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w900,
                    color: isProfit
                        ? const Color(0xFFA7F3D0)
                        : const Color(0xFFFECACA),
                  ),
                ),
              ),
            ],
          ),
          const Divider(color: Colors.white12, height: 24),
          Row(
            children: [
              Expanded(
                child: _subKpi(
                  'Pemasukan (Omzet)',
                  AppFormat.rupiah(totalOmzet),
                  '$txCount Transaksi',
                  const Color(0xFF34D399),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _subKpi(
                  'Total Pengeluaran',
                  AppFormat.rupiah(totalPengeluaran),
                  'Stok + Operasional',
                  const Color(0xFFF87171),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _subKpi(
                  'Nilai Aset Stok Bahan',
                  AppFormat.rupiah(totalNilaiStok),
                  'Modal Barang di Gudang',
                  const Color(0xFF38BDF8),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _subKpi(
                  'Rata-rata Order',
                  txCount > 0 ? AppFormat.rupiah(totalOmzet ~/ txCount) : 'Rp 0',
                  'Per Transaksi',
                  const Color(0xFFFBBF24),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _subKpi(String label, String value, String sub, Color accent) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: const TextStyle(color: Colors.white60, fontSize: 10.5)),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(
              color: accent,
              fontSize: 13.5,
              fontWeight: FontWeight.w900,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          Text(sub,
              style: const TextStyle(color: Colors.white38, fontSize: 9.5)),
        ],
      ),
    );
  }

  Widget _buildExpenseBreakdownCard({
    required int totalPengeluaran,
    required int totalBeliStok,
    required int totalBiayaOps,
  }) {
    final t = context.appTokens;
    final stokColor = t.adaptive(const Color(0xFF0284C7), const Color(0xFF38BDF8));
    final opsColor = t.adaptive(const Color(0xFFEA580C), const Color(0xFFFB923C));
    final stokPct = totalPengeluaran > 0
        ? (totalBeliStok / totalPengeluaran * 100).toInt()
        : 0;
    final opsPct = totalPengeluaran > 0 ? (100 - stokPct) : 0;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: t.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Rincian Komposisi Pengeluaran',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: t.textDark,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Memisahkan modal belanja bahan makanan dengan biaya operasional toko.',
            style: TextStyle(fontSize: 11.5, color: t.textMuted),
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: SizedBox(
              height: 10,
              child: Row(
                children: [
                  Expanded(
                    flex: stokPct > 0 ? stokPct : 1,
                    child: Container(color: stokColor),
                  ),
                  Expanded(
                    flex: opsPct > 0 ? opsPct : 1,
                    child: Container(color: opsColor),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Row(
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: stokColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Belanja Stok',
                              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: t.textDark)),
                          Text(AppFormat.rupiah(totalBeliStok),
                              style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w900,
                                  color: stokColor)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Row(
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: opsColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Biaya Operasional',
                              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: t.textDark)),
                          Text(AppFormat.rupiah(totalBiayaOps),
                              style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w900,
                                  color: opsColor)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildChartSection(List<_DailyStat> daily) {
    final t = context.appTokens;
    if (daily.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: t.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: t.border),
        ),
        child: Center(
          child: Column(
            children: [
              Icon(Icons.bar_chart_rounded, size: 40, color: t.textLight),
              const SizedBox(height: 8),
              Text(
                'Belum Ada Data Transaksi & Biaya di Periode Ini',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: t.textDark),
              ),
              const SizedBox(height: 4),
              Text(
                'Lakukan penjualan di kasir atau catat belanja bahan di stok untuk melihat grafik.',
                style: TextStyle(fontSize: 11.5, color: t.textMuted),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    final maxVal = daily.fold<int>(
        1, (m, d) => d.income > m ? d.income : (d.expense > m ? d.expense : m));

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: t.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Grafik Pendapatan vs Pengeluaran',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: t.textDark,
                  ),
                ),
              ),
              Row(
                children: [
                  _legend(t, const Color(0xFF10B981), 'Omzet'),
                  const SizedBox(width: 8),
                  _legend(t, const Color(0xFFEF4444), 'Biaya'),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 140,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: daily.length,
              separatorBuilder: (_, _) => const SizedBox(width: 14),
              itemBuilder: (context, i) {
                final d = daily[i];
                final incomeH = (d.income / maxVal * 95).clamp(4.0, 95.0);
                final expenseH = (d.expense / maxVal * 95).clamp(4.0, 95.0);
                final label = d.date.length >= 10 ? d.date.substring(5) : d.date;

                return Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Container(
                          width: 12,
                          height: incomeH,
                          decoration: BoxDecoration(
                            color: const Color(0xFF10B981),
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Container(
                          width: 12,
                          height: expenseH,
                          decoration: BoxDecoration(
                            color: const Color(0xFFEF4444),
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        color: t.textMuted,
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _legend(AppThemeTokens t, Color c, String text) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(2)),
        ),
        const SizedBox(width: 4),
        Text(text, style: TextStyle(fontSize: 10.5, color: t.textMuted)),
      ],
    );
  }

  Widget _buildSalesBreakdown(
    List<_ItemSaleStat> topItems,
    int cashCount,
    int nonCashCount,
    int totalCount,
  ) {
    final t = context.appTokens;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: t.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Performa Penjualan & Menu Terlaris',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: t.textDark,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: t.surfaceSoft,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Tunai / Cash',
                          style: TextStyle(fontSize: 11, color: t.textMuted)),
                      Text(AppText.trf(context, '{0} Transaksi', [cashCount]),
                          style: TextStyle(
                              fontSize: 13, fontWeight: FontWeight.w800, color: t.textDark)),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: t.surfaceSoft,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('QRIS / Nontunai',
                          style: TextStyle(fontSize: 11, color: t.textMuted)),
                      Text(AppText.trf(context, '{0} Transaksi', [nonCashCount]),
                          style: TextStyle(
                              fontSize: 13, fontWeight: FontWeight.w800, color: t.textDark)),
                    ],
                  ),
                ),
              ),
            ],
          ),
          if (topItems.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text('Menu Paling Laku:',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: t.textDark)),
            const SizedBox(height: 6),
            ...topItems.take(5).map((item) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          item.name,
                          style: TextStyle(
                              fontSize: 12.5, fontWeight: FontWeight.w600, color: t.textDark),
                        ),
                      ),
                      Text(AppText.trf(context, '{0} porsi', [item.qtySold]),
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: t.adaptive(t.primary, t.primaryText),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        AppFormat.rupiah(item.revenue),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: t.textDark,
                        ),
                      ),
                    ],
                  ),
                )),
          ],
        ],
      ),
    );
  }

  Widget _buildExpenseDetailSection({
    required List<ExpenseModel> stockExpenses,
    required List<ExpenseModel> operationalExpenses,
  }) {
    final t = context.appTokens;
    final stokColor = t.adaptive(const Color(0xFF0284C7), const Color(0xFF38BDF8));
    final opsColor = t.adaptive(const Color(0xFFEA580C), const Color(0xFFFB923C));
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: t.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Rincian Pengeluaran Detail',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: t.textDark,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Daftar bukti pembayaran bahan baku dan operasional harian.',
            style: TextStyle(fontSize: 11.5, color: t.textMuted),
          ),
          const SizedBox(height: 12),
          if (stockExpenses.isEmpty && operationalExpenses.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Center(
                child: Text('Belum ada catatan pengeluaran di periode ini.',
                    style: TextStyle(fontSize: 12, color: t.textMuted)),
              ),
            )
          else ...[
            if (stockExpenses.isNotEmpty) ...[
              Text('📦 Pembelian Stok Bahan:',
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: stokColor)),
              const SizedBox(height: 6),
              ...stockExpenses.take(5).map((e) => _expenseTile(t, e)),
              const SizedBox(height: 10),
            ],
            if (operationalExpenses.isNotEmpty) ...[
              Text('💼 Biaya Operasional Toko (Sewa, Listrik, Gaji, dll.):',
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: opsColor)),
              const SizedBox(height: 6),
              ...operationalExpenses.take(5).map((e) => _expenseTile(t, e)),
            ],
          ],
        ],
      ),
    );
  }

  Widget _expenseTile(AppThemeTokens t, ExpenseModel e) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  e.name,
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: t.textDark),
                ),
                Text(AppText.trf(context, '{0} • {1}', [e.description, AppFormat.shortDate(e.date)]),
                  style: TextStyle(fontSize: 11, color: t.textMuted),
                ),
              ],
            ),
          ),
          Text(
            AppFormat.rupiah(e.amount),
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              color: t.danger,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTransactionList(List<TransactionModel> txs) {
    final tokens = context.appTokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(AppText.trf(context, 'Daftar Transaksi Penjualan ({0})', [txs.length]),
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w800,
            color: tokens.textDark,
          ),
        ),
        const SizedBox(height: 8),
        if (txs.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Center(
                child: Text('Belum ada transaksi penjualan pada periode ini.',
                    style: TextStyle(fontSize: 12, color: tokens.textMuted)),
              ),
            ),
          )
        else
          ...txs.map(
            (t) => Card(
              child: ListTile(
                onTap: () => showDialog(
                  context: context,
                  builder: (_) => ReceiptModal(transaction: t, fromHistory: true),
                ),
                leading: CircleAvatar(
                  backgroundColor:
                      t.voided ? tokens.dangerSoft : tokens.primaryLight,
                  child: Icon(
                    t.voided ? Icons.undo_rounded : Icons.receipt_long_rounded,
                    color: t.voided ? tokens.danger : tokens.adaptive(tokens.primary, tokens.primaryText),
                  ),
                ),
                title: Row(
                  children: [
                    Flexible(
                      child: Text(
                        t.invoice,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                    if (t.voided)
                      Container(
                        margin: const EdgeInsets.only(left: 6),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: tokens.dangerSoft,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          'VOID',
                          style: TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w900,
                            color: tokens.danger,
                          ),
                        ),
                      ),
                  ],
                ),
                subtitle: Text(
                  AppText.trf(
                    context,
                    '{0} • Kasir: {1}\n{2}{3}',
                    [
                      t.paymentMethod.toUpperCase(),
                      t.cashierName,
                      AppFormat.dateTime(t.date),
                      t.voided
                          ? '\nVoid: ${t.voidReason} (${t.voidedBy})'
                          : '',
                    ],
                  ),
                ),
                isThreeLine: true,
                trailing: Text(
                  AppFormat.rupiah(t.total),
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    color: t.voided ? tokens.textLight : tokens.adaptive(tokens.primary, tokens.primaryText),
                    fontSize: 14,
                    decoration: t.voided ? TextDecoration.lineThrough : null,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _DailyStat {
  final String date;
  int income = 0;
  int expense = 0;
  int txCount = 0;
  _DailyStat(this.date);
}

class _ItemSaleStat {
  final String name;
  int qtySold = 0;
  int revenue = 0;
  _ItemSaleStat(this.name);
}
