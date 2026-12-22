import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:dfresto_mobile/models/models.dart';
import 'package:dfresto_mobile/services/local_db_service.dart';
import 'package:dfresto_mobile/services/migration_service.dart';
import 'package:dfresto_mobile/services/security_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('dfresto_tx_stock_test_');
    LocalDbService.overrideBaseDir = tempDir.path;
    SecurityService.overrideDirectory = tempDir.path;
    await LocalDbService.instance.resetAllData();
    await LocalDbService.instance.initialize();
    await MigrationService.instance.setSchemaVersion(DbSchemaVersion.universal);
  });

  tearDown(() async {
    LocalDbService.overrideBaseDir = null;
    SecurityService.overrideDirectory = null;
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  test('T11: Jual menu direct -> StockItem.qty berkurang', () async {
    final db = LocalDbService.instance;
    final cashier = db.users.first;

    // 1. Buat StockItem
    const stockItem = StockItemModel(
      id: 'si_bensin',
      name: 'Bensin 1 Liter',
      category: 'Barang Retail',
      unit: 'liter',
      minStock: 2,
      currentStock: 10,
      pricePerUnit: 10000,
      createdAt: '2026-01-01',
    );
    await db.saveStockItem(stockItem);

    // 2. Buat Menu direct
    const menu = MenuItemModel(
      id: 'm_bensin',
      name: 'Bensin 1 Liter',
      price: 10000,
      category: 'Barang Retail',
      stockMode: StockMode.direct,
      stockItemId: 'si_bensin',
      createdAt: '2026-01-01',
    );
    await db.saveMenu(menu);

    // 3. Jual 3 liter
    await db.saveTransaction(
      cashier: cashier,
      cart: [
        const OrderItemModel(
          menuId: 'm_bensin',
          name: 'Bensin 1 Liter',
          price: 10000,
          qty: 3,
        ),
      ],
      total: 30000,
      cashReceived: 50000,
      paymentMethod: 'Tunai',
      takeaway: false,
    );

    final updated = db.stockItems.firstWhere((s) => s.id == 'si_bensin');
    expect(updated.currentStock, 7); // 10 - 3 = 7
  });

  test('T12: Jual menu pool -> StockPool.qty berkurang', () async {
    final db = LocalDbService.instance;
    final cashier = db.users.first;

    // 1. Buat Pool
    const pool = StockPoolModel(
      id: 'pool_ayam',
      name: 'Ayam',
      qty: 40,
    );
    await db.saveStockPool(pool);

    // 2. Buat 2 menu pool
    await db.saveMenu(const MenuItemModel(
      id: 'm_geprek',
      name: 'Ayam Geprek',
      price: 15000,
      category: 'Makanan',
      stockMode: StockMode.pool,
      stockPoolId: 'pool_ayam',
      createdAt: '2026-01-01',
    ));
    await db.saveMenu(const MenuItemModel(
      id: 'm_bakar',
      name: 'Ayam Bakar',
      price: 17000,
      category: 'Makanan',
      stockMode: StockMode.pool,
      stockPoolId: 'pool_ayam',
      createdAt: '2026-01-01',
    ));

    // 3. Jual 2 Geprek + 3 Bakar = 5 porsi pool ayam
    await db.saveTransaction(
      cashier: cashier,
      cart: [
        const OrderItemModel(
          menuId: 'm_geprek',
          name: 'Ayam Geprek',
          price: 15000,
          qty: 2,
        ),
        const OrderItemModel(
          menuId: 'm_bakar',
          name: 'Ayam Bakar',
          price: 17000,
          qty: 3,
        ),
      ],
      total: 81000,
      cashReceived: 100000,
      paymentMethod: 'Tunai',
      takeaway: false,
    );

    final updatedPool = db.stockPools.firstWhere((p) => p.id == 'pool_ayam');
    expect(updatedPool.qty, 35); // 40 - 5 = 35
  });

  test('T13: Jual menu none -> stok tidak berubah', () async {
    final db = LocalDbService.instance;
    final cashier = db.users.first;

    await db.saveMenu(const MenuItemModel(
      id: 'm_ongkir',
      name: 'Biaya Kirim',
      price: 5000,
      category: 'Jasa',
      stockMode: StockMode.none,
      createdAt: '2026-01-01',
    ));

    await db.saveTransaction(
      cashier: cashier,
      cart: [
        const OrderItemModel(
          menuId: 'm_ongkir',
          name: 'Biaya Kirim',
          price: 5000,
          qty: 1,
        ),
      ],
      total: 5000,
      cashReceived: 10000,
      paymentMethod: 'Tunai',
      takeaway: false,
    );

    // Pastikan tidak ada stockItems atau pools yang terpotong
    expect(db.stockItems, isEmpty);
    expect(db.stockPools, isEmpty);
  });

  test('T14: Void menu direct & pool -> Restore qty benar', () async {
    final db = LocalDbService.instance;
    final cashier = db.users.first;

    // Siapkan StockItem
    await db.saveStockItem(const StockItemModel(
      id: 'si_rokok',
      name: 'Rokok',
      category: 'Retail',
      unit: 'bungkus',
      minStock: 2,
      currentStock: 10,
      pricePerUnit: 25000,
      createdAt: '2026-01-01',
    ));
    await db.saveMenu(const MenuItemModel(
      id: 'm_rokok',
      name: 'Rokok',
      price: 25000,
      category: 'Retail',
      stockMode: StockMode.direct,
      stockItemId: 'si_rokok',
      createdAt: '2026-01-01',
    ));

    // Siapkan Pool
    await db.saveStockPool(const StockPoolModel(
      id: 'p_bebek',
      name: 'Bebek',
      qty: 20,
    ));
    await db.saveMenu(const MenuItemModel(
      id: 'm_bebek',
      name: 'Bebek Goreng',
      price: 30000,
      category: 'Makanan',
      stockMode: StockMode.pool,
      stockPoolId: 'p_bebek',
      createdAt: '2026-01-01',
    ));

    // Transaksi beli 2 rokok + 4 bebek
    final tx = await db.saveTransaction(
      cashier: cashier,
      cart: [
        const OrderItemModel(menuId: 'm_rokok', name: 'Rokok', price: 25000, qty: 2),
        const OrderItemModel(menuId: 'm_bebek', name: 'Bebek Goreng', price: 30000, qty: 4),
      ],
      total: 170000,
      cashReceived: 200000,
      paymentMethod: 'Tunai',
      takeaway: false,
    );

    expect(db.stockItems.firstWhere((s) => s.id == 'si_rokok').currentStock, 8); // 10 - 2
    expect(db.stockPools.firstWhere((p) => p.id == 'p_bebek').qty, 16); // 20 - 4

    // Batalkan transaksi (Void)
    await db.voidTransaction(
      id: tx.id,
      reason: 'Pelanggan salah pesan',
      actor: cashier,
    );

    // Kuantitas kembali utuh
    expect(db.stockItems.firstWhere((s) => s.id == 'si_rokok').currentStock, 10);
    expect(db.stockPools.firstWhere((p) => p.id == 'p_bebek').qty, 20);
  });

  test('T16: cart 2 item direct, item 2 gagal karena stok kurang -> item 1 di-rollback', () async {
    final db = LocalDbService.instance;
    final cashier = db.users.first;

    // Item A: 10
    await db.saveStockItem(const StockItemModel(
      id: 'si_a',
      name: 'Item A',
      category: 'Retail',
      unit: 'pcs',
      minStock: 1,
      currentStock: 10,
      pricePerUnit: 1000,
      createdAt: '2026-01-01',
    ));
    await db.saveMenu(const MenuItemModel(
      id: 'm_a',
      name: 'Menu A',
      price: 2000,
      category: 'Retail',
      stockMode: StockMode.direct,
      stockItemId: 'si_a',
      createdAt: '2026-01-01',
    ));

    // Item B: 1
    await db.saveStockItem(const StockItemModel(
      id: 'si_b',
      name: 'Item B',
      category: 'Retail',
      unit: 'pcs',
      minStock: 1,
      currentStock: 1,
      pricePerUnit: 1000,
      createdAt: '2026-01-01',
    ));
    await db.saveMenu(const MenuItemModel(
      id: 'm_b',
      name: 'Menu B',
      price: 2000,
      category: 'Retail',
      stockMode: StockMode.direct,
      stockItemId: 'si_b',
      createdAt: '2026-01-01',
    ));

    final beforeA = db.stockItems.firstWhere((s) => s.id == 'si_a').currentStock;
    final beforeB = db.stockItems.firstWhere((s) => s.id == 'si_b').currentStock;

    // Cart: A x5, B x10 (B akan gagal karena cuma ada 1)
    await expectLater(
      db.saveTransaction(
        cashier: cashier,
        cart: const [
          OrderItemModel(menuId: 'm_a', name: 'Menu A', price: 2000, qty: 5),
          OrderItemModel(menuId: 'm_b', name: 'Menu B', price: 2000, qty: 10),
        ],
        total: 30000,
        cashReceived: 50000,
        paymentMethod: 'Tunai',
        takeaway: false,
      ),
      throwsA(isA<InsufficientStock>()),
    );

    final afterA = db.stockItems.firstWhere((s) => s.id == 'si_a').currentStock;
    final afterB = db.stockItems.firstWhere((s) => s.id == 'si_b').currentStock;

    expect(afterA, beforeA, reason: 'Item A harus di-rollback ke stok awal');
    expect(afterB, beforeB, reason: 'Item B tidak boleh terpotong');
    expect(db.transactions, isEmpty, reason: 'Invoice tidak boleh tersimpan');
  });

  test('T17: item 1 direct sukses, item 2 pool gagal -> keduanya di-rollback utuh', () async {
    final db = LocalDbService.instance;
    final cashier = db.users.first;

    // Direct: stok 8
    await db.saveStockItem(const StockItemModel(
      id: 'si_snack',
      name: 'Snack',
      category: 'Snack',
      unit: 'pcs',
      minStock: 1,
      currentStock: 8,
      pricePerUnit: 5000,
      createdAt: '2026-01-01',
    ));
    await db.saveMenu(const MenuItemModel(
      id: 'm_snack',
      name: 'Snack',
      price: 7000,
      category: 'Snack',
      stockMode: StockMode.direct,
      stockItemId: 'si_snack',
      createdAt: '2026-01-01',
    ));

    // Pool: stok 2
    await db.saveStockPool(const StockPoolModel(
      id: 'p_lele',
      name: 'Lele',
      qty: 2,
    ));
    await db.saveMenu(const MenuItemModel(
      id: 'm_lele',
      name: 'Pecel Lele',
      price: 15000,
      category: 'Makanan',
      stockMode: StockMode.pool,
      stockPoolId: 'p_lele',
      createdAt: '2026-01-01',
    ));

    // Cart: Snack x4, Lele x5 (Lele kurang, butuh 5 cuma ada 2)
    await expectLater(
      db.saveTransaction(
        cashier: cashier,
        cart: const [
          OrderItemModel(menuId: 'm_snack', name: 'Snack', price: 7000, qty: 4),
          OrderItemModel(menuId: 'm_lele', name: 'Pecel Lele', price: 15000, qty: 5),
        ],
        total: 103000,
        cashReceived: 150000,
        paymentMethod: 'Tunai',
        takeaway: false,
      ),
      throwsA(isA<InsufficientStock>()),
    );

    expect(db.stockItems.firstWhere((s) => s.id == 'si_snack').currentStock, 8);
    expect(db.stockPools.firstWhere((p) => p.id == 'p_lele').qty, 2);
    expect(db.transactions, isEmpty);
  });

  test('T18: item 1 pool sukses, item 2 direct gagal -> keduanya di-rollback utuh', () async {
    final db = LocalDbService.instance;
    final cashier = db.users.first;

    // Pool: stok 10
    await db.saveStockPool(const StockPoolModel(
      id: 'p_sapi',
      name: 'Sapi',
      qty: 10,
    ));
    await db.saveMenu(const MenuItemModel(
      id: 'm_rawon',
      name: 'Rawon',
      price: 25000,
      category: 'Makanan',
      stockMode: StockMode.pool,
      stockPoolId: 'p_sapi',
      createdAt: '2026-01-01',
    ));

    // Direct: stok 2
    await db.saveStockItem(const StockItemModel(
      id: 'si_kerupuk',
      name: 'Kerupuk Kaleng',
      category: 'Snack',
      unit: 'pcs',
      minStock: 1,
      currentStock: 2,
      pricePerUnit: 1000,
      createdAt: '2026-01-01',
    ));
    await db.saveMenu(const MenuItemModel(
      id: 'm_kerupuk',
      name: 'Kerupuk Kaleng',
      price: 2000,
      category: 'Snack',
      stockMode: StockMode.direct,
      stockItemId: 'si_kerupuk',
      createdAt: '2026-01-01',
    ));

    // Cart: Rawon x3 (sukses potong pool), Kerupuk x5 (gagal karena cuma ada 2)
    await expectLater(
      db.saveTransaction(
        cashier: cashier,
        cart: const [
          OrderItemModel(menuId: 'm_rawon', name: 'Rawon', price: 25000, qty: 3),
          OrderItemModel(menuId: 'm_kerupuk', name: 'Kerupuk Kaleng', price: 2000, qty: 5),
        ],
        total: 85000,
        cashReceived: 100000,
        paymentMethod: 'Tunai',
        takeaway: false,
      ),
      throwsA(isA<InsufficientStock>()),
    );

    expect(db.stockPools.firstWhere((p) => p.id == 'p_sapi').qty, 10,
        reason: 'Pool Sapi harus kembali ke 10');
    expect(db.stockItems.firstWhere((s) => s.id == 'si_kerupuk').currentStock, 2,
        reason: 'Direct Kerupuk tetap 2');
    expect(db.transactions, isEmpty);
  });
}
