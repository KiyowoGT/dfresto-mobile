import 'package:flutter/material.dart' hide Text;

import '../core/theme/app_theme_extension.dart';
import '../shared/text.dart';

import '../models/models.dart';
import '../services/auth_service.dart';
import '../services/backup_zip_service.dart';
import '../services/code_generator_service.dart';
import '../services/excel_import_service.dart';
import '../services/local_db_service.dart';
import '../services/menu_photo_service.dart';
import '../l10n/app_text.dart';
import '../theme/app_theme.dart';

class InventoryScreen extends StatelessWidget {
  /// 'menu' | 'stok' | 'biaya'
  final String initialTab;
  const InventoryScreen({super.key, this.initialTab = 'menu'});

  @override
  Widget build(BuildContext context) {
    final user = AuthService.instance.currentUser;
    final canMenu = user?.hasPermission(AppPermission.menu) ?? false;
    final canStok = user?.hasPermission(AppPermission.stok) ?? false;
    final canOps = user?.hasPermission(AppPermission.operasional) ?? false;

    final entries = <({String id, Tab tab, Widget view})>[
      if (canMenu)
        (
          id: 'menu',
          tab: Tab(text: 'Master Menu'),
          view: _MenuManageTab(),
        ),
      if (canStok)
        (
          id: 'stok',
          tab: Tab(text: 'Stok Bahan'),
          view: _StockManageTab(),
        ),
      if (canOps)
        (
          id: 'biaya',
          tab: Tab(text: 'Biaya Toko'),
          view: _ExpenseManageTab(),
        ),
    ];

    if (entries.isEmpty) {
      return Center(
        child: Text('Anda tidak memiliki akses ke modul ini.'),
      );
    }

    final targetIdx = entries.indexWhere((e) => e.id == initialTab);
    final safeIdx = targetIdx == -1 ? 0 : targetIdx;
    final tabs = entries.map((e) => e.tab).toList();
    final views = entries.map((e) => e.view).toList();

    final t = context.appTokens;
    return DefaultTabController(
      initialIndex: safeIdx,
      length: tabs.length,
      child: Column(
        children: [
          Container(
            color: t.surface,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Expanded(
                  child: TabBar(
                    isScrollable: true,
                    tabAlignment: TabAlignment.start,
                    labelColor: t.adaptive(t.primary, t.primaryText),
                    unselectedLabelColor: t.textMuted,
                    indicatorColor: t.primary,
                    tabs: tabs,
                  ),
                ),
                PopupMenuButton<String>(
                  icon: Icon(
                    Icons.more_vert_rounded,
                    color: t.textDark,
                  ),
                  tooltip: AppText.tr(context, 'Opsi Import'),
                  onSelected: (val) {
                    if (val == 'import_menu') {
                      _MenuManageTab.openImportMenuDialog(context);
                    } else if (val == 'import_stock') {
                      _StockManageTab.openImportStockDialog(context);
                    }
                  },
                  itemBuilder: (context) => [
                    // Hanya tampilkan import untuk modul yang boleh diakses.
                    if (canMenu)
                      PopupMenuItem(
                        value: 'import_menu',
                        child: Row(
                          children: [
                            Icon(
                              Icons.restaurant_menu_rounded,
                              size: 18,
                              color: t.adaptive(t.primary, t.primaryText),
                            ),
                            const SizedBox(width: 10),
                            const Text('Import Menu (Excel/CSV)'),
                          ],
                        ),
                      ),
                    if (canStok)
                      PopupMenuItem(
                        value: 'import_stock',
                        child: Row(
                          children: [
                            Icon(
                              Icons.inventory_2_rounded,
                              size: 18,
                              color: t.adaptive(const Color(0xFF0284C7), const Color(0xFF38BDF8)),
                            ),
                            const SizedBox(width: 10),
                            const Text('Import Stok (Excel/CSV)'),
                          ],
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          Expanded(child: TabBarView(children: views)),
        ],
      ),
    );
  }

  /// Ubah hasil import (yang cuma membawa nama bahan/grup) jadi menu dengan
  /// link entitas nyata. Grup dibuat bila belum ada; bahan dicocokkan per nama
  /// dan dibuat dengan stok awal dari kolom "Stok Awal".
  static Future<void> persistImportedMenu(
    MenuItemModel m,
    AppUser? actor,
  ) async {
    final db = LocalDbService.instance;
    String? itemId;
    String? poolId;
    var mode = m.stockMode;

    if (mode == StockMode.pool) {
      final ref = (m.stockGroup ?? m.name).trim();
      var pool = db.stockPools
          .where((p) => p.name.toLowerCase() == ref.toLowerCase())
          .firstOrNull;
      pool ??= StockPoolModel(
        id: '',
        name: ref,
        qty: 0,
        unit: 'porsi',
        perUnit: 1,
      );
      await db.saveStockPool(pool);
      poolId = db.stockPools
          .firstWhere((p) => p.name.toLowerCase() == ref.toLowerCase())
          .id;
    } else if (mode == StockMode.direct) {
      final ref = (m.stockGroup ?? m.name).trim();
      var item = db.stockItems
          .where((s) => s.name.toLowerCase() == ref.toLowerCase())
          .firstOrNull;
      if (item == null) {
        final newItem = StockItemModel(
          id: '',
          name: ref,
          category: m.category,
          unit: 'porsi',
          minStock: 5,
          currentStock: m.stock ?? 0,
          pricePerUnit: 0,
          createdAt: DateTime.now().toIso8601String(),
        );
        await db.saveStockItem(
          newItem,
          actorId: actor?.id,
          actorName: actor?.name,
          actorRole: actor?.role,
        );
        item = db.stockItems.firstWhere((s) => s.name == ref);
      }
      itemId = item.id;
    } else {
      mode = StockMode.none;
    }

    await db.saveMenu(
      m.copyWith(
        stockMode: mode,
        clearStock: true,
        stockItemId: itemId,
        stockPoolId: poolId,
        stockGroup: null,
        clearStockItemId: itemId == null,
        clearStockPoolId: poolId == null,
        clearStockGroup: true,
      ),
      actorId: actor?.id,
      actorName: actor?.name,
      actorRole: actor?.role,
    );
  }
}

class _MenuManageTab extends StatelessWidget {
  const _MenuManageTab();

  /// Peringatan sebelum memakai foto: tanpa storage cloud, foto hanya ada di
  /// perangkat ini dan menambah pemakaian penyimpanan.
  static Future<bool> _warnBeforePhoto(BuildContext context) async {
    final cfg = LocalDbService.instance.config;
    if (cfg.hasPhotoStorage) return true;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: context.appTokens.warning),
            const SizedBox(width: 8),
            const Expanded(child: Text('Pakai Foto Tanpa Storage Cloud?')),
          ],
        ),
        content: Text(
          'Storage cloud belum disetel. Akibatnya:\n\n'
          '• Foto HANYA tampil di perangkat ini. Akun kasir di HP lain tidak '
          'bisa melihatnya.\n'
          '• Setiap foto memakai penyimpanan perangkat (±20–50 KB), dan bisa '
          'menumpuk bila menu banyak.\n\n'
          'Pengaturan → Storage Foto Menu bisa menyambungkan foto ke cloud '
          '(Supabase, S3/R2, atau URL sendiri), lalu semua HP bisa melihatnya.\n\n'
          'Apakah Anda yakin ingin menggunakan gambar?',
          style: TextStyle(fontSize: 12.5, height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Ya, Pakai Foto'),
          ),
        ],
      ),
    );
    return ok ?? false;
  }

