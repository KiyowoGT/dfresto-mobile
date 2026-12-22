import '../models/models.dart';
import 'code_generator_service.dart';
import 'local_db_service.dart';

class BusinessPresetService {
  static final BusinessPresetService instance = BusinessPresetService._();
  BusinessPresetService._();

  /// Mengambil BusinessType yang sedang aktif dari metadata DB.
  BusinessType getBusinessType() {
    final meta = LocalDbService.instance.readMeta('business_type');
    if (meta == BusinessType.campuran.name) {
      return BusinessType.campuran;
    }
    return BusinessType.fnb;
  }

  /// Menandai apakah pengguna sudah melewati langkah pilih jenis usaha.
  bool hasChosenBusinessType() {
    return LocalDbService.instance.readMeta('has_chosen_business_type') == 'true';
  }

  /// Mengambil label UI dinamis berdasarkan jenis usaha aktif.
  BusinessLabels getLabels() {
    return BusinessLabels.forType(getBusinessType());
  }

  /// Mengambil preset lengkap berdasarkan jenis usaha aktif.
  BusinessPreset getPreset() {
    return BusinessPreset.of(getBusinessType());
  }

  /// Aturan §4: HANYA simpan konfigurasi & label UI. TIDAK seed apa pun!
  Future<void> applyBusinessType(BusinessType type) async {
    final db = LocalDbService.instance;
    await db.writeMeta('business_type', type.name);
    await db.writeMeta('has_chosen_business_type', 'true');
    await db.logActivity(
      action: 'config',
      target: 'business_type',
      detail: 'Mengubah jenis usaha menjadi: ${type.name.toUpperCase()}',
    );
  }

  /// Aturan §4 & §6: Murni seeder template, idempotent (tidak menduplikasi data).
  Future<void> applyMenuTemplate(
    MenuTemplate template, {
    bool includeCampuranRetail = false,
  }) async {
    final db = LocalDbService.instance;
    final now = DateTime.now().toIso8601String();

    switch (template) {
      case MenuTemplate.warungAyam:
        // 1. StockPool "Ayam"
        StockPoolModel pool = db.stockPools
            .where((p) => p.name.toLowerCase() == 'ayam')
            .firstOrNull ??
            StockPoolModel(
              id: 'pool_ayam_${DateTime.now().millisecondsSinceEpoch}',
              name: 'Ayam',
              qty: 40,
              unit: 'porsi',
              perUnit: 8,
            );
        if (!db.stockPools.any((p) => p.id == pool.id)) {
          await db.saveStockPool(pool);
        }

        // 2. 3 Menu Ayam yang share pool
        final ayamMenus = [
          {'name': 'Ayam Geprek', 'price': 15000},
          {'name': 'Ayam Bakar', 'price': 17000},
          {'name': 'Ayam Penyet', 'price': 16000},
        ];

        for (final m in ayamMenus) {
          final exists = db.menus.any((x) => x.name.toLowerCase() == m['name']!.toString().toLowerCase());
          if (!exists) {
            await db.saveMenu(MenuItemModel(
              id: CodeGeneratorService.generateMenuId(category: 'Makanan'),
              name: m['name'] as String,
              price: m['price'] as int,
              category: 'Makanan',
              stockMode: StockMode.pool,
              stockPoolId: pool.id,
              stock: null,
              createdAt: now,
            ));
          }
        }
        break;

      case MenuTemplate.warungNasi:
        // 1. Menu None (Nasi Goreng & Mie Goreng)
        final noneMenus = [
          {'name': 'Nasi Goreng Spesial', 'price': 18000},
          {'name': 'Mie Goreng', 'price': 16000},
        ];
        for (final m in noneMenus) {
          final exists = db.menus.any((x) => x.name.toLowerCase() == m['name']!.toString().toLowerCase());
          if (!exists) {
            await db.saveMenu(MenuItemModel(
              id: CodeGeneratorService.generateMenuId(category: 'Makanan'),
              name: m['name'] as String,
              price: m['price'] as int,
              category: 'Makanan',
              stockMode: StockMode.none,
              stock: null,
              createdAt: now,
            ));
          }
        }

        // 2. Es Teh (Direct ke StockItem)
        StockItemModel estehItem = db.stockItems
            .where((s) => s.name.toLowerCase() == 'es teh')
            .firstOrNull ??
            StockItemModel(
              id: CodeGeneratorService.generateStockId(category: 'Minuman'),
              name: 'Es Teh',
              category: 'Minuman',
              unit: 'gelas',
              minStock: 5,
              currentStock: 50,
              pricePerUnit: 2000,
              createdAt: now,
            );
        if (!db.stockItems.any((s) => s.id == estehItem.id)) {
          await db.saveStockItem(estehItem);
        }

        if (!db.menus.any((x) => x.name.toLowerCase() == 'es teh')) {
          await db.saveMenu(MenuItemModel(
            id: CodeGeneratorService.generateMenuId(category: 'Minuman'),
            name: 'Es Teh',
            price: 4000,
            category: 'Minuman',
            stockMode: StockMode.direct,
            stockItemId: estehItem.id,
            stock: null,
            createdAt: now,
          ));
        }
        break;

      case MenuTemplate.kedaiMinuman:
        final drinkList = [
          {'name': 'Es Teh', 'price': 4000},
          {'name': 'Es Jeruk', 'price': 6000},
          {'name': 'Kopi Hitam', 'price': 5000},
        ];
        for (final d in drinkList) {
          final name = d['name'] as String;
          StockItemModel drinkItem = db.stockItems
              .where((s) => s.name.toLowerCase() == name.toLowerCase())
              .firstOrNull ??
              StockItemModel(
                id: CodeGeneratorService.generateStockId(category: 'Minuman'),
                name: name,
                category: 'Minuman',
                unit: 'gelas',
                minStock: 5,
                currentStock: 50,
                pricePerUnit: 2000,
                createdAt: now,
              );
          if (!db.stockItems.any((s) => s.id == drinkItem.id)) {
            await db.saveStockItem(drinkItem);
          }

          if (!db.menus.any((x) => x.name.toLowerCase() == name.toLowerCase())) {
            await db.saveMenu(MenuItemModel(
              id: CodeGeneratorService.generateMenuId(category: 'Minuman'),
              name: name,
              price: d['price'] as int,
              category: 'Minuman',
              stockMode: StockMode.direct,
              stockItemId: drinkItem.id,
              stock: null,
              createdAt: now,
            ));
          }
        }
        break;

      case MenuTemplate.kosong:
        // Tidak seed apa pun
        break;
    }

    // Jika usaha campuran, tambahkan produk retail (idempotent)
    if (includeCampuranRetail) {
      await seedCampuranRetail();
    }
  }

