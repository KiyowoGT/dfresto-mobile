import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:dfresto_mobile/models/models.dart';
import 'package:dfresto_mobile/services/local_db_service.dart';
import 'package:dfresto_mobile/services/migration_service.dart';
import 'package:dfresto_mobile/services/security_service.dart';

/// Menu mode NONE tidak boleh punya stok: selalu bisa dijual, tanpa mutasi.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('dfresto_none_test_');
    LocalDbService.overrideBaseDir = tempDir.path;
    SecurityService.overrideDirectory = tempDir.path;
    await LocalDbService.instance.resetAllData();
    await LocalDbService.instance.initialize();
    await MigrationService.instance.setSchemaVersion(DbSchemaVersion.universal);
  });

  tearDown(() async {
    LocalDbService.overrideBaseDir = null;
    SecurityService.overrideDirectory = null;
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });

  Future<void> saveNoneMenu(String id, String name) async {
    await LocalDbService.instance.saveMenu(MenuItemModel(
      id: id,
      name: name,
      price: 4000,
      category: 'Minuman',
      stockMode: StockMode.none,
      stock: null,
      createdAt: '2026-01-01',
    ));
  }

  Future<void> savePoolAndMenu() async {
    final db = LocalDbService.instance;
    await db.saveStockPool(const StockPoolModel(
      id: 'p_ayam',
      name: 'Ayam',
      qty: 10,
      unit: 'ekor',
      perUnit: 8,
    ));
    await db.saveMenu(const MenuItemModel(
      id: 'm_dada',
      name: 'Dada',
      price: 15000,
      category: 'Makanan',
      stockMode: StockMode.pool,
      stockPoolId: 'p_ayam',
      createdAt: '2026-01-01',
    ));
  }

  test('menu NONE disimpan dengan stock null', () async {
    await saveNoneMenu('m_esteh', 'Es Teh');
    final menu = LocalDbService.instance.menus.firstWhere((m) => m.id == 'm_esteh');
    expect(menu.stockMode, StockMode.none);
    expect(menu.stock, isNull);
    expect(LocalDbService.instance.effectiveStockOf(menu), 0);
  });

  test('menu NONE selalu bisa ditambahkan ke cart walau stok 0', () async {
    await saveNoneMenu('m_esteh', 'Es Teh');
    final menu = LocalDbService.instance.menus.firstWhere((m) => m.id == 'm_esteh');

    // Simulasi gate POS: mode none dianggap selalu tersedia
    final noStock = menu.stockMode == StockMode.none;
    final available = LocalDbService.instance.effectiveStockOf(menu);
    expect(noStock || available > 0, isTrue);
  });

  test('cart NONE saja (5 porsi) lolos checkout tanpa memotong stok', () async {
    final db = LocalDbService.instance;
    await saveNoneMenu('m_esteh', 'Es Teh');

    final tx = await db.saveTransaction(
      cashier: db.users.first,
      cart: const [
        OrderItemModel(menuId: 'm_esteh', name: 'Es Teh', price: 4000, qty: 5),
      ],
      total: 20000,
      cashReceived: 20000,
      paymentMethod: 'Tunai',
      takeaway: false,
    );

    expect(tx.invoice, isNotEmpty);
    final menu = db.menus.firstWhere((m) => m.id == 'm_esteh');
    expect(menu.stock, isNull, reason: 'NONE tidak boleh menyimpan sisa stok');
    expect(db.stockItems, isEmpty);
    expect(db.stockPools, isEmpty);
  });

  test('cart gabungan NONE + POOL lolos dan hanya memotong pool', () async {
    final db = LocalDbService.instance;
    await savePoolAndMenu();
    await saveNoneMenu('m_esteh', 'Es Teh');

    await db.saveTransaction(
      cashier: db.users.first,
      cart: const [
        OrderItemModel(menuId: 'm_esteh', name: 'Es Teh', price: 4000, qty: 3),
        OrderItemModel(menuId: 'm_dada', name: 'Dada', price: 15000, qty: 2),
      ],
      total: 42000,
      cashReceived: 50000,
      paymentMethod: 'Tunai',
      takeaway: false,
    );

    final pool = db.stockPools.firstWhere((p) => p.id == 'p_ayam');
    expect(pool.qty, 8, reason: 'hanya Dada yang memotong pool');
  });

  test('NONE dalam jumlah besar tidak ditolak validasi aggregate', () async {
    final db = LocalDbService.instance;
    await savePoolAndMenu();
    await saveNoneMenu('m_nasi', 'Nasi Putih');

    // Pool hanya 10; Nasi Putih 50 tidak boleh menambah poolDemand
    await db.saveTransaction(
      cashier: db.users.first,
      cart: const [
        OrderItemModel(menuId: 'm_nasi', name: 'Nasi Putih', price: 3000, qty: 50),
        OrderItemModel(menuId: 'm_dada', name: 'Dada', price: 15000, qty: 10),
      ],
      total: 300000,
      cashReceived: 300000,
      paymentMethod: 'Tunai',
      takeaway: false,
    );

    expect(db.stockPools.firstWhere((p) => p.id == 'p_ayam').qty, 0);
  });

  test('data lama: menu NONE dengan stock 0 dinormalkan jadi null', () async {
    final db = LocalDbService.instance;
    // Tulis fixture mentah meniru data lama (stock 0, mode none)
    await saveNoneMenu('m_lama', 'Nasi Putih');
    final idx = db.menus.indexWhere((m) => m.id == 'm_lama');
    final corrupted = db.menus[idx].copyWith(stock: 0);
    expect(corrupted.stock, 0);
    await db.saveMenu(corrupted.copyWith(stock: 0));

    // Restart: initialize menjalankan normalisasi
    await db.initialize();
    final fixed = db.menus.firstWhere((m) => m.id == 'm_lama');
    expect(fixed.stock, isNull);
  });
}