  void _openDialog(BuildContext context, {MenuItemModel? item}) {
    final nameCtrl = TextEditingController(text: item?.name ?? '');
    final priceCtrl = TextEditingController(
      text: item != null ? '${item.price}' : '',
    );
    final newCatCtrl = TextEditingController();

    // Kumpulkan kategori yang sudah dipakai + preset bawaan
    final cats = <String>{
      'Makanan',
      'Minuman',
      'Snack',
      'Paket',
      ...LocalDbService.instance.menus.map((m) => m.category),
    }.where((c) => c.trim().isNotEmpty).toList()..sort();

    String cat = item?.category ?? (cats.isEmpty ? 'Makanan' : cats.first);
    if (!cats.contains(cat)) cats.add(cat);
    bool addingNewCat = false;

    // Mode stok eksplisit. Data lama tanpa link dianggap direct bila punya
    // stockItemId, selain itu none supaya tidak terhalang stok 0.
    final pools = LocalDbService.instance.stockPools;
    final stockItems = LocalDbService.instance.stockItems;
    String selectedMode = switch (item?.stockMode) {
      StockMode.none => 'none',
      StockMode.pool => 'pool',
      StockMode.direct => 'direct',
      _ =>
        (item?.stockItemId != null && item!.stockItemId!.isNotEmpty)
            ? 'direct'
            : 'none',
    };
    String? selectedItemId = item?.stockItemId;
    String? selectedPoolId = item?.stockPoolId;
    final poolCtrl = TextEditingController();
    final newItemNameCtrl = TextEditingController(text: item?.name ?? '');
    final unitCtrl = TextEditingController(text: 'ekor');
    final perUnitCtrl = TextEditingController(text: '8');
    bool addingPool = false;
    String photo = item?.photo ?? '';
    bool savingPhoto = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDState) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: Text(item == null ? 'Tambah Menu Baru' : 'Edit Menu'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: InputDecoration(labelText: AppText.tr(context, 'Nama Menu')),
                ),
                SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: cat,
                  decoration: InputDecoration(labelText: AppText.tr(context, 'Kategori')),
                  items: [
                    ...cats.map(
                      (c) => DropdownMenuItem(value: c, child: Text(c)),
                    ),
                    const DropdownMenuItem(
                      value: '__new__',
                      child: Text(
                        '+ Tambah Kategori Baru…',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                  onChanged: (v) {
                    if (v == '__new__') {
                      setDState(() => addingNewCat = true);
                    } else if (v != null) {
                      setDState(() {
                        addingNewCat = false;
                        cat = v;
                      });
                    }
                  },
                ),
                if (addingNewCat) ...[
                  const SizedBox(height: 10),
                  TextField(
                    controller: newCatCtrl,
                    autofocus: true,
                    textCapitalization: TextCapitalization.words,
                    decoration: InputDecoration(
                      labelText: AppText.tr(context, 'Nama Kategori Baru'),
                      hintText: AppText.tr(context, 'Contoh: Dessert, Kopi, Paket Hemat'),
                    ),
                    onChanged: (v) => setDState(() => cat = v.trim()),
                  ),
                ],
                const SizedBox(height: 12),
                TextField(
                  controller: priceCtrl,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: AppText.tr(context, 'Harga Jual (Rp)'),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Container(
                      width: 64,
                      height: 64,
                      decoration: BoxDecoration(
                        color: context.appTokens.surfaceSoft,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: context.appTokens.border),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: photo.isEmpty
                          ? Icon(
                              Icons.image_outlined,
                              color: context.appTokens.textMuted,
                            )
                          : Image(
                              image:
                                  MenuPhotoService.providerFor(photo) ??
                                  const AssetImage('assets/logo.png'),
                              fit: BoxFit.cover,
                            ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          OutlinedButton.icon(
                            onPressed: savingPhoto
                                ? null
                                : () async {
                                    final warn = await _warnBeforePhoto(
                                      context,
                                    );
                                    if (!warn) return;
                                    setDState(() => savingPhoto = true);
                                    try {
                                      final id =
                                          item?.id ??
                                          'tmp-${DateTime.now().millisecondsSinceEpoch}';
                                      final name =
                                          await MenuPhotoService.pickAndStore(
                                            id,
                                          );
                                      if (name != null) {
                                        setDState(() => photo = name);
                                      }
                                    } catch (e) {
                                      if (ctx.mounted) {
                                        ScaffoldMessenger.of(ctx).showSnackBar(
                                          SnackBar(
                                            content: Text(AppText.trf(context, 'Gagal memproses foto: {0}', [e]),
                                            ),
                                          ),
                                        );
                                      }
                                    } finally {
                                      setDState(() => savingPhoto = false);
                                    }
                                  },
                            icon: const Icon(
                              Icons.add_a_photo_outlined,
                              size: 16,
                            ),
                            label: Text(
                              photo.isEmpty ? 'Tambah Foto' : 'Ganti Foto',
                            ),
                          ),
                          if (photo.isNotEmpty)
                            TextButton(
                              onPressed: () => setDState(() => photo = ''),
                              child: const Text('Hapus Foto'),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: selectedMode,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: AppText.tr(context, 'Mode Stok'),
                    helperText: AppText.tr(context, 'Tanpa stok: selalu bisa dijual. Stok sendiri: 1 bahan untuk menu ini. Grup: beberapa menu berbagi 1 bahan.'),
                    helperMaxLines: 3,
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: 'none',
                      child: Text('Tanpa stok — selalu tersedia'),
                    ),
                    DropdownMenuItem(
                      value: 'direct',
                      child: Text('Stok sendiri (pilih bahan)'),
                    ),
                    DropdownMenuItem(
                      value: 'pool',
                      child: Text('Grup stok (dipakai bersama)'),
                    ),
                  ],
                  onChanged: (v) {
                    if (v == null) return;
                    setDState(() {
                      selectedMode = v;
                      addingPool = false;
                    });
                  },
                ),
                if (selectedMode == 'direct') ...[
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: selectedItemId,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: AppText.tr(context, 'Pilih Bahan dari Stok Gudang'),
                      helperText: AppText.tr(context, 'Stok diatur di tab Stok Bahan.'),
                    ),
                    items: [
                      ...stockItems.map(
                        (s) => DropdownMenuItem(
                          value: s.id,
                          child: Text(AppText.trf(context, '{0} (sisa {1} {2})', [s.name, s.currentStock, s.unit]),
                          ),
                        ),
                      ),
                      const DropdownMenuItem(
                        value: '__new__',
                        child: Text(
                          '+ Bahan baru dengan nama menu ini',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                    onChanged: (v) => setDState(() => selectedItemId = v),
                  ),
                  if (selectedItemId == '__new__') ...[
                    const SizedBox(height: 8),
                    TextField(
                      controller: newItemNameCtrl,
                      textCapitalization: TextCapitalization.words,
                      decoration: InputDecoration(
                        labelText: AppText.tr(context, 'Nama Bahan Baru'),
                        helperText: AppText.tr(context, 'Stok awal 0, isi lewat tab Stok Bahan.'),
                      ),
                    ),
                  ],
                ],
                if (selectedMode == 'pool') ...[
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: selectedPoolId,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: AppText.tr(context, 'Pilih Grup Stok (Pool)'),
                      helperText: AppText.tr(context, 'Menu satu grup berbagi porsi yang sama.'),
                    ),
                    items: [
                      ...pools.map(
                        (p) => DropdownMenuItem(
                          value: p.id,
                          child: Text(AppText.trf(context, '{0} (sisa {1} porsi)', [p.name, p.qty])),
                        ),
                      ),
                      const DropdownMenuItem(
                        value: '__new__',
                        child: Text(
                          '+ Grup stok baru…',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                    onChanged: (v) => setDState(() {
                      selectedPoolId = v;
                      addingPool = v == '__new__';
                    }),
                  ),
                ],
                if (addingPool) ...[
                  const SizedBox(height: 10),
                  TextField(
                    controller: poolCtrl,
                    textCapitalization: TextCapitalization.words,
                    decoration: InputDecoration(
                      labelText: AppText.tr(context, 'Nama Grup Stok'),
                      hintText: AppText.tr(context, 'Contoh: Ayam, Nasi, Es Teh'),
                    ),
                    onChanged: (v) => setDState(() => poolCtrl.text = v),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: unitCtrl,
                          decoration: InputDecoration(
                            labelText: AppText.tr(context, 'Satuan beli'),
                            hintText: AppText.tr(context, 'ekor, kg, liter'),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: perUnitCtrl,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: AppText.tr(context, 'Isi porsi / satuan'),
                            hintText: AppText.tr(context, '8'),
                          ),
                        ),
                      ),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      'Contoh: 1 ekor = 8 potong. Stok grup diisi lewat tombol '
                      '+ Stok pada kartu grupnya.',
                      style: TextStyle(
                        fontSize: 11,
                        color: context.appTokens.textMuted,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Batal'),
            ),
            ElevatedButton(
              onPressed: () async {
                final n = nameCtrl.text.trim();
                final p = int.tryParse(priceCtrl.text.trim()) ?? 0;
                if (n.isEmpty || p <= 0) return;
                if (selectedMode == 'direct' &&
                    (selectedItemId == null || selectedItemId!.isEmpty)) {
                  return;
                }
                if (selectedMode == 'pool' &&
                    (selectedPoolId == null || selectedPoolId!.isEmpty)) {
                  return;
                }
                final actor = AuthService.instance.currentUser;
                final now = DateTime.now().toIso8601String();
                final finalCat =
                    (addingNewCat && newCatCtrl.text.trim().isNotEmpty)
                    ? newCatCtrl.text.trim()
                    : (cat.trim().isNotEmpty ? cat.trim() : 'Makanan');

                // Universal Data Model: resolusi mode stok
                final mode = switch (selectedMode) {
                  'pool' => StockMode.pool,
                  'direct' => StockMode.direct,
                  _ => StockMode.none,
                };
                String? poolId;
                String? itemId;

                if (mode == StockMode.pool) {
                  final existing = LocalDbService.instance.stockPools
                      .where((x) => x.id == selectedPoolId)
                      .firstOrNull;
                  if (existing != null) {
                    poolId = existing.id;
                  } else {
                    final newPool = StockPoolModel(
                      id: 'pool-${DateTime.now().millisecondsSinceEpoch}',
                      name: poolCtrl.text.trim(),
                      qty: 0,
                      unit: unitCtrl.text.trim().isEmpty
                          ? 'porsi'
                          : unitCtrl.text.trim(),
                      perUnit: (int.tryParse(perUnitCtrl.text.trim()) ?? 1)
                          .clamp(1, 1000),
                    );
                    await LocalDbService.instance.saveStockPool(newPool);
                    poolId = newPool.id;
                  }
                } else if (mode == StockMode.direct) {
                  final existing = LocalDbService.instance.stockItems
                      .where((x) => x.id == selectedItemId)
                      .firstOrNull;
                  if (existing != null) {
                    itemId = existing.id;
                  } else {
                    final newItem = StockItemModel(
                      id: CodeGeneratorService.generateStockId(
                        category: finalCat,
                      ),
                      name: newItemNameCtrl.text.trim().isEmpty
                          ? n
                          : newItemNameCtrl.text.trim(),
                      category: finalCat,
                      unit: 'porsi',
                      minStock: 5,
                      currentStock: 0,
                      pricePerUnit: 0,
                      createdAt: now,
                    );
                    await LocalDbService.instance.saveStockItem(newItem);
                    itemId = newItem.id;
                  }
                }

                await LocalDbService.instance.saveMenu(
                  actorId: actor?.id,
                  actorName: actor?.name,
                  actorRole: actor?.role,
                  MenuItemModel(
                    id: item?.id ?? '',
                    name: n,
                    category: finalCat,
                    price: p,
                    createdAt: item?.createdAt ?? now,
                    stockMode: mode,
                    // direct/pool: stok pindah ke StockItem/StockPool -> null
                    stock: null,
                    stockPoolId: poolId,
                    stockItemId: itemId,
                    photo: photo,
                  ),
                );
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );
  }

  static void openImportMenuDialog(BuildContext context) {
    _openImportMenuDialogImpl(context);
  }

  void _openImportMenuDialog(BuildContext context) {
    _openImportMenuDialogImpl(context);
  }

  static void _openImportMenuDialogImpl(BuildContext context) {
    if (!(AuthService.instance.currentUser?.hasPermission(AppPermission.menu) ??
        false)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Akun Anda tidak punya izin Master Menu.'),
        ),
      );
      return;
    }
    showDialog(
      context: context,
      builder: (ctx) {
        bool busy = false;
        String? message;
        bool isError = false;

        return StatefulBuilder(
          builder: (dialogCtx, setDlgState) {
            final t = dialogCtx.appTokens;
            return AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              title: Row(
                children: [
                  Icon(Icons.table_view_rounded, color: t.success),
                  const SizedBox(width: 8),
                  const Text('Import Menu dari Excel'),
                ],
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Pilih file Excel (.xlsx) atau CSV (.csv) berisi daftar menu toko Anda.\n'
                    'Format kolom: Nama Menu | Kategori | Harga | Mode Stok | Bahan/Grup | Stok Awal',
                    style: TextStyle(fontSize: 13, height: 1.4),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: t.primaryLight,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.info_outline_rounded,
                              size: 18,
                              color: t.primaryText,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Mode stok: tanpa / bahan / grup.\n'
                                'Contoh:\n'
                                'Dada Ayam Goreng, Makanan, 18000, grup, Ayam, 0\n'
                                'Nasi Putih, Makanan, 4000, tanpa,,\n'
                                'Kotak Bungkus, Paket, 1000, bahan, Kotak Bungkus, 100',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: t.primaryText,
                                  fontFamily: 'monospace',
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Isi Bahan/Grup dikosongkan untuk mode tanpa. '
                          'Bahan dicocokkan per nama; grup dibuat otomatis.',
                          style: TextStyle(
                            fontSize: 10.5,
                            color: t.primaryText.withValues(alpha: 0.85),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (message != null) ...[
                    const SizedBox(height: 14),
                    Text(
                      message!,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: isError ? t.danger : t.success,
                      ),
                    ),
                  ],
                ],
              ),
              actions: [
                TextButton(
                  onPressed: busy
                      ? null
                      : () async {
                          final path = await BackupZipService.saveHelperFile(
                            'template_menu.csv',
                            ExcelImportService.generateMenuTemplateCsv(),
                          );
                          if (!ctx.mounted) return;
                          setDlgState(() {
                            message = 'Template tersimpan: $path';
                            isError = false;
                          });
                        },
                  child: const Text('Unduh Template'),
                ),
                TextButton(
                  onPressed: busy ? null : () => Navigator.pop(ctx),
                  child: const Text('Tutup'),
                ),
                ElevatedButton.icon(
                  onPressed: busy
                      ? null
                      : () async {
                          setDlgState(() {
                            busy = true;
                            message = 'Membaca file...';
                            isError = false;
                          });

                          try {
                            final picked =
                                await BackupZipService.pickFileViaExplorer(
                                  filterName: 'Excel / CSV',
                                  extensions: '*.xlsx *.csv',
                                );
                            if (picked == null) {
                              setDlgState(() {
                                busy = false;
                                message = 'Pemilihan file dibatalkan.';
                                isError = true;
                              });
                              return;
                            }

                            final table =
                                ExcelImportService.parseSpreadsheetBytes(
                                  picked.bytes,
                                  picked.name,
                                );

                            final result = ExcelImportService.parseMenuItems(
                              table,
                            );

                            if (result.successItems.isEmpty) {
                              setDlgState(() {
                                busy = false;
                                message = result.errors.isNotEmpty
                                    ? result.errors.first
                                    : 'Tidak ada baris menu yang valid di file.';
                                isError = true;
                              });
                              return;
                            }

                            final u = AuthService.instance.currentUser;
                            var skipped = 0;
                            for (final m in result.successItems) {
                              try {
                                await InventoryScreen.persistImportedMenu(m, u);
                              } catch (_) {
                                skipped++;
                              }
                            }

                            setDlgState(() {
                              busy = false;
                              final badRows = result.errors.length + skipped;
                              final errNote = badRows > 0
                                  ? ' ($badRows baris dilewati karena format salah)'
                                  : '';
                              message =
                                  'Berhasil import ${result.successCount} menu!$errNote';
                              isError = false;
                            });
                          } catch (e) {
                            setDlgState(() {
                              busy = false;
                              message =
                                  'Gagal memproses file: ${e.toString().replaceAll("Exception: ", "")}';
                              isError = true;
                            });
                          }
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: t.success,
                    foregroundColor: Colors.white,
                  ),
                  icon: busy
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.file_open_rounded, size: 18),
                  label: const Text('Pilih File Excel / CSV'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: LocalDbService.instance,
      builder: (context, _) {
        final t = context.appTokens;
        final menus = LocalDbService.instance.menus;
        return Scaffold(
          backgroundColor: t.background,
          floatingActionButton: FloatingActionButton(
            heroTag: 'fab_add_menu',
            onPressed: () => _openDialog(context),
            backgroundColor: t.primary,
            foregroundColor: Colors.white,
            tooltip: AppText.tr(context, 'Tambah Menu Baru'),
            child: const Icon(Icons.add_rounded),
          ),
          body: menus.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.restaurant_menu_rounded,
                        size: 64,
                        color: t.textMuted.withAlpha(120),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Belum ada menu di toko Anda.',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: t.textDark,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Tambah manual atau import sekaligus dari file Excel.',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: t.textMuted,
                        ),
                      ),
                      const SizedBox(height: 20),
                      ElevatedButton.icon(
                        onPressed: () => _openImportMenuDialog(context),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: t.success,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 12,
                          ),
                        ),
                        icon: const Icon(Icons.table_view_rounded, size: 18),
                        label: const Text('Import dari Excel (.xlsx / .csv)'),
                      ),
                    ],
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 100),
                  itemCount: menus.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, i) {
                    final m = menus[i];
                    return Card(
                      child: ListTile(
                        title: Text(
                          m.name,
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        leading: _MenuThumb(photo: m.photo),
                        subtitle: Builder(
                          builder: (_) {
                            String groupLabel = 'Porsi';
                            if (m.stockMode == StockMode.pool) {
                              final pool = LocalDbService.instance.stockPools
                                  .where((p) => p.id == m.stockPoolId)
                                  .firstOrNull;
                              groupLabel = pool != null
                                  ? 'Grup ${pool.name}'
                                  : (m.stockGroup?.isNotEmpty == true
                                        ? 'Grup ${m.stockGroup}'
                                        : 'Grup');
                            } else if (m.stockMode == StockMode.none) {
                              groupLabel = 'Jasa/Non-stok';
                            }
                            return Text(
                              AppText.trf(
                                context,
                                '{0} • {1}: {2} • {3}',
                                [
                                  m.category,
                                  groupLabel,
                                  LocalDbService.instance.effectiveStockOf(m),
                                  AppFormat.rupiah(m.price),
                                ],
                              ),
                            );
                          },
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: const Icon(Icons.edit_outlined),
                              onPressed: () => _openDialog(context, item: m),
                            ),
                            IconButton(
                              icon: Icon(
                                Icons.delete_outline_rounded,
                                color: t.danger,
                              ),
                              onPressed: () {
                                final u = AuthService.instance.currentUser;
                                LocalDbService.instance.deleteMenu(
                                  m.id,
                                  actorId: u?.id,
                                  actorName: u?.name,
                                  actorRole: u?.role,
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        );
      },
    );
  }
}

class _StockManageTab extends StatefulWidget {
  const _StockManageTab();

  static void openImportStockDialog(BuildContext context) {
    _StockManageTabState.openImportStockDialogImpl(context);
  }

  @override
  State<_StockManageTab> createState() => _StockManageTabState();
}

class _StockManageTabState extends State<_StockManageTab> {
  int _viewMode = 0; // 0: Stok, 1: Riwayat

  /// Satu sheet untuk seluruh mutasi stok: arah, jumlah (stepper + chip + field),
  /// alasan, dan simpan. Tanpa dialog bertumpuk.
  Future<void> _openMutasiSheet(
    BuildContext context,
    StockItemModel item, {
    bool startWithIn = true,
  }) async {
    final qtyCtrl = TextEditingController(text: '1');
    final priceCtrl = TextEditingController(
      text: item.pricePerUnit > 0 ? '${item.pricePerUnit}' : '',
    );
    final notesCtrl = TextEditingController();
    String type = startWithIn ? 'in' : 'out';
    String reason = 'Dipakai Dapur';
    const outReasons = [
      'Dipakai Dapur',
      'Susut / Rusak',
      'Kadaluarsa',
      'Opname / Koreksi',
    ];
    const quickSteps = [1, 5, 10, 25];

    int currentQty() => int.tryParse(qtyCtrl.text.trim()) ?? 0;
    int unitPrice() => int.tryParse(priceCtrl.text.trim()) ?? 0;

    void bump(int delta) {
      final next = currentQty() + delta;
      qtyCtrl.text = '${next < 1 ? 1 : next}';
    }

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSState) {
          final qty = currentQty();
          final preview = type == 'in'
              ? item.currentStock + qty
              : item.currentStock - qty;
          final valid = qty > 0 && preview >= 0;
          return Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              0,
              20,
              20 + MediaQuery.of(ctx).viewInsets.bottom,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  item.name,
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 17,
                  ),
                ),
                const SizedBox(height: 2),
                Text(AppText.trf(context, 'Sisa sekarang {0} {1}', [item.currentStock, item.unit]),
                  style: TextStyle(
                    fontSize: 12.5,
                    color: ctx.appTokens.textMuted,
                  ),
                ),
                const SizedBox(height: 14),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'in', label: Text('Masuk')),
                    ButtonSegment(value: 'out', label: Text('Keluar')),
                  ],
                  selected: {type},
                  onSelectionChanged: (s) => setSState(() => type = s.first),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    _stepButton(
                      icon: Icons.remove_rounded,
                      onTap: () => setSState(() => bump(-1)),
                    ),
                    Expanded(
                      child: TextField(
                        controller: qtyCtrl,
                        textAlign: TextAlign.center,
                        keyboardType: TextInputType.number,
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                        ),
                        decoration: InputDecoration(
                          isDense: true,
                          labelText: AppText.tr(context, 'Jumlah'),
                          suffixText: item.unit,
                        ),
                        onChanged: (_) => setSState(() {}),
                      ),
                    ),
                    _stepButton(
                      icon: Icons.add_rounded,
                      onTap: () => setSState(() => bump(1)),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final step in quickSteps)
                      ActionChip(
                        label: Text(AppText.trf(context, '+{0}', [step])),
                        onPressed: () => setSState(() => bump(step)),
                      ),
                  ],
                ),
                if (type == 'in') ...[
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: priceCtrl,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: AppText.tr(context, 'Harga Satuan (Rp)'),
                            suffixText: '/ ${item.unit}',
                          ),
                          onChanged: (_) => setSState(() {}),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: InputDecorator(
                          decoration: InputDecoration(
                            labelText: AppText.tr(context, 'Total'),
                            helperText: AppText.tr(context, 'Otomatis'),
                          ),
                          child: Text(
                            AppFormat.rupiah(unitPrice() * qty),
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                if (type == 'out')
                  DropdownButtonFormField<String>(
                    initialValue: reason,
                    decoration: InputDecoration(labelText: AppText.tr(context, 'Alasan')),
                    items: outReasons
                        .map((r) => DropdownMenuItem(value: r, child: Text(r)))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setSState(() => reason = v);
                    },
                  ),
                TextField(
                  controller: notesCtrl,
                  decoration: InputDecoration(
                    labelText: AppText.tr(context, 'Catatan (opsional)'),
                    hintText: type == 'in'
                        ? AppText.tr(context, 'Beli pasar / supplier')
                        : AppText.tr(context, 'Detail kerusakan, dsb.'),
                  ),
                ),
                const SizedBox(height: 14),
                FilledButton(
                  onPressed: valid
                      ? () async {
                          final u = AuthService.instance.currentUser;
                          final noteText = notesCtrl.text.trim();
                          try {
                            await LocalDbService.instance.recordStockMovement(
                              item: item,
                              type: type,
                              qty: qty,
                              notes: noteText.isEmpty
                                  ? (type == 'in' ? 'Belanja stok' : reason)
                                  : noteText,
                              reason: type == 'out' ? reason : null,
                              unitPrice: type == 'in' ? unitPrice() : null,
                              createdBy: u?.name ?? 'Admin',
                              actorId: u?.id,
                              actorRole: u?.role,
                            );
                            if (ctx.mounted) Navigator.pop(ctx);
                          } catch (e) {
                            if (ctx.mounted) {
                              ScaffoldMessenger.of(ctx).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    e.toString().replaceAll('Exception: ', ''),
                                  ),
                                ),
                              );
                            }
                          }
                        }
                      : null,
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  child: Text(
                    valid
                        ? 'Simpan — sisa jadi $preview ${item.unit}'
                        : 'Stok tidak cukup',
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
    qtyCtrl.dispose();
    notesCtrl.dispose();
  }

