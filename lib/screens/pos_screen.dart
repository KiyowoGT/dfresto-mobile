import 'package:flutter/material.dart' hide Text;

import '../shared/text.dart';

import '../core/theme/app_theme_extension.dart';
import '../l10n/app_text.dart';
import '../models/models.dart';
import '../services/accessibility_service.dart';
import '../services/auth_service.dart';
import '../services/local_db_service.dart';
import '../services/menu_photo_service.dart';
import '../theme/app_theme.dart';
import 'receipt_modal.dart';

class PosScreen extends StatefulWidget {
  final VoidCallback? onBackToDashboard;
  final VoidCallback? onOpenSettings;
  final VoidCallback? onLogout;
  const PosScreen({
    super.key,
    this.onBackToDashboard,
    this.onOpenSettings,
    this.onLogout,
  });

  @override
  State<PosScreen> createState() => _PosScreenState();
}

class _PosScreenState extends State<PosScreen> {
  final Map<String, OrderItemModel> _cart = {};
  final _searchCtrl = TextEditingController();
  String _selectedCategory = 'Semua';
  String _search = '';

  /// Id pesanan tahanan yang sedang dikerjakan (null = keranjang baru).
  String? _heldId;
  String _heldLabel = '';
  bool _takeaway = false;

  int get _totalItem => _cart.values.fold(0, (sum, i) => sum + i.qty);
  int get _subtotal => _cart.values.fold(0, (sum, i) => sum + i.subtotal);

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _addItem(MenuItemModel menu) {
    // Mode NONE tidak punya stok: selalu bisa dijual, tanpa cek apa pun.
    final noStock = menu.stockMode == StockMode.none;
    final available = LocalDbService.instance.effectiveStockOf(menu);
    if (!noStock && available <= 0) {
      _snack('Stok ${menu.name} habis.', isWarning: true);
      return;
    }
    final current = _cart[menu.id];
    // Menu satu grup berbagi stok: hitung pemakaian semua menu sekelompok.
    final int used;
    if (menu.stockMode == StockMode.pool && menu.stockPoolId != null) {
      used = LocalDbService.instance.menus
          .where((m) => m.stockPoolId == menu.stockPoolId)
          .fold<int>(0, (sum, m) => sum + (_cart[m.id]?.qty ?? 0));
    } else if ((menu.stockGroup ?? '').isNotEmpty) {
      // Legacy fallback
      used = LocalDbService.instance.menus
          .where((m) => m.stockGroup == menu.stockGroup)
          .fold<int>(0, (sum, m) => sum + (_cart[m.id]?.qty ?? 0));
    } else {
      used = current?.qty ?? 0;
    }
    if (!noStock && used >= available) {
      _snack('Porsi ${menu.name} melebihi stok tersedia.', isWarning: true);
      return;
    }
    final nextQty = (current?.qty ?? 0) + 1;
    setState(() {
      _cart[menu.id] = current == null
          ? OrderItemModel(
              menuId: menu.id,
              name: menu.name,
              price: menu.price,
              qty: 1,
            )
          : current.copyWith(qty: nextQty);
    });
    AccessibilityService.instance.announceIfEnabled(
      '${menu.name} $nextQty',
      context: context,
    );
  }

  void _decreaseItem(MenuItemModel menu) {
    final current = _cart[menu.id];
    if (current == null) return;
    setState(() {
      if (current.qty <= 1) {
        _cart.remove(menu.id);
      } else {
        _cart[menu.id] = current.copyWith(qty: current.qty - 1);
      }
    });
  }