  /// Tambah produk retail khas toko campuran (idempotent, cek nama sebelum insert).
  Future<void> seedCampuranRetail() async {
    final db = LocalDbService.instance;
    final now = DateTime.now().toIso8601String();

    final retailItems = [
      {
        'name': 'Bensin 1 Liter',
        'category': 'Retail',
        'unit': 'liter',
        'unitCost': 10000.0,
        'price': 10000,
      },
      {
        'name': 'Rokok (per bungkus)',
        'category': 'Retail',
        'unit': 'bungkus',
        'unitCost': 25000.0,
        'price': 25000,
      },
      {
        'name': 'Air Galon',
        'category': 'Retail',
        'unit': 'galon',
        'unitCost': 20000.0,
        'price': 20000,
      },
    ];

    for (final r in retailItems) {
      final name = r['name'] as String;
      StockItemModel sItem = db.stockItems
          .where((s) => s.name.toLowerCase() == name.toLowerCase())
          .firstOrNull ??
          StockItemModel(
            id: CodeGeneratorService.generateStockId(category: r['category'] as String),
            name: name,
            category: r['category'] as String,
            unit: r['unit'] as String,
            minStock: 2,
            currentStock: 0,
            pricePerUnit: (r['unitCost'] as double).toInt(),
            unitCost: r['unitCost'] as double,
            createdAt: now,
          );
      if (!db.stockItems.any((s) => s.id == sItem.id)) {
        await db.saveStockItem(sItem);
      }

      if (!db.menus.any((m) => m.name.toLowerCase() == name.toLowerCase())) {
        await db.saveMenu(MenuItemModel(
          id: CodeGeneratorService.generateMenuId(category: r['category'] as String),
          name: name,
          price: r['price'] as int,
          category: r['category'] as String,
          stockMode: StockMode.direct,
          stockItemId: sItem.id,
          stock: null,
          createdAt: now,
        ));
      }
    }
  }
}