  Widget _stepButton({required IconData icon, required VoidCallback onTap}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: IconButton.filledTonal(
        onPressed: onTap,
        iconSize: 26,
        padding: const EdgeInsets.all(14),
        icon: Icon(icon),
      ),
    );
  }

  void _openAddStockDialog(BuildContext context) {
    final nameCtrl = TextEditingController();
    final unitCtrl = TextEditingController(text: 'kg');
    final stockCtrl = TextEditingController(text: '10');
    final minCtrl = TextEditingController(text: '2');
    final priceCtrl = TextEditingController(text: '35000');

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDState) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: const Text('Tambah Bahan Baku Baru'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: InputDecoration(
                    labelText: AppText.tr(context, 'Nama Bahan'),
                    hintText: AppText.tr(context, 'Contoh: Daging Ayam Segar'),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: unitCtrl,
                  decoration: InputDecoration(
                    labelText: AppText.tr(context, 'Satuan (kg, liter, ikat, bks)'),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: stockCtrl,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(labelText: AppText.tr(context, 'Stok Awal')),
                  onChanged: (_) => setDState(() {}),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: minCtrl,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: AppText.tr(context, 'Batas Minimum Stok'),
                    hintText: AppText.tr(context, 'Peringatan muncul jika di bawah ini'),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: priceCtrl,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: AppText.tr(context, 'Harga Beli per Satuan (Rp)'),
                        ),
                        onChanged: (_) => setDState(() {}),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: InputDecorator(
                        decoration: InputDecoration(
                          labelText: AppText.tr(context, 'Total'),
                          helperText: AppText.tr(context, 'Otomatis'),
                        ),
                        child: Text(
                          AppFormat.rupiah(
                            (int.tryParse(priceCtrl.text.trim()) ?? 0) *
                                (int.tryParse(stockCtrl.text.trim()) ?? 0),
                          ),
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Batal'),
            ),
            ElevatedButton(
              onPressed: () async {
                final name = nameCtrl.text.trim();
                if (name.isEmpty) return;
                final u = AuthService.instance.currentUser;
                final now = DateTime.now().toIso8601String();
                await LocalDbService.instance.saveStockItem(
                  actorId: u?.id,
                  actorName: u?.name,
                  actorRole: u?.role,
                  StockItemModel(
                    id: '',
                    name: name,
                    category: 'Bahan Baku',
                    unit: unitCtrl.text.trim().isEmpty
                        ? 'kg'
                        : unitCtrl.text.trim(),
                    currentStock: int.tryParse(stockCtrl.text.trim()) ?? 0,
                    minStock: int.tryParse(minCtrl.text.trim()) ?? 2,
                    pricePerUnit: int.tryParse(priceCtrl.text.trim()) ?? 0,
                    createdAt: now,
                  ),
                );
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );
  }

  static void openImportStockDialogImpl(BuildContext context) {
    _openImportStockDialogImpl(context);
  }

  static void _openImportStockDialogImpl(BuildContext context) {
    if (!(AuthService.instance.currentUser?.hasPermission(AppPermission.stok) ??
        false)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Akun Anda tidak punya izin Stok Bahan.')),
      );
      return;
    }
    showDialog(
      context: context,
      builder: (ctx) {
        bool busy = false;
        String? message;
        bool isError = false;

        return StatefulBuilder(
          builder: (dialogCtx, setDlgState) {
            final t = dialogCtx.appTokens;
            return AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              title: Row(
                children: [
                  Icon(Icons.table_view_rounded, color: t.success),
                  const SizedBox(width: 8),
                  const Text('Import Stok dari Excel'),
                ],
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Pilih file Excel (.xlsx) atau CSV (.csv) berisi daftar stok bahan baku toko.\n'
                    'Format kolom: Nama Bahan | Kategori | Satuan | Stok Awal | Batas Minimum | Harga Satuan',
                    style: TextStyle(fontSize: 13, height: 1.4),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: t.primaryLight,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.info_outline_rounded,
                          size: 18,
                          color: t.primaryText,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Contoh:\nAyam Potong Segar, Bahan Baku, kg, 40, 15, 36000\nMinyak Goreng, Bahan Baku, liter, 12, 15, 17000\n\nJudul kolom wajib sama seperti di atas.',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: t.primaryText,
                              fontFamily: 'monospace',
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (message != null) ...[
                    const SizedBox(height: 14),
                    Text(
                      message!,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: isError ? t.danger : t.success,
                      ),
                    ),
                  ],
                ],
              ),
              actions: [
                TextButton(
                  onPressed: busy
                      ? null
                      : () async {
                          final path = await BackupZipService.saveHelperFile(
                            'template_stok.csv',
                            ExcelImportService.generateStockTemplateCsv(),
                          );
                          if (!ctx.mounted) return;
                          setDlgState(() {
                            message = 'Template tersimpan: $path';
                            isError = false;
                          });
                        },
                  child: const Text('Unduh Template'),
                ),
                TextButton(
                  onPressed: busy ? null : () => Navigator.pop(ctx),
                  child: const Text('Tutup'),
                ),
                ElevatedButton.icon(
                  onPressed: busy
                      ? null
                      : () async {
                          setDlgState(() {
                            busy = true;
                            message = 'Membaca file...';
                            isError = false;
                          });

                          try {
                            final picked =
                                await BackupZipService.pickFileViaExplorer(
                                  filterName: 'Excel / CSV',
                                  extensions: '*.xlsx *.csv',
                                );
                            if (picked == null) {
                              setDlgState(() {
                                busy = false;
                                message = 'Pemilihan file dibatalkan.';
                                isError = true;
                              });
                              return;
                            }

                            final table =
                                ExcelImportService.parseSpreadsheetBytes(
                                  picked.bytes,
                                  picked.name,
                                );

                            final result = ExcelImportService.parseStockItems(
                              table,
                            );

                            if (result.successItems.isEmpty) {
                              setDlgState(() {
                                busy = false;
                                message = result.errors.isNotEmpty
                                    ? result.errors.first
                                    : 'Tidak ada baris stok yang valid di file.';
                                isError = true;
                              });
                              return;
                            }

                            final u = AuthService.instance.currentUser;
                            for (final s in result.successItems) {
                              await LocalDbService.instance.saveStockItem(
                                s,
                                actorId: u?.id,
                                actorName: u?.name,
                                actorRole: u?.role,
                              );
                            }

                            setDlgState(() {
                              busy = false;
                              final errNote = result.hasErrors
                                  ? ' (${result.errors.length} baris dilewati karena format salah)'
                                  : '';
                              message =
                                  'Berhasil import ${result.successCount} bahan baku!$errNote';
                              isError = false;
                            });
                          } catch (e) {
                            setDlgState(() {
                              busy = false;
                              message =
                                  'Gagal memproses file: ${e.toString().replaceAll("Exception: ", "")}';
                              isError = true;
                            });
                          }
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: t.success,
                    foregroundColor: Colors.white,
                  ),
                  icon: busy
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.file_open_rounded, size: 18),
                  label: const Text('Pilih File Excel / CSV'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: LocalDbService.instance,
      builder: (context, _) {
        final t = context.appTokens;
        final stocks = LocalDbService.instance.stockItems;
        final history = LocalDbService.instance.stockHistory;

        return Scaffold(
          backgroundColor: t.background,
          floatingActionButton: _viewMode == 0
              ? FloatingActionButton(
                  heroTag: 'fab_add_stock',
                  onPressed: () => _openAddStockDialog(context),
                  backgroundColor: t.primary,
                  foregroundColor: Colors.white,
                  tooltip: AppText.tr(context, 'Tambah Bahan Baru'),
                  child: const Icon(Icons.add_rounded),
                )
              : null,
          body: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
                child: SegmentedButton<int>(
                  segments: [
                    ButtonSegment(
                      value: 0,
                      label: Text(AppText.trf(context, 'Daftar Bahan ({0})', [stocks.length])),
                      icon: const Icon(Icons.inventory_2_outlined),
                    ),
                    ButtonSegment(
                      value: 1,
                      label: Text(AppText.trf(context, 'Riwayat Mutasi ({0})', [history.length])),
                      icon: const Icon(Icons.history_rounded),
                    ),
                  ],
                  selected: {_viewMode},
                  onSelectionChanged: (s) =>
                      setState(() => _viewMode = s.first),
                ),
              ),
              Expanded(
                child: _viewMode == 0
                    ? _buildStockList(stocks)
                    : _buildHistoryList(history),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildStockList(List<StockItemModel> stocks) {
    final t = context.appTokens;
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
      itemCount: stocks.length + 1,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, i) {
        if (i == 0) return const _PoolPanel();
        final s = stocks[i - 1];
        final isLow = s.currentStock <= s.minStock;
        return Card(
          child: ListTile(
            onTap: () => _openMutasiSheet(context, s),
            leading: Icon(
              Icons.inventory_2_rounded,
              color: isLow ? t.danger : t.adaptive(t.primary, t.primaryText),
            ),
            title: Text(
              s.name,
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            subtitle: Text(AppText.trf(context, 'Sisa: {0} {1} (Min: {2}) • {3}/{4}', [s.currentStock, s.unit, s.minStock, AppFormat.rupiah(s.pricePerUnit), s.unit]),
              style: TextStyle(
                color: isLow ? t.danger : t.textMuted,
                fontWeight: isLow ? FontWeight.w700 : FontWeight.normal,
              ),
            ),
            trailing: IconButton(
              tooltip: AppText.tr(context, 'Hapus bahan'),
              icon: Icon(
                Icons.delete_outline_rounded,
                color: t.danger,
                size: 20,
              ),
              onPressed: () {
                final u = AuthService.instance.currentUser;
                LocalDbService.instance.deleteStockItem(
                  s.id,
                  actorId: u?.id,
                  actorName: u?.name,
                  actorRole: u?.role,
                );
              },
            ),
          ),
        );
      },
    );
  }

  Widget _buildHistoryList(List<StockHistoryModel> history) {
    final t = context.appTokens;
    if (history.isEmpty) {
      return const Center(child: Text('Belum ada riwayat mutasi stok.'));
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
      itemCount: history.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, i) {
        final h = history[i];
        final isIn = h.type == 'in';
        return Card(
          child: ListTile(
            leading: Icon(
              isIn ? Icons.arrow_downward_rounded : Icons.arrow_upward_rounded,
              color: isIn ? t.success : t.danger,
            ),
            title: Text(AppText.trf(context, '{0}: {1} {2} {3}', [isIn ? "Masuk" : "Keluar", h.qty, h.unit, h.itemName]),
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            subtitle: Text(AppText.trf(context, '{0} • Oleh: {1} • {2}', [h.reason ?? h.notes, h.createdBy, AppFormat.dateTime(h.createdAt)]),
            ),
            trailing: h.totalPrice > 0
                ? Text(
                    AppFormat.rupiah(h.totalPrice),
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: t.textDark,
                    ),
                  )
                : null,
          ),
        );
      },
    );
  }
}

class _ExpenseManageTab extends StatelessWidget {
  const _ExpenseManageTab();

  void _openAddExpense(BuildContext context) {
    final nameCtrl = TextEditingController();
    final amountCtrl = TextEditingController();
    final descCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Catat Biaya Operasional'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              decoration: InputDecoration(
                labelText: AppText.tr(context, 'Nama Pengeluaran'),
                hintText: AppText.tr(context, 'Listrik, Gas LPG, Sewa, Gaji'),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: amountCtrl,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: AppText.tr(context, 'Jumlah Biaya (Rp)')),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: descCtrl,
              decoration: InputDecoration(
                labelText: AppText.tr(context, 'Keterangan Tambahan'),
                hintText: AppText.tr(context, 'Bulan Oktober, Toko Utama'),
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
            onPressed: () async {
              final n = nameCtrl.text.trim();
              final a = int.tryParse(amountCtrl.text.trim()) ?? 0;
              if (n.isEmpty || a <= 0) return;
              final now = DateTime.now().toIso8601String();
              final u = AuthService.instance.currentUser;
              await LocalDbService.instance.saveExpense(
                actorId: u?.id,
                actorName: u?.name,
                actorRole: u?.role,
                ExpenseModel(
                  id: '',
                  name: n,
                  date: now,
                  amount: a,
                  description: descCtrl.text.trim().isEmpty
                      ? 'Pengeluaran operasional'
                      : descCtrl.text.trim(),
                  createdAt: now,
                ),
              );
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Simpan Biaya'),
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
        final expenses = LocalDbService.instance.expenses;
        return Scaffold(
          backgroundColor: t.background,
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => _openAddExpense(context),
            backgroundColor: t.primary,
            foregroundColor: Colors.white,
            icon: const Icon(Icons.add_rounded),
            label: const Text('Catat Biaya'),
          ),
          body: expenses.isEmpty
              ? const Center(
                  child: Text('Belum ada catatan biaya operasional.'),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 100),
                  itemCount: expenses.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, i) {
                    final e = expenses[i];
                    return Card(
                      child: ListTile(
                        title: Text(
                          e.name,
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        subtitle: Text(AppText.trf(context, '{0} • {1}', [e.description, AppFormat.dateTime(e.date)]),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              AppFormat.rupiah(e.amount),
                              style: TextStyle(
                                fontWeight: FontWeight.w900,
                                color: t.danger,
                              ),
                            ),
                            IconButton(
                              icon: Icon(
                                Icons.delete_outline_rounded,
                                color: t.danger,
                                size: 20,
                              ),
                              onPressed: () {
                                final u = AuthService.instance.currentUser;
                                LocalDbService.instance.deleteExpense(
                                  e.id,
                                  actorId: u?.id,
                                  actorName: u?.name,
                                  actorRole: u?.role,
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        );
      },
    );
  }
}

/// Thumbnail kecil foto menu (placeholder bila kosong).
class _MenuThumb extends StatelessWidget {
  final String photo;

  const _MenuThumb({required this.photo});

  @override
  Widget build(BuildContext context) {
    final t = context.appTokens;
    final provider = MenuPhotoService.providerFor(photo);
    return Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        color: t.surfaceSoft,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: t.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: provider == null
          ? Icon(
              Icons.restaurant_menu_rounded,
              size: 20,
              color: t.textMuted,
            )
          : Image(image: provider, fit: BoxFit.cover),
    );
  }
}

/// Panel Grup Stok: tambah stok pagi hari dan hitung sisa nyata.
class _PoolPanel extends StatelessWidget {
  const _PoolPanel();

  @override
  Widget build(BuildContext context) {
    final t = context.appTokens;
    final pools = LocalDbService.instance.stockPools;
    if (pools.isEmpty) return const SizedBox.shrink();
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Grup Stok Bersama',
              style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14),
            ),
            const SizedBox(height: 8),
            for (final p in pools)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            p.name,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 13.5,
                            ),
                          ),
                          Text(
                            AppText.trf(context, 'Sisa {0} porsi{1}', [
                              p.qty,
                              p.perUnit > 1
                                  ? ' (≈ ${(p.qty / p.perUnit).toStringAsFixed(1)} ${p.unit})'
                                  : '',
                            ]),
                            style: TextStyle(
                              fontSize: 11.5,
                              color: t.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    OutlinedButton(
                      onPressed: () => _add(context, p),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        minimumSize: const Size(0, 34),
                      ),
                      child: const Text(
                        '+ Stok',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                    const SizedBox(width: 6),
                    OutlinedButton(
                      onPressed: () => _count(context, p),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        minimumSize: const Size(0, 34),
                      ),
                      child: const Text(
                        'Hitung Sisa',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                    const SizedBox(width: 6),
                    IconButton(
                      icon: Icon(Icons.delete_outline, size: 20, color: t.danger),
                      onPressed: () async {
                        final confirm = await showDialog<bool>(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            title: Text(AppText.trf(context, 'Hapus Grup {0}?', [p.name])),
                            content: const Text(
                              'Menu yang terhubung ke grup ini akan diubah menjadi "Tanpa Stok".',
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(ctx, false),
                                child: const Text('Batal'),
                              ),
                              ElevatedButton(
                                onPressed: () => Navigator.pop(ctx, true),
                                style: ElevatedButton.styleFrom(backgroundColor: t.danger),
                                child: const Text('Hapus'),
                              ),
                            ],
                          ),
                        );
                        if (confirm == true) {
                          await LocalDbService.instance.deleteStockPool(p.id);
                        }
                      },
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _add(BuildContext context, StockPoolModel p) async {
    final qtyCtrl = TextEditingController(text: '1');
    final priceCtrl = TextEditingController();
    final stockItems = LocalDbService.instance.stockItems;
    String source = 'buy'; // 'buy' | 'warehouse'
    String? selectedStockId = stockItems.isNotEmpty
        ? stockItems.first.id
        : null;

    int qty() => int.tryParse(qtyCtrl.text.trim()) ?? 0;
    int unitPrice() => int.tryParse(priceCtrl.text.trim()) ?? 0;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDState) => AlertDialog(
          title: Text(AppText.trf(context, 'Tambah Stok {0}', [p.name])),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  AppText.trf(
                    context,
                    'Sisa sekarang {0} porsi. Sisa kemarin tetap dipakai, jumlah baru hanya ditambahkan.',
                    [p.qty],
                  ),
                  style: const TextStyle(fontSize: 12.5),
                ),
                const SizedBox(height: 12),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'buy', label: Text('Beli Baru')),
                    ButtonSegment(
                      value: 'warehouse',
                      label: Text('Ambil Gudang'),
                    ),
                  ],
                  selected: {source},
                  onSelectionChanged: (s) => setDState(() => source = s.first),
                ),
                const SizedBox(height: 12),
                if (source == 'warehouse') ...[
                  if (stockItems.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        'Belum ada daftar bahan baku di gudang.',
                        style: TextStyle(color: ctx.appTokens.danger, fontSize: 12),
                      ),
                    )
                  else ...[
                    DropdownButtonFormField<String>(
                      initialValue: selectedStockId,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: AppText.tr(context, 'Pilih Bahan dari Gudang'),
                      ),
                      items: stockItems
                          .map(
                            (s) => DropdownMenuItem(
                              value: s.id,
                              child: Text(AppText.trf(context, '{0} (sisa {1} {2})', [s.name, s.currentStock, s.unit]),
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: (v) => setDState(() => selectedStockId = v),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: qtyCtrl,
                      autofocus: true,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: AppText.tr(context, 'Ambil Berapa'),
                        suffixText: stockItems
                            .where((s) => s.id == selectedStockId)
                            .firstOrNull
                            ?.unit,
                      ),
                      onChanged: (_) => setDState(() {}),
                    ),
                    const SizedBox(height: 8),
                    Text(AppText.trf(context, '{0} x {1} = {2} porsi masuk ke {3}', [qty(), p.perUnit, qty() * p.perUnit, p.name]),
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ] else ...[
                  TextField(
                    controller: qtyCtrl,
                    autofocus: true,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: AppText.trf(context, 'Jumlah ({0})', [p.unit]),
                      helperText: AppText.trf(context, '1 {0} = {1} porsi', [p.unit, p.perUnit]),
                    ),
                    onChanged: (_) => setDState(() {}),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: priceCtrl,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: AppText.tr(context, 'Harga Satuan (Rp)'),
                            suffixText: '/ ${p.unit}',
                          ),
                          onChanged: (_) => setDState(() {}),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: InputDecorator(
                          decoration: InputDecoration(
                            labelText: AppText.tr(context, 'Total'),
                            helperText: AppText.tr(context, 'Otomatis'),
                          ),
                          child: Text(
                            AppFormat.rupiah(unitPrice() * qty()),
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Batal'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Tambah'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    final n = qty();
    if (n <= 0) return;
    // Beli baru: total = qty x harga satuan (dihitung otomatis, tidak diketik).
    final cost = unitPrice() * n;

    try {
      await LocalDbService.instance.addPoolStock(
        poolId: p.id,
        units: n,
        source: source,
        cost: cost,
        warehouseItemId: selectedStockId,
        warehouseItemQty: n,
        actor: AuthService.instance.currentUser,
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceAll('Exception: ', ''))),
      );
    }
  }

  Future<void> _count(BuildContext context, StockPoolModel p) async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(AppText.trf(context, 'Hitung Sisa {0}', [p.name])),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              AppText.trf(
                context,
                'Catatan sistem: {0} porsi. Hitung yang benar-benar ada sekarang. Kekurangannya dicatat sebagai susut/terbuang.',
                [p.qty],
              ),
              style: const TextStyle(fontSize: 12.5),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: ctrl,
              autofocus: true,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: AppText.tr(context, 'Sisa nyata (porsi)'),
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
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final n = int.tryParse(ctrl.text.trim());
    if (n == null || n < 0) return;
    final diff = await LocalDbService.instance.reconcilePool(
      poolId: p.id,
      actualPortions: n,
      actor: AuthService.instance.currentUser,
    );
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          diff == 0
              ? 'Sisa cocok dengan catatan.'
              : diff < 0
              ? 'Susut ${-diff} porsi dicatat.'
              : 'Lebih $diff porsi dari catatan.',
        ),
      ),
    );
  }
}
