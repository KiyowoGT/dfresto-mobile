import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dfresto_mobile/models/models.dart';
import 'package:dfresto_mobile/screens/inventory_screen.dart';
import 'package:dfresto_mobile/services/auth_service.dart';
import 'package:dfresto_mobile/services/local_db_service.dart';
import 'package:dfresto_mobile/services/migration_service.dart';
import 'package:dfresto_mobile/services/security_service.dart';
import 'package:dfresto_mobile/theme/app_theme.dart';

/// T19–T24: mode NONE bebas stok, total beli otomatis & read-only,
/// ambil gudang tidak menghasilkan pengeluaran uang.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('dfresto_fix3_test_');
    LocalDbService.overrideBaseDir = tempDir.path;
    SecurityService.overrideDirectory = tempDir.path;
    await LocalDbService.instance.resetAllData();
    await LocalDbService.instance.initialize();
    await MigrationService.instance.setSchemaVersion(DbSchemaVersion.universal);
    AuthService.instance.login(LocalDbService.instance.users
        .firstWhere((u) => u.id == 'user-owner-default'));
  });

  tearDown(() async {
    AuthService.instance.logout();
    LocalDbService.overrideBaseDir = null;
    SecurityService.overrideDirectory = null;
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });

  Future<void> seedPool({int qty = 10}) async {
    await LocalDbService.instance.saveStockPool(StockPoolModel(
      id: 'p_ayam',
      name: 'Ayam',
      qty: qty,
      unit: 'ekor',
      perUnit: 8,
    ));
  }

  Future<void> seedNoneMenu(String id, String name) async {
    await LocalDbService.instance.saveMenu(MenuItemModel(
      id: id,
      name: name,
      price: 5000,
      category: 'Minuman',
      stockMode: StockMode.none,
      createdAt: '2026-01-01',
    ));
  }

  AppUser cashier() => LocalDbService.instance.users.first;

  test('T19: menu mode NONE disimpan dengan stock null', () async {
    await seedNoneMenu('m_esteh', 'Es Teh');

    final menu = LocalDbService.instance.menus.firstWhere((m) => m.id == 'm_esteh');
    expect(menu.stockMode, StockMode.none);
    expect(menu.stock, isNull);
    expect(menu.stockItemId, isNull);
    expect(menu.stockPoolId, isNull);
  });

  test('T20: cart 5 Es Teh (NONE) saja lolos checkout', () async {
    final db = LocalDbService.instance;
    await seedNoneMenu('m_esteh', 'Es Teh');

    final tx = await db.saveTransaction(
      cashier: cashier(),
      cart: const [
        OrderItemModel(menuId: 'm_esteh', name: 'Es Teh', price: 5000, qty: 5),
      ],
      total: 25000,
      cashReceived: 25000,
      paymentMethod: 'Tunai',
      takeaway: false,
    );

    expect(tx.invoice, isNotEmpty);
    expect(db.stockItems, isEmpty);
    expect(db.stockPools, isEmpty);
  });

  test('T21: NONE + POOL lolos, hanya pool yang terpotong', () async {
    final db = LocalDbService.instance;
    await seedPool();
    await db.saveMenu(const MenuItemModel(
      id: 'm_dada',
      name: 'Dada',
      price: 15000,
      category: 'Makanan',
      stockMode: StockMode.pool,
      stockPoolId: 'p_ayam',
      createdAt: '2026-01-01',
    ));
    await seedNoneMenu('m_esteh', 'Es Teh');

    await db.saveTransaction(
      cashier: cashier(),
      cart: const [
        OrderItemModel(menuId: 'm_esteh', name: 'Es Teh', price: 5000, qty: 2),
        OrderItemModel(menuId: 'm_dada', name: 'Dada', price: 15000, qty: 3),
      ],
      total: 55000,
      cashReceived: 55000,
      paymentMethod: 'Tunai',
      takeaway: false,
    );

    expect(db.stockPools.firstWhere((p) => p.id == 'p_ayam').qty, 7);
  });

  testWidgets('T22: Total di form beli = qty x harga, read-only', (tester) async {
    final db = LocalDbService.instance;
    await tester.runAsync(() async {
      await db.saveStockItem(const StockItemModel(
        id: 'si_ayam',
        name: 'Ayam Beku',
        category: 'Bahan Baku',
        unit: 'ekor',
        minStock: 2,
        currentStock: 10,
        pricePerUnit: 35000,
        createdAt: '2026-01-01',
      ));

      await tester.pumpWidget(const MaterialApp(
        home: Scaffold(body: InventoryScreen(initialTab: 'stok')),
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      await tester.tap(find.text('Ayam Beku'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      await tester.enterText(find.widgetWithText(TextField, 'Jumlah'), '2');
      await tester.enterText(
          find.widgetWithText(TextField, 'Harga Satuan (Rp)'), '35000');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    });

    // Total terhitung otomatis: 2 x 35.000 = 70.000
    expect(find.text(AppFormat.rupiah(70000)), findsOneWidget);

    // Total berupa InputDecorator (bukan TextField) -> tidak bisa diketik
    final totalDecorator = find.ancestor(
      of: find.text(AppFormat.rupiah(70000)),
      matching: find.byType(InputDecorator),
    );
    expect(totalDecorator, findsOneWidget);
    expect(find.ancestor(of: totalDecorator, matching: find.byType(TextField)),
        findsNothing);
  });

  test('T23: ambil gudang 2 ekor -> gudang -2, pool +16, tanpa expense',
      () async {
    final db = LocalDbService.instance;
    await db.saveStockItem(const StockItemModel(
      id: 'si_ayam',
      name: 'Ayam Beku',
      category: 'Bahan Baku',
      unit: 'ekor',
      minStock: 2,
      currentStock: 10,
      pricePerUnit: 35000,
      createdAt: '2026-01-01',
    ));
    await seedPool(qty: 0);
    final expensesBefore = db.expenses.length;

    await db.addPoolStock(
      poolId: 'p_ayam',
      units: 2,
      source: 'warehouse',
      warehouseItemId: 'si_ayam',
      warehouseItemQty: 2,
      actor: cashier(),
    );

    expect(db.stockItems.firstWhere((s) => s.id == 'si_ayam').currentStock, 8);
    expect(db.stockPools.firstWhere((p) => p.id == 'p_ayam').qty, 16);
    expect(db.expenses.length, expensesBefore);
    expect(db.stockHistory.any((h) => h.notes.contains('Konversi ke porsi')),
        isTrue);
  });

  test('T24: menu NONE lama dengan stock 0 dinormalkan jadi null', () async {
    final db = LocalDbService.instance;
    await seedNoneMenu('m_lama', 'Nasi Putih');
    final idx = db.menus.indexWhere((m) => m.id == 'm_lama');
    await db.saveMenu(db.menus[idx].copyWith(stock: 0));
    expect(db.menus.firstWhere((m) => m.id == 'm_lama').stock, 0);

    await db.initialize();

    expect(db.menus.firstWhere((m) => m.id == 'm_lama').stock, isNull);
  });
}
