import 'package:flutter/material.dart' hide Text;

import '../shared/text.dart';
import '../core/theme/app_theme_extension.dart';
import '../l10n/app_text.dart';
import '../models/models.dart';
import '../services/auth_service.dart';
import '../services/local_db_service.dart';
import '../theme/app_theme.dart';

class DashboardScreen extends StatelessWidget {
  final void Function(String tabName, {String inventoryTab}) onSelectTab;
  final VoidCallback onOpenAccounts;

  const DashboardScreen({
    super.key,
    required this.onSelectTab,
    required this.onOpenAccounts,
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        LocalDbService.instance,
        AuthService.instance,
      ]),
      builder: (context, _) {
        final user = AuthService.instance.currentUser;
        if (user == null) return const SizedBox.shrink();

        final db = LocalDbService.instance;
        final txs = db.allTransactions();
        final nowStr = DateTime.now().toIso8601String().substring(0, 10);
        final todayTxs = txs
            .where((t) => t.date.startsWith(nowStr) && !t.voided)
            .toList();
        final omzetHariIni =
            todayTxs.fold<int>(0, (sum, t) => sum + t.total);

        final stockAlerts =
            db.stockItems.where((s) => s.currentStock <= s.minStock).toList();
        final recentLogs = db.activityLogs.take(5).toList();

        final isOwner = user.role == 'owner';
        final canPos = user.hasPermission(AppPermission.pos);
        final canMenu = user.hasPermission(AppPermission.menu);
        final canStok = user.hasPermission(AppPermission.stok);
        final canOps = user.hasPermission(AppPermission.operasional);
        final canLaporan = user.hasPermission(AppPermission.laporan);
        final canUsers = user.hasPermission(AppPermission.users);
        final canAudit = user.hasPermission(AppPermission.audit);

        final t = context.appTokens;
        return Scaffold(
          backgroundColor: t.background,
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
            children: [
              // Welcome card
              _buildGreetingBanner(context, user, isOwner),
              const SizedBox(height: 14),

              // KPI ringkasan
              _buildKpiRow(omzetHariIni, todayTxs.length, stockAlerts.length,
                  db.pendingSyncCount),
              const SizedBox(height: 18),

              // Peringatan stok menipis
              if (stockAlerts.isNotEmpty && canStok) ...[
                _buildStockWarningBanner(context, stockAlerts),
                const SizedBox(height: 18),
              ],

              // Header menu pintas
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Menu Pintas Cepat',
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        color: t.textDark,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: t.surfaceSoft,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: t.border),
                    ),
                    child: Text(AppText.trf(context, 'ROLE: {0}', [user.role.toUpperCase()]),
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        color: t.textDark,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              // Grid pintasan berdasarkan hak akses
              _buildShortcutsGrid(
                context: context,
                canPos: canPos,
                canMenu: canMenu,
                canStok: canStok,
                canOps: canOps,
                canLaporan: canLaporan,
                canUsers: canUsers,
                canAudit: canAudit,
              ),
              const SizedBox(height: 22),

              // Aktivitas tim terkini
              if (canAudit || canUsers || isOwner) ...[
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Riwayat Aktivitas Tim',
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                          color: t.textDark,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    TextButton(
                      onPressed: onOpenAccounts,
                      child: const Text('Buka Log Lengkap'),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                _buildRecentActivityList(context, recentLogs),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildGreetingBanner(
    BuildContext context, AppUser user, bool isOwner) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isOwner
              ? [const Color(0xFF881337), const Color(0xFF4C0519)]
              : [const Color(0xFF1E293B), const Color(0xFF0F172A)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: (isOwner ? AppColors.primary : AppColors.charcoal)
                .withValues(alpha: 0.2),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 24,
            backgroundColor: Colors.white24,
            child: Text(
              (user.name.isNotEmpty ? user.name[0] : 'U').toUpperCase(),
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w900,
                color: Colors.white,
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
                    Flexible(
                      child: Text(AppText.trf(context, 'Halo, {0}', [user.name]),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: isOwner ? AppColors.accent : Colors.white24,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        user.role.toUpperCase(),
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w900,
                          color: isOwner
                              ? const Color(0xFF451A03)
                              : Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  isOwner
                      ? 'Owner • Akses penuh seluruh sistem D\'Fresto'
                      : '@${user.username} • ${user.permissions.length} izin aktif',
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 11.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildKpiRow(
      int omzet, int totalTx, int lowStockCount, int pendingSync) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final t = context.appTokens;
        final itemWidth = (constraints.maxWidth - 10) / 2;
        return Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            _kpiCard(
              t: t,
              width: itemWidth,
              title: AppText.tr(context, 'Omzet Hari Ini'),
              value: AppFormat.rupiah(omzet),
              icon: Icons.payments_rounded,
              color: t.success,
              bgColor: t.successSoft,
            ),
            _kpiCard(
              t: t,
              width: itemWidth,
              title: AppText.tr(context, 'Transaksi'),
              value: '$totalTx Order',
              icon: Icons.receipt_long_rounded,
              color: t.adaptive(t.primary, t.primaryText),
              bgColor: t.primaryLight,
            ),
            _kpiCard(
              t: t,
              width: itemWidth,
              title: AppText.tr(context, 'Bahan Menipis'),
              value: lowStockCount > 0 ? '$lowStockCount Item' : 'Aman',
              icon: Icons.inventory_2_rounded,
              color: lowStockCount > 0 ? t.danger : t.textMuted,
              bgColor: lowStockCount > 0
                  ? t.dangerSoft
                  : t.surfaceSoft,
            ),
            _kpiCard(
              t: t,
              width: itemWidth,
              title: 'Sync Cloud',
              value: pendingSync > 0 ? '$pendingSync Pending' : 'Aktif',
              icon: Icons.cloud_sync_rounded,
              color: pendingSync > 0 ? t.warning : t.info,
              bgColor: pendingSync > 0
                  ? t.warningSoft
                  : t.infoSoft,
            ),
          ],
        );
      },
    );
  }

  Widget _kpiCard({
    required AppThemeTokens t,
    required double width,
    required String title,
    required String value,
    required IconData icon,
    required Color color,
    required Color bgColor,
  }) {
    return Container(
      width: width,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: t.border),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 10.5,
                    color: t.textMuted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w900,
                    color: t.textDark,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStockWarningBanner(
    BuildContext context, List<StockItemModel> lowItems) {
    final t = context.appTokens;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: t.dangerSoft,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: t.danger.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Icon(Icons.warning_amber_rounded,
              color: t.danger, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(AppText.trf(context, '{0} Bahan Baku Butuh Restock!', [lowItems.length]),
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 12.5,
                    color: t.danger,
                  ),
                ),
                Text(
                  lowItems.map((e) => e.name).take(3).join(', '),
                  style: TextStyle(fontSize: 11, color: t.dangerText),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: () => onSelectTab('inventaris', inventoryTab: 'stok'),
            child: const Text('Restock',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
  }

  Widget _buildShortcutsGrid({
    required BuildContext context,
    required bool canPos,
    required bool canMenu,
    required bool canStok,
    required bool canOps,
    required bool canLaporan,
    required bool canUsers,
    required bool canAudit,
  }) {
    final t = context.appTokens;
    final list = <_ShortcutItem>[
      if (canPos)
        _ShortcutItem(
          label: 'Kasir (POS)',
          desc: 'Layar Penuh Transaksi',
          icon: Icons.point_of_sale_rounded,
          color: t.adaptive(t.primary, t.primaryText),
          bgColor: t.primaryLight,
          onTap: () => onSelectTab('kasir'),
        ),
      if (canMenu)
        _ShortcutItem(
          label: 'Master Menu',
          desc: 'Harga & Varian Menu',
          icon: Icons.restaurant_menu_rounded,
          color: t.adaptive(const Color(0xFFEA580C), const Color(0xFFFB923C)),
          bgColor: t.adaptive(const Color(0xFFFFEDD5), const Color(0xFF382012)),
          onTap: () => onSelectTab('inventaris', inventoryTab: 'menu'),
        ),
      if (canStok)
        _ShortcutItem(
          label: 'Stok Bahan',
          desc: 'Bahan Masuk & Keluar',
          icon: Icons.inventory_2_rounded,
          color: t.adaptive(const Color(0xFF0284C7), const Color(0xFF38BDF8)),
          bgColor: t.adaptive(const Color(0xFFE0F2FE), const Color(0xFF0F293D)),
          onTap: () => onSelectTab('inventaris', inventoryTab: 'stok'),
        ),
      if (canOps)
        _ShortcutItem(
          label: 'Biaya Toko',
          desc: 'Catat Biaya Operasional',
          icon: Icons.account_balance_wallet_rounded,
          color: t.adaptive(const Color(0xFF7C3AED), const Color(0xFFA78BFA)),
          bgColor: t.adaptive(const Color(0xFFEDE9FE), const Color(0xFF271B42)),
          onTap: () => onSelectTab('inventaris', inventoryTab: 'biaya'),
        ),
      if (canLaporan)
        _ShortcutItem(
          label: 'Laporan Laba',
          desc: 'Omzet & Arus Kas',
          icon: Icons.analytics_rounded,
          color: t.adaptive(const Color(0xFF0D9488), const Color(0xFF2DD4BF)),
          bgColor: t.adaptive(const Color(0xFFCCFBF1), const Color(0xFF0E2E2B)),
          onTap: () => onSelectTab('laporan'),
        ),
      if (canUsers || canAudit)
        _ShortcutItem(
          label: 'Akun & Log',
          desc: 'Hak Akses & Jejak Audit',
          icon: Icons.manage_accounts_rounded,
          color: t.adaptive(const Color(0xFF4338CA), const Color(0xFF818CF8)),
          bgColor: t.adaptive(const Color(0xFFE0E7FF), const Color(0xFF1E2245)),
          onTap: onOpenAccounts,
        ),
      _ShortcutItem(
        label: 'Pengaturan',
        desc: 'Firebase & Backup',
        icon: Icons.settings_rounded,
        color: t.textDark,
        bgColor: t.surfaceSoft,
        onTap: () => onSelectTab('pengaturan'),
      ),
    ];

    // Pengaturan berguna untuk semua role (ganti password sendiri, info
    // perangkat). Isinya sudah dipagari izin masing-masing.
    final filteredList = list;

    return LayoutBuilder(
      builder: (context, constraints) {
        final itemWidth = (constraints.maxWidth - 10) / 2;
        return Wrap(
          spacing: 10,
          runSpacing: 10,
          children: filteredList.map((s) {
            return InkWell(
              onTap: s.onTap,
              borderRadius: BorderRadius.circular(14),
              child: Container(
                width: itemWidth,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: t.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: t.border),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: s.bgColor,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(s.icon, color: s.color, size: 20),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            s.label,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: t.textDark,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            s.desc,
                            style: TextStyle(
                              fontSize: 10,
                              color: t.textMuted,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          }).toList(),
        );
      },
    );
  }

  Widget _buildRecentActivityList(
    BuildContext context, List<ActivityLogModel> logs) {
    final t = context.appTokens;
    if (logs.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: t.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: t.border),
        ),
        child: Center(
          child: Text(
            'Belum ada aktivitas tercatat.',
            style: TextStyle(color: t.textMuted, fontSize: 11.5),
          ),
        ),
      );
    }

    return Column(
      children: logs.map((l) {
        final isDel = l.action == 'delete';
        return Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: t.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: t.border),
            ),
            child: Row(
              children: [
                Icon(
                  isDel
                      ? Icons.delete_outline_rounded
                      : Icons.arrow_forward_rounded,
                  size: 16,
                  color: isDel ? t.danger : t.adaptive(t.primary, t.primaryText),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            l.actorName,
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 11.5,
                              color: t.textDark,
                            ),
                          ),
                          if (l.actorRole.isNotEmpty) ...[
                            const SizedBox(width: 4),
                            Text(AppText.trf(context, '({0})', [l.actorRole.toUpperCase()]),
                              style: TextStyle(
                                fontSize: 9.5,
                                color: t.textMuted,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                          const Spacer(),
                          Text(
                            AppFormat.shortDate(l.createdAt),
                            style: TextStyle(
                              fontSize: 9.5,
                              color: t.textLight,
                            ),
                          ),
                        ],
                      ),
                      Text(
                        l.detail,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: isDel ? FontWeight.w700 : FontWeight.w500,
                          color: isDel ? t.danger : t.textDark,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }
}

class _ShortcutItem {
  final String label;
  final String desc;
  final IconData icon;
  final Color color;
  final Color bgColor;
  final VoidCallback onTap;
  const _ShortcutItem({
    required this.label,
    required this.desc,
    required this.icon,
    required this.color,
    required this.bgColor,
    required this.onTap,
  });
}