  Future<void> _editNote(MenuItemModel menu) async {
    final current = _cart[menu.id];
    if (current == null) return;
    final ctrl = TextEditingController(text: current.note);
    final res = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(AppText.trf(context, 'Catatan: {0}', [menu.name])),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          maxLength: 60,
          decoration: InputDecoration(
            hintText: AppText.tr(context, 'pedas, tanpa sambal, nasi setengah…'),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
    if (res == null) return;
    setState(() => _cart[menu.id] = current.copyWith(note: res));
  }

  void _snack(String msg, {bool isWarning = false}) {
    final t = context.appTokens;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Row(
            children: [
              Icon(
                isWarning
                    ? Icons.warning_amber_rounded
                    : Icons.check_circle_outline_rounded,
                color: isWarning ? t.accent : t.success,
                size: 20,
              ),
              const SizedBox(width: 10),
              Expanded(child: Text(msg)),
            ],
          ),
        ),
      );
  }

  Widget _shiftGate(BuildContext context) {
    final t = context.appTokens;
    final ctrl = TextEditingController();
    return Scaffold(
      backgroundColor: t.background,
      body: Column(
        children: [
          Material(
            color: t.surface,
            child: SafeArea(
              bottom: false,
              child: Row(
                children: [
                  if (widget.onBackToDashboard != null)
                    IconButton(
                      onPressed: widget.onBackToDashboard,
                      icon: Icon(
                        Icons.arrow_back_rounded,
                        color: t.adaptive(t.primary, t.primaryText),
                      ),
                      tooltip: AppText.tr(context, 'Kembali ke Beranda'),
                    ),
                  const SizedBox(width: 4),
                  Text(
                    'Kasir — Sesi Belum Dibuka',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: t.textDark,
                    ),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(22),
                      decoration: BoxDecoration(
                        color: t.primaryLight,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.lock_clock_rounded,
                        size: 42,
                        color: t.adaptive(t.primary, t.primaryText),
                      ),
                    ),
                    const SizedBox(height: 18),
                    Text(
                      'Buka Sesi Kas',
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w900,
                        color: t.textDark,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Masukkan modal awal uang tunai di laci. Sesi dipakai untuk '
                      'mencocokkan kas fisik saat tutup kas.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: t.textMuted,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 18),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 320),
                      child: TextField(
                        controller: ctrl,
                        keyboardType: TextInputType.number,
                        textAlign: TextAlign.center,
                        decoration: InputDecoration(
                          labelText: AppText.tr(context, 'Modal Awal'),
                          prefixText: 'Rp ',
                          hintText: AppText.tr(context, '0'),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: 260,
                      height: 50,
                      child: ElevatedButton.icon(
                        onPressed: () async {
                          final user = AuthService.instance.currentUser;
                          if (user == null) return;
                          final amount =
                              int.tryParse(
                                ctrl.text.replaceAll(RegExp(r'[^0-9]'), ''),
                              ) ??
                              0;
                          await LocalDbService.instance.openShift(
                            cashier: user,
                            openingCash: amount,
                          );
                        },
                        icon: const Icon(Icons.play_arrow_rounded),
                        label: const Text('Mulai Jualan'),
                      ),
                    ),
                    if (widget.onLogout != null) ...[
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed: widget.onLogout,
                        child: const Text('Keluar'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _closeShift() async {
    final db = LocalDbService.instance;
    final shift = db.currentShift;
    final user = AuthService.instance.currentUser;
    if (shift == null || user == null) return;
    if (_cart.isNotEmpty) {
      _snack(
        'Selesaikan atau tahan pesanan dulu sebelum tutup kas.',
        isWarning: true,
      );
      return;
    }

    final expected = shift.openingCash + db.cashTotalSince(shift.openedAt);
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('Tutup Sesi Kas'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Text('Kas seharusnya', style: TextStyle(fontSize: 13)),
                const Spacer(),
                Text(
                  AppFormat.rupiah(expected),
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Modal awal + seluruh pembayaran tunai sesi ini.',
              style: TextStyle(fontSize: 11, color: context.appTokens.textMuted),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: ctrl,
              keyboardType: TextInputType.number,
              autofocus: true,
              decoration: InputDecoration(
                labelText: AppText.tr(context, 'Kas fisik dihitung'),
                prefixText: 'Rp ',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Tutup Kas'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    final actual =
        int.tryParse(ctrl.text.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
    final diff = await db.closeShift(
      shift: shift,
      cashier: user,
      closingCash: actual,
    );
    if (!mounted) return;
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(diff == 0 ? 'Kas Cocok' : 'Ada Selisih Kas'),
        content: Text(
          AppText.trf(
            context,
            'Seharusnya {0}, dihitung {1}.\n\nSelisih: {2}{3}',
            [
              AppFormat.rupiah(expected),
              AppFormat.rupiah(actual),
              AppFormat.rupiah(diff),
              diff < 0 ? ' (kurang)' : (diff > 0 ? ' (lebih)' : ''),
            ],
          ),
          style: const TextStyle(fontSize: 13, height: 1.5),
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Selesai'),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmLogout(VoidCallback onLogout) async {
    final held = LocalDbService.instance.heldOrders.length;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Keluar dari Kasir?'),
        content: Text(
          _cart.isNotEmpty
              ? 'Keranjang masih berisi ${_cart.length} menu dan akan hilang. '
                    'Tahan dulu bila belum dibayar.'
              : held > 0
              ? '$held pesanan masih ditahan. Tahanan tetap tersimpan di '
                    'perangkat ini.'
              : 'Sesi kas tetap terbuka sampai Anda tutup kas.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Keluar'),
          ),
        ],
      ),
    );
    if (ok == true) onLogout();
  }

  Future<void> _holdCurrentOrder() async {
    if (_cart.isEmpty) return;
    final ctrl = TextEditingController(text: _heldLabel);
    final label = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('Tahan Pesanan'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Beri penanda supaya mudah dicari, mis. nama pembeli atau meja.',
              style: TextStyle(fontSize: 12.5),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              autofocus: true,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(
                labelText: AppText.tr(context, 'Label'),
                hintText: AppText.tr(context, 'Meja 4 - Budi'),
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
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('Tahan'),
          ),
        ],
      ),
    );
    if (label == null) return;

    final user = AuthService.instance.currentUser!;
    await LocalDbService.instance.holdOrder(
      label: label,
      items: _cart.values.toList(),
      takeaway: _takeaway,
      cashier: user,
    );
    // Keranjang yang sudah tersimpan sebagai tahanan dihapus dari layar.
    if (_heldId != null) {
      await LocalDbService.instance.deleteHeldOrder(_heldId!);
    }
    if (!mounted) return;
    setState(() {
      _cart.clear();
      _heldId = null;
      _heldLabel = '';
    });
    _snack('Pesanan ditahan. Buka lewat tombol Pesanan Ditahan.');
  }

  void _loadHeld(HeldOrderModel order) {
    setState(() {
      _cart
        ..clear()
        ..addEntries(order.items.map((i) => MapEntry(i.menuId, i)));
      _heldId = order.id;
      _heldLabel = order.label;
      _takeaway = order.takeaway;
    });
    _snack('Pesanan "${order.label}" dibuka.');
  }

  Future<void> _openHeldList() async {
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _HeldOrderSheet(
        onPick: (order) {
          Navigator.pop(context);
          _loadHeld(order);
        },
      ),
    );
  }

  void _openCheckout() {
    final cartList = _cart.values.toList();
    if (cartList.isEmpty) return;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => CheckoutSheet(
        cart: cartList,
        total: _subtotal,
        totalItem: _totalItem,
        takeaway: _takeaway,
        onTakeawayChanged: (v) => setState(() => _takeaway = v),
        onSuccess: () async {
          // Tahanan yang sudah dibayar dihapus dari daftar.
          final id = _heldId;
          setState(() {
            _cart.clear();
            _heldId = null;
            _heldLabel = '';
          });
          if (id != null) {
            await LocalDbService.instance.deleteHeldOrder(id);
          }
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: LocalDbService.instance,
      builder: (context, _) {
        final menus = LocalDbService.instance.menus;
        final categories = <String>{
          'Semua',
          ...menus.map((m) => m.category),
        }.toList();

        final filtered = menus.where((m) {
          final matchCat =
              _selectedCategory == 'Semua' || m.category == _selectedCategory;
          final matchSearch =
              _search.isEmpty ||
              m.name.toLowerCase().contains(_search.toLowerCase());
          return matchCat && matchSearch;
        }).toList();

        final db = LocalDbService.instance;
        final cfg = db.config;
        final isNarrow = MediaQuery.sizeOf(context).width < 600;
        final pending = db.pendingSyncCount;
        final user = AuthService.instance.currentUser;

        final t = context.appTokens;
        // Kasir harus buka sesi kas dulu: tanpa itu kas fisik tak bisa dicocokkan.
        final shift = db.currentShift;
        if (shift == null) return _shiftGate(context);

        return Scaffold(
          backgroundColor: t.background,
          body: Column(
            children: [
              // Header POS tunggal (pengganti app bar global saat layar penuh)
              Material(
                color: t.surface,
                child: SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    child: Row(
                      children: [
                        // ponytail: versi sempit (<600px) pakai ikon saja agar
                        // tidak overflow; upgrade ke label penuh jika desain berubah.
                        if (widget.onBackToDashboard != null) ...[
                          if (isNarrow)
                            IconButton(
                              onPressed: widget.onBackToDashboard,
                              icon: Icon(
                                Icons.arrow_back_rounded,
                                color: t.adaptive(t.primary, t.primaryText),
                              ),
                              tooltip: AppText.tr(context, 'Kembali ke Beranda'),
                            )
                          else ...[
                            FilledButton.tonalIcon(
                              onPressed: widget.onBackToDashboard,
                              style: FilledButton.styleFrom(
                                backgroundColor: t.primaryLight,
                                foregroundColor: t.adaptive(t.primary, t.primaryText),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 8,
                                ),
                              ),
                              icon: const Icon(
                                Icons.arrow_back_rounded,
                                size: 18,
                              ),
                              label: const Text(
                                'Kembali ke Beranda',
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 12.5,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: t.accentSoft,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                'KASIR LAYAR PENUH',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w900,
                                  color: t.warningText,
                                ),
                              ),
                            ),
                          ],
                        ] else ...[
                          Icon(
                            Icons.point_of_sale_rounded,
                            color: t.adaptive(t.primary, t.primaryText),
                            size: 24,
                          ),
                          const SizedBox(width: 8),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                "D'Fresto Kasir",
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w900,
                                  color: t.textDark,
                                ),
                              ),
                              Text(
                                user?.name ?? 'Kasir',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                  color: t.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ],
                        const Spacer(),
                        // Pill status sinkronisasi
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: cfg.isOnlineEnabled
                                ? t.successSoft
                                : t.warningSoft,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                db.isSyncing
                                    ? Icons.sync_rounded
                                    : cfg.isOnlineEnabled
                                    ? Icons.cloud_done_rounded
                                    : Icons.storage_rounded,
                                size: 14,
                                color: cfg.isOnlineEnabled
                                    ? t.success
                                    : t.warningText,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                cfg.isOnlineEnabled
                                    ? (pending > 0
                                          ? 'Antre ($pending)'
                                          : 'Cloud Sync')
                                    : 'Lokal ($pending)',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: cfg.isOnlineEnabled
                                      ? t.success
                                      : t.warningText,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (db.heldOrders.isNotEmpty)
                          Stack(
                            clipBehavior: Clip.none,
                            children: [
                              IconButton(
                                icon: const Icon(Icons.receipt_long_rounded),
                                tooltip: AppText.tr(context, 'Pesanan Ditahan'),
                                onPressed: _openHeldList,
                              ),
                              Positioned(
                                right: 4,
                                top: 4,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 5,
                                    vertical: 1,
                                  ),
                                  decoration: BoxDecoration(
                                    color: t.accent,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(AppText.trf(context, '{0}', [db.heldOrders.length]),
                                    style: const TextStyle(
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w900,
                                      color: Color(0xFF451A03),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        if (widget.onOpenSettings != null)
                          IconButton(
                            icon: const Icon(Icons.settings_outlined),
                            tooltip: AppText.tr(context, 'Pengaturan'),
                            onPressed: widget.onOpenSettings,
                          ),
                        IconButton(
                          icon: const Icon(Icons.lock_clock_rounded),
                          tooltip: AppText.tr(context, 'Tutup Sesi Kas'),
                          onPressed: _closeShift,
                        ),
                        if (widget.onLogout != null)
                          IconButton(
                            icon: const Icon(Icons.logout_rounded),
                            tooltip: AppText.tr(context, 'Keluar'),
                            onPressed: () => _confirmLogout(widget.onLogout!),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              // Search & Filter
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                child: Column(
                  children: [
                    TextField(
                      controller: _searchCtrl,
                      onChanged: (v) => setState(() => _search = v),
                      decoration: InputDecoration(
                        hintText: AppText.tr(context, 'Cari nama menu…'),
                        prefixIcon: const Icon(Icons.search_rounded),
                        isDense: true,
                        suffixIcon: _search.isEmpty
                            ? null
                            : IconButton(
                                icon: const Icon(Icons.close_rounded, size: 18),
                                onPressed: () {
                                  _searchCtrl.clear();
                                  setState(() => _search = '');
                                },
                              ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      height: 40,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: categories.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 8),
                        itemBuilder: (context, i) {
                          final cat = categories[i];
                          final active = cat == _selectedCategory;
                          return ChoiceChip(
                            label: Text(cat),
                            selected: active,
                            showCheckmark: false,
                            onSelected: (_) =>
                                setState(() => _selectedCategory = cat),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),

              // Product Grid
              Expanded(
                child: filtered.isEmpty
                    ? _emptyState()
                    : GridView.builder(
                        padding: const EdgeInsets.fromLTRB(20, 16, 20, 140),
                        gridDelegate:
                            const SliverGridDelegateWithMaxCrossAxisExtent(
                              maxCrossAxisExtent: 240,
                              mainAxisSpacing: 12,
                              crossAxisSpacing: 12,
                              childAspectRatio: 0.92,
                            ),
                        itemCount: filtered.length,
                        itemBuilder: (context, i) => _menuCard(filtered[i]),
                      ),
              ),
            ],
          ),
          bottomSheet: _cart.isEmpty ? null : _cartBar(),
        );
      },
    );
  }

  Widget _menuCard(MenuItemModel menu) {
    final t = context.appTokens;
    final qty = _cart[menu.id]?.qty ?? 0;
    final noStock = menu.stockMode == StockMode.none;
    final available = LocalDbService.instance.effectiveStockOf(menu);
    final empty = !noStock && available <= 0;
    final low = !noStock && available > 0 && available <= 5;

    return Container(
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: qty > 0 ? t.primary : t.border,
          width: qty > 0 ? 2 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: t.isDark ? 0.25 : 0.03),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      padding: const EdgeInsets.all(14),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (menu.photo.isNotEmpty) ...[
            AspectRatio(
              aspectRatio: 16 / 10,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image(
                  image:
                      MenuPhotoService.providerFor(menu.photo) ??
                      const AssetImage('assets/logo.png'),
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => Container(
                    color: t.surfaceSoft,
                    child: Icon(
                      Icons.restaurant_menu_rounded,
                      color: t.textMuted,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: t.primaryLight,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  menu.category,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: t.primaryText,
                  ),
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: empty
                      ? t.dangerSoft
                      : low
                      ? t.warningSoft
                      : t.successSoft,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  noStock ? '∞' : (empty ? 'Habis' : '$available'),
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: empty
                        ? t.danger
                        : low
                        ? t.warningText
                        : t.success,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Expanded(
            child: GestureDetector(
              onTap: qty == 0 ? null : () => _editNote(menu),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    menu.name,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      height: 1.25,
                      color: empty ? t.textLight : t.textDark,
                    ),
                  ),
                  if ((_cart[menu.id]?.note ?? '').isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        _cart[menu.id]!.note,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: t.accent,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            AppFormat.rupiah(menu.price),
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: t.adaptive(t.primary, t.primaryText),
            ),
          ),
          const SizedBox(height: 10),
          if (qty == 0)
            SizedBox(
              width: double.infinity,
              height: 36,
              child: ElevatedButton(
                onPressed: empty ? null : () => _addItem(menu),
                style: ElevatedButton.styleFrom(
                  padding: EdgeInsets.zero,
                  minimumSize: Size.zero,
                  backgroundColor: t.primary,
                  disabledBackgroundColor: t.border,
                ),
                child: Text(
                  empty ? 'Habis' : 'Tambah',
                  style: const TextStyle(fontSize: 12.5),
                ),
              ),
            )
          else
            Row(
              children: [
                _stepBtn(Icons.remove_rounded, () => _decreaseItem(menu)),
                Expanded(
                  child: Center(
                    child: Text(AppText.trf(context, '{0}', [qty]),
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: t.adaptive(t.primary, t.primaryText),
                      ),
                    ),
                  ),
                ),
                _stepBtn(Icons.add_rounded, () => _addItem(menu)),
              ],
            ),
        ],
      ),
    );
  }

  Widget _stepBtn(IconData icon, VoidCallback onTap) {
    final t = context.appTokens;
    return SizedBox(
      width: 34,
      height: 34,
      child: ElevatedButton(
        onPressed: onTap,
        style: ElevatedButton.styleFrom(
          padding: EdgeInsets.zero,
          minimumSize: Size.zero,
          backgroundColor: t.primaryLight,
          foregroundColor: t.primaryText,
          elevation: 0,
        ),
        child: Icon(icon, size: 18),
      ),
    );
  }

  Widget _cartBar() {
    final t = context.appTokens;
    return Container(
      padding: EdgeInsets.fromLTRB(
        20,
        14,
        20,
        MediaQuery.of(context).padding.bottom + 14,
      ),
      decoration: BoxDecoration(
        color: t.surface,
        border: Border(top: BorderSide(color: t.border)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: t.isDark ? 0.35 : 0.06),
            blurRadius: 20,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: Row(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_heldLabel.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: Text(AppText.trf(context, 'Ditahan: {0}', [_heldLabel]),
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      color: t.accent,
                    ),
                  ),
                ),
              Text(AppText.trf(context, '{0} item', [_totalItem]),
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: t.textMuted,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                AppFormat.rupiah(_subtotal),
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w900,
                  color: t.textDark,
                ),
              ),
            ],
          ),
          const SizedBox(width: 10),
          SizedBox(
            height: 54,
            width: 54,
            child: OutlinedButton(
              onPressed: _holdCurrentOrder,
              style: OutlinedButton.styleFrom(
                padding: EdgeInsets.zero,
                minimumSize: Size.zero,
              ),
              child: const Icon(Icons.pause_circle_outline_rounded, size: 22),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: SizedBox(
              height: 54,
              child: ElevatedButton.icon(
                onPressed: _openCheckout,
                icon: const Icon(Icons.shopping_bag_rounded, size: 20),
                label: Text(AppText.tr(context, 'Proses Bayar')),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _emptyState() {
    final t = context.appTokens;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: t.primaryLight,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.restaurant_menu_rounded,
              size: 44,
              color: t.adaptive(t.primary, t.primaryText),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Menu tidak ditemukan',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: t.textDark,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Coba ubah kata kunci atau kategori.',
            style: TextStyle(fontSize: 13, color: t.textMuted),
          ),
        ],
      ),
    );
  }
}

// ============================ CHECKOUT SHEET ============================
class CheckoutSheet extends StatefulWidget {
  final List<OrderItemModel> cart;
  final int total;
  final int totalItem;
  final bool takeaway;
  final ValueChanged<bool> onTakeawayChanged;
  final VoidCallback onSuccess;

  const CheckoutSheet({
    super.key,
    required this.cart,
    required this.total,
    required this.totalItem,
    required this.takeaway,
    required this.onTakeawayChanged,
    required this.onSuccess,
  });

  @override
  State<CheckoutSheet> createState() => _CheckoutSheetState();
}

class _CheckoutSheetState extends State<CheckoutSheet> {
  late List<OrderItemModel> _items;
  String _payment = 'Tunai';
  late bool _takeaway;
  final _cashCtrl = TextEditingController();
  final _discCtrl = TextEditingController();
  bool _processing = false;

  int get _bruto => _items.fold(0, (s, i) => s + i.subtotal);
  int get _totalItem => _items.fold(0, (s, i) => s + i.qty);

  int get _discount {
    final v =
        int.tryParse(_discCtrl.text.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
    return v > _bruto ? _bruto : v;
  }

  int get _total => _bruto - _discount;

  int get _cash {
    final raw = _cashCtrl.text.replaceAll(RegExp(r'[^0-9]'), '');
    return int.tryParse(raw) ?? 0;
  }

  @override
  void initState() {
    super.initState();
    _items = List.from(widget.cart);
    _takeaway = widget.takeaway;
    // Metode pertama yang aktif jadi pilihan awal supaya tidak pernah kosong.
    final methods = LocalDbService.instance.config.activePaymentMethods;
    if (methods.isNotEmpty) _payment = methods.first;
  }

  @override
  void dispose() {
    _cashCtrl.dispose();
    _discCtrl.dispose();
    super.dispose();
  }

  void _setCash(int amount) {
    _cashCtrl.text = AppFormat.rupiah(amount);
    setState(() {});
  }

  Future<void> _submit() async {
    if (_items.isEmpty || _processing) return;
    if (_payment == 'Tunai' && _cash < _total) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Uang tunai kurang dari total belanja.')),
      );
      return;
    }

    setState(() => _processing = true);
    final user = AuthService.instance.currentUser!;

    try {
      final tx = await LocalDbService.instance.saveTransaction(
        cashier: user,
        cart: _items,
        total: _total,
        cashReceived: _payment == 'Tunai' ? _cash : _total,
        paymentMethod: _payment,
        takeaway: _takeaway,
        discount: _discount,
      );

      if (!mounted) return;
      widget.onSuccess();
      AccessibilityService.instance.announceIfEnabled(
        'Transaksi berhasil. Total ${tx.total} rupiah. Kembalian ${tx.changeAmount} rupiah.',
        context: context,
      );
      Navigator.of(context).pop();
      await showDialog(
        context: context,
        builder: (_) => ReceiptModal(transaction: tx),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _processing = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceAll('Exception: ', ''))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.appTokens;
    final change = _cash - _total;

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.82,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        builder: (context, scrollCtrl) {
          return Column(
            children: [
              // Handle
              Padding(
                padding: const EdgeInsets.only(top: 10, bottom: 6),
                child: Container(
                  width: 44,
                  height: 5,
                  decoration: BoxDecoration(
                    color: t.border,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 6, 20, 12),
                child: Row(
                  children: [
                    Icon(
                      Icons.shopping_cart_rounded,
                      color: t.adaptive(t.primary, t.primaryText),
                      size: 22,
                    ),
                    const SizedBox(width: 8),
                    Text(AppText.trf(context, 'Pesanan ({0})', [_totalItem]),
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: t.textDark,
                      ),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: _takeaway
                            ? t.accentSoft
                            : t.infoSoft,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        _takeaway ? 'BUNGKUS' : 'MAKAN DI TEMPAT',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          color: _takeaway
                              ? t.warningText
                              : t.info,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),

              Expanded(
                child: ListView(
                  controller: scrollCtrl,
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                  children: [
                    ..._items.map(
                      (item) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    item.name,
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 14,
                                      color: t.textDark,
                                    ),
                                  ),
                                  Text(
                                    AppFormat.rupiah(item.price),
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      color: t.textMuted,
                                    ),
                                  ),
                                  if (item.note.isNotEmpty)
                                    Text(
                                      item.note,
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: t.accent,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            _miniBtn(Icons.remove_rounded, () {
                              setState(() {
                                if (item.qty <= 1) {
                                  _items.remove(item);
                                } else {
                                  final idx = _items.indexOf(item);
                                  _items[idx] = item.copyWith(
                                    qty: item.qty - 1,
                                  );
                                }
                              });
                            }),
                            SizedBox(
                              width: 34,
                              child: Center(
                                child: Text(AppText.trf(context, '{0}', [item.qty]),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ),
                            _miniBtn(Icons.add_rounded, () {
                              setState(() {
                                final idx = _items.indexOf(item);
                                _items[idx] = item.copyWith(qty: item.qty + 1);
                              });
                            }),
                            const SizedBox(width: 10),
                            SizedBox(
                              width: 78,
                              child: Text(
                                AppFormat.rupiah(item.subtotal),
                                textAlign: TextAlign.right,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    const SizedBox(height: 12),
                    const Divider(),
                    const SizedBox(height: 12),

                    // Ringkasan + diskon
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Subtotal',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: t.textMuted,
                            ),
                          ),
                        ),
                        Text(
                          AppFormat.rupiah(_bruto),
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: t.textDark,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _discCtrl,
                      keyboardType: TextInputType.number,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        labelText: AppText.tr(context, 'Diskon (Rp)'),
                        prefixText: 'Rp ',
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Dine in / Takeaway
                    Row(
                      children: [
                        Expanded(
                          child: _toggle(
                            label: 'Makan di Tempat',
                            icon: Icons.restaurant_rounded,
                            active: !_takeaway,
                            onTap: () {
                              setState(() => _takeaway = false);
                              widget.onTakeawayChanged(false);
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _toggle(
                            label: 'Dibungkus',
                            icon: Icons.takeout_dining_rounded,
                            active: _takeaway,
                            onTap: () {
                              setState(() => _takeaway = true);
                              widget.onTakeawayChanged(true);
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),

                    Text(
                      'Metode Pembayaran',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 13.5,
                        color: t.textDark,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: LocalDbService
                          .instance
                          .config
                          .activePaymentMethods
                          .map(
                            (m) => ChoiceChip(
                              label: Text(m),
                              selected: _payment == m,
                              showCheckmark: false,
                              onSelected: (_) => setState(() => _payment = m),
                            ),
                          )
                          .toList(),
                    ),

                    if (_payment == 'Tunai') ...[
                      const SizedBox(height: 18),
                      Text(
                        'Uang Diterima',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 13.5,
                          color: t.textDark,
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _cashCtrl,
                        keyboardType: TextInputType.number,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          hintText: AppText.tr(context, 'Nominal uang tunai'),
                          prefixText: 'Rp ',
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          _quickCash('Uang Pas', _total),
                          _quickCash('20rb', 20000),
                          _quickCash('50rb', 50000),
                          _quickCash('100rb', 100000),
                        ],
                      ),
                      if (_cash >= _total && _cash > 0) ...[
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: t.successSoft,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.payments_rounded,
                                color: t.success,
                                size: 18,
                              ),
                              const SizedBox(width: 8),
                              Text(AppText.trf(context, 'Kembalian: {0}', [AppFormat.rupiah(change)]),
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  color: t.success,
                                  fontSize: 13.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                    const SizedBox(height: 24),
                  ],
                ),
              ),

              // Bottom total & submit
              Container(
                padding: EdgeInsets.fromLTRB(
                  20,
                  14,
                  20,
                  MediaQuery.of(context).padding.bottom + 14,
                ),
                decoration: BoxDecoration(
                  color: t.surface,
                  border: Border(top: BorderSide(color: t.border)),
                ),
                child: Row(
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Total Bayar',
                          style: TextStyle(
                            fontSize: 12,
                            color: t.textMuted,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          AppFormat.rupiah(_total),
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                            color: t.adaptive(t.primary, t.primaryText),
                          ),
                        ),
                        if (_discount > 0)
                          Text(AppText.trf(context, 'Potongan {0}', [AppFormat.rupiah(_discount)]),
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: t.success,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: SizedBox(
                        height: 52,
                        child: ElevatedButton.icon(
                          onPressed: _processing ? null : _submit,
                          icon: _processing
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(
                                  Icons.check_circle_rounded,
                                  size: 20,
                                ),
                          label: Text(
                            _processing ? 'Menyimpan…' : 'Bayar & Simpan',
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _miniBtn(IconData icon, VoidCallback onTap) {
    final t = context.appTokens;
    return SizedBox(
      width: 30,
      height: 30,
      child: ElevatedButton(
        onPressed: onTap,
        style: ElevatedButton.styleFrom(
          padding: EdgeInsets.zero,
          minimumSize: Size.zero,
          backgroundColor: t.surfaceSoft,
          foregroundColor: t.textDark,
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
        child: Icon(icon, size: 16),
      ),
    );
  }

  Widget _toggle({
    required String label,
    required IconData icon,
    required bool active,
    required VoidCallback onTap,
  }) {
    final t = context.appTokens;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        decoration: BoxDecoration(
          color: active ? t.primaryLight : t.surfaceSoft,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: active ? t.primary : t.border,
            width: active ? 1.6 : 1,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 17,
              color: active ? t.adaptive(t.primary, t.primaryText) : t.textMuted,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: active ? t.adaptive(t.primary, t.primaryText) : t.textMuted,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _quickCash(String label, int amount) {
    return OutlinedButton(
      onPressed: () => _setCash(amount),
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        minimumSize: Size.zero,
        textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
      ),
      child: Text(label),
    );
  }
}

// ========================= PESANAN DITAHAN =========================
class _HeldOrderSheet extends StatelessWidget {
  final void Function(HeldOrderModel) onPick;

  const _HeldOrderSheet({required this.onPick});

  @override
  Widget build(BuildContext context) {
    final t = context.appTokens;
    return ListenableBuilder(
      listenable: LocalDbService.instance,
      builder: (context, _) {
        final orders = LocalDbService.instance.heldOrders;
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.55,
          maxChildSize: 0.9,
          builder: (context, scrollCtrl) => Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 10),
                child: Row(
                  children: [
                    Icon(
                      Icons.receipt_long_rounded,
                      color: t.accent,
                    ),
                    const SizedBox(width: 8),
                    Text(AppText.trf(context, 'Pesanan Ditahan ({0})', [orders.length]),
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: t.textDark,
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: orders.isEmpty
                    ? Center(
                        child: Text(
                          'Belum ada pesanan ditahan.\n'
                          'Tekan tombol jeda di keranjang untuk menahan pesanan.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: t.textMuted,
                          ),
                        ),
                      )
                    : ListView.separated(
                        controller: scrollCtrl,
                        padding: const EdgeInsets.all(16),
                        itemCount: orders.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (context, i) {
                          final o = orders[i];
                          return Card(
                            margin: EdgeInsets.zero,
                            child: ListTile(
                              onTap: () => onPick(o),
                              leading: CircleAvatar(
                                backgroundColor: t.accentSoft,
                                child: Text(AppText.trf(context, '{0}', [o.totalItem]),
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w900,
                                    color: t.warningText,
                                  ),
                                ),
                              ),
                              title: Text(
                                o.label,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              subtitle: Text(
                                AppText.trf(
                                  context,
                                  '{0} • {1} • oleh {2}{3}',
                                  [
                                    AppFormat.rupiah(o.subtotal),
                                    _age(o.createdAt),
                                    o.cashierName,
                                    o.takeaway ? ' • dibungkus' : '',
                                  ],
                                ),
                                style: const TextStyle(fontSize: 11.5),
                              ),
                              trailing: IconButton(
                                tooltip: AppText.tr(context, 'Hapus tahanan'),
                                icon: Icon(
                                  Icons.delete_outline_rounded,
                                  color: t.danger,
                                ),
                                onPressed: () async {
                                  final ok = await showDialog<bool>(
                                    context: context,
                                    builder: (ctx) => AlertDialog(
                                      title: const Text(
                                        'Hapus Pesanan Ditahan?',
                                      ),
                                      content: Text(
                                        AppText.trf(
                                          context,
                                          'Pesanan "{0}" akan dibuang dan tidak bisa dikembalikan.',
                                          [o.label],
                                        ),
                                      ),
                                      actions: [
                                        TextButton(
                                          onPressed: () =>
                                              Navigator.pop(ctx, false),
                                          child: const Text('Batal'),
                                        ),
                                        ElevatedButton(
                                          onPressed: () =>
                                              Navigator.pop(ctx, true),
                                          child: const Text('Hapus'),
                                        ),
                                      ],
                                    ),
                                  );
                                  if (ok == true) {
                                    await LocalDbService.instance
                                        .deleteHeldOrder(o.id);
                                  }
                                },
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }

  String _age(String createdAt) {
    final d = DateTime.tryParse(createdAt);
    if (d == null) return '-';
    final diff = DateTime.now().difference(d);
    if (diff.inMinutes < 1) return 'baru saja';
    if (diff.inMinutes < 60) return '${diff.inMinutes} menit';
    return '${diff.inHours} jam';
  }
}
