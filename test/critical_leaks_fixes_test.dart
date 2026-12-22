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
    tempDir = await Directory.systemTemp.createTemp('dfresto_critical_test_');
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

  test('Fix #4: addPoolStock Beli Baru mencatat ExpenseModel', () async {
    final db = LocalDbService.instance;
    await db.saveStockPool(const StockPoolModel(
      id: 'p_ayam',
      name: 'Ayam',
      qty: 0,
      unit: 'ekor',
      perUnit: 8,
    ));

    await db.addPoolStock(
      poolId: 'p_ayam',
      units: 5,
      source: 'buy',
      cost: 175000,
    );

    final pool = db.stockPools.firstWhere((p) => p.id == 'p_ayam');
    expect(pool.qty, 40); // 5 ekor x 8 porsi

    final expenses = db.expenses;
    expect(expenses.any((e) => e.amount == 175000 && e.name == 'Belanja Porsi / Pool'), isTrue);
  });

  test('Fix #4: addPoolStock Ambil Gudang memotong StockItem tanpa mencatat Expense', () async {
    final db = LocalDbService.instance;
    await db.saveStockItem(const StockItemModel(
      id: 'si_ayam_beku',
      name: 'Ayam Beku Karkas',
      category: 'Bahan Baku',
      unit: 'ekor',
      minStock: 2,
      currentStock: 10,
      pricePerUnit: 35000,
      createdAt: '2026-01-01',
    ));

    await db.saveStockPool(const StockPoolModel(
      id: 'p_ayam_goreng',
      name: 'Ayam Goreng',
      qty: 0,
      unit: 'ekor',
      perUnit: 8,
    ));

    await db.addPoolStock(
      poolId: 'p_ayam_goreng',
      units: 3,
      source: 'warehouse',
      warehouseItemId: 'si_ayam_beku',
      warehouseItemQty: 3,
    );

    final item = db.stockItems.firstWhere((s) => s.id == 'si_ayam_beku');
    expect(item.currentStock, 7); // 10 - 3

    final pool = db.stockPools.firstWhere((p) => p.id == 'p_ayam_goreng');
    expect(pool.qty, 24); // 3 ekor x 8

    expect(db.expenses, isEmpty, reason: 'Ambil dari gudang tidak boleh catat expense baru');
  });

  test('Fix #5: recordStockMovement out mencatat alasan di notes & log', () async {
    final db = LocalDbService.instance;
    const item = StockItemModel(
      id: 'si_minyak',
      name: 'Minyak Goreng',
      category: 'Bahan Baku',
      unit: 'liter',
      minStock: 2,
      currentStock: 10,
      pricePerUnit: 15000,
      createdAt: '2026-01-01',
    );
    await db.saveStockItem(item);

    await db.recordStockMovement(
      item: item,
      type: 'out',
      qty: 2,
      notes: 'Kadaluarsa — botol bocor',
      createdBy: 'Owner',
    );

    final history = db.stockHistory.first;
    expect(history.notes, contains('Kadaluarsa'));

    final logs = db.activityLogs;
    expect(logs.any((l) => l.detail.contains('Kadaluarsa')), isTrue);
  });

  test('Fix #6: Validasi aggregate stok menolak multi-item yang melampaui sisa pool', () async {
    final db = LocalDbService.instance;
    final cashier = db.users.first;

    // Pool Ayam hanya sisa 4 porsi
    await db.saveStockPool(const StockPoolModel(
      id: 'p_ayam_demo',
      name: 'Ayam',
      qty: 4,
    ));

    // Dua menu terpisah yang berbagi pool "Ayam"
    await db.saveMenu(const MenuItemModel(
      id: 'm_geprek',
      name: 'Ayam Geprek',
      price: 15000,
      category: 'Makanan',
      stockMode: StockMode.pool,
      stockPoolId: 'p_ayam_demo',
      createdAt: '2026-01-01',
    ));
    await db.saveMenu(const MenuItemModel(
      id: 'm_bakar',
      name: 'Ayam Bakar',
      price: 17000,
      category: 'Makanan',
      stockMode: StockMode.pool,
      stockPoolId: 'p_ayam_demo',
      createdAt: '2026-01-01',
    ));

    // Cart berisi 2 Geprek + 3 Bakar = 5 porsi (melebihi pool yang cuma 4)
    // Walaupun masing-masing 2 <= 4 dan 3 <= 4, aggregate 5 > 4 harus DITOLAK
    expect(
      () => db.saveTransaction(
        cashier: cashier,
        cart: const [
          OrderItemModel(menuId: 'm_geprek', name: 'Ayam Geprek', price: 15000, qty: 2),
          OrderItemModel(menuId: 'm_bakar', name: 'Ayam Bakar', price: 17000, qty: 3),
        ],
        total: 81000,
        cashReceived: 100000,
        paymentMethod: 'Tunai',
        takeaway: false,
      ),
      throwsA(isA<InsufficientStock>()),
    );

    // Pastikan stok pool Ayam tidak terpotong sama sekali
    final pool = db.stockPools.firstWhere((p) => p.id == 'p_ayam_demo');
    expect(pool.qty, 4);
    expect(db.transactions, isEmpty);
  });

  test('Fix #7: Atomisitas saveTransaction staging memori tanpa disk I/O parsial dan tanpa file snapshot/bak tertinggal', () async {
    final db = LocalDbService.instance;
    final cashier = db.users.first;

    await db.saveStockItem(const StockItemModel(
      id: 'si_es_batu',
      name: 'Es Batu',
      category: 'Bahan',
      unit: 'kantong',
      minStock: 2,
      currentStock: 10,
      pricePerUnit: 2000,
      createdAt: '2026-01-01',
    ));

    await db.saveMenu(const MenuItemModel(
      id: 'm_es',
      name: 'Es Segar',
      price: 5000,
      category: 'Minuman',
      stockMode: StockMode.direct,
      stockItemId: 'si_es_batu',
      createdAt: '2026-01-01',
    ));

    // Menu kedua: fixture legacy (stok menempel di menu) dengan stok 5,
    // sengaja dibuat saat schema legacy agar lolos validasi universal.
    await MigrationService.instance.setSchemaVersion(DbSchemaVersion.legacy);
    await db.saveMenu(const MenuItemModel(
      id: 'm_legacy',
      name: 'Menu Legacy',
      price: 1000,
      category: 'Makanan',
      stockMode: StockMode.direct,
      stock: 5,
      createdAt: '2026-01-01',
    ));
    await MigrationService.instance.setSchemaVersion(DbSchemaVersion.universal);

    // Item pertama valid (mutasi ter-staging), item kedua gagal di tengah loop
    // karena stok legacy 5 < qty 10. Exception harus terjadi SETELAH item
    // pertama terpotong di memori — rollback harus mengembalikan semuanya.
    expect(
      () => db.saveTransaction(
        cashier: cashier,
        cart: const [
          OrderItemModel(menuId: 'm_es', name: 'Es Segar', price: 5000, qty: 2),
          OrderItemModel(menuId: 'm_legacy', name: 'Menu Legacy', price: 1000, qty: 10),
        ],
        total: 21000,
        cashReceived: 30000,
        paymentMethod: 'Tunai',
        takeaway: false,
      ),
      throwsA(isA<InsufficientStock>()),
    );

    // Es batu harus tetap 10 (tidak terpotong 2)
    final item = db.stockItems.firstWhere((s) => s.id == 'si_es_batu');
    expect(item.currentStock, 10);
    expect(db.transactions, isEmpty);

    // Pastikan tidak ada file snapshot/bak tertinggal di direktori penyimpanan
    final files = tempDir.listSync().map((f) => f.path).toList();
    expect(files.any((p) => p.endsWith('.bak') || p.endsWith('.snapshot') || p.endsWith('.tmp')), isFalse);
  });

  test('Fix #8: reconcilePool susut otomatis mencatat ExpenseModel kategori Susut', () async {
    final db = LocalDbService.instance;

    await db.saveStockItem(const StockItemModel(
      id: 'si_bebek_mentah',
      name: 'Bebek Mentah',
      category: 'Bahan',
      unit: 'ekor',
      minStock: 1,
      currentStock: 5,
      pricePerUnit: 40000,
      createdAt: '2026-01-01',
    ));

    // Pool bebek terhubung ke si_bebek_mentah (1 ekor = 4 potong, Rp 10.000 / potong)
    await db.saveStockPool(const StockPoolModel(
      id: 'p_bebek_dapur',
      name: 'Bebek',
      qty: 12,
      unit: 'ekor',
      perUnit: 4,
      linkedItemId: 'si_bebek_mentah',
    ));

    // Catatan sistem 12, hitung fisik sisa 10 (hilang 2 porsi)
    final diff = await db.reconcilePool(
      poolId: 'p_bebek_dapur',
      actualPortions: 10,
    );

    expect(diff, -2);
    final pool = db.stockPools.firstWhere((p) => p.id == 'p_bebek_dapur');
    expect(pool.qty, 10);

    // 2 porsi x Rp 10.000 = Rp 20.000 susut
    final susutExpense = db.expenses.firstWhere((e) => e.category == 'Susut');
    expect(susutExpense.amount, 20000);
    expect(susutExpense.description, contains('2 porsi hilang/rusak'));
  });

  test('Fix #8: recordStockMovement out susut otomatis mencatat ExpenseModel kategori Susut', () async {
    final db = LocalDbService.instance;
    const item = StockItemModel(
      id: 'si_telur',
      name: 'Telur Ayam',
      category: 'Bahan',
      unit: 'butir',
      minStock: 5,
      currentStock: 20,
      pricePerUnit: 2500,
      createdAt: '2026-01-01',
    );
    await db.saveStockItem(item);

    // 4 butir pecah/rusak
    await db.recordStockMovement(
      item: item,
      type: 'out',
      qty: 4,
      notes: 'Susut / Rusak — pecah di rak',
      createdBy: 'Kasir',
    );

    final itemAfter = db.stockItems.firstWhere((s) => s.id == 'si_telur');
    expect(itemAfter.currentStock, 16);

    // 4 butir x Rp 2.500 = Rp 10.000 kerugian susut
    final expense = db.expenses.firstWhere((e) => e.category == 'Susut');
    expect(expense.amount, 10000);
    expect(expense.description, contains('Susut Telur Ayam'));
  });

  test('Fix #5: reason terstruktur (tanpa kata susut di notes) tetap memicu expense Susut', () async {
    final db = LocalDbService.instance;
    const item = StockItemModel(
      id: 'si_kecap',
      name: 'Kecap Manis',
      category: 'Bahan',
      unit: 'botol',
      minStock: 2,
      currentStock: 10,
      pricePerUnit: 12000,
      createdAt: '2026-01-01',
    );
    await db.saveStockItem(item);

    // notes netral; hanya field reason yang menandai kerugian
    await db.recordStockMovement(
      item: item,
      type: 'out',
      qty: 1,
      notes: 'botol pecah di gudang',
      reason: 'Kadaluarsa',
      createdBy: 'Kasir',
    );

    final history = db.stockHistory.first;
    expect(history.reason, 'Kadaluarsa');

    final expense = db.expenses.firstWhere((e) => e.category == 'Susut');
    expect(expense.amount, 12000);
  });
}
