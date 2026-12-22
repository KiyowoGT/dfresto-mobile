import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:dfresto_mobile/models/models.dart';
import 'package:dfresto_mobile/services/local_db_service.dart';
import 'package:dfresto_mobile/services/security_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('dfresto_pool_test_');
    LocalDbService.overrideBaseDir = dir.path;
    SecurityService.overrideDirectory = dir.path;
    await LocalDbService.instance.resetAllData();
    await LocalDbService.instance.initialize();
  });

  tearDown(() {
    LocalDbService.overrideBaseDir = null;
    SecurityService.overrideDirectory = null;
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  test('menu bergrup pakai stok pool bersama', () async {
    final db = LocalDbService.instance;
    await db.saveStockPool(
        const StockPoolModel(id: 'p1', name: 'Ayam', qty: 50));
    await db.saveMenu(const MenuItemModel(
      id: 'm1',
      name: 'Ayam + Nasi',
      price: 20000,
      category: 'Makanan',
      stockMode: StockMode.pool,
      stockPoolId: 'p1',
      createdAt: '2026-01-01',
    ));
    final saved = db.menus.firstWhere((m) => m.id == 'm1');
    expect(db.effectiveStockOf(saved), 50);
  });

  test('menu direct pakai stok inventaris sendiri', () async {
    final db = LocalDbService.instance;
    await db.saveStockItem(const StockItemModel(
      id: 'si_esteh',
      name: 'Es Teh',
      category: 'Minuman',
      unit: 'cup',
      minStock: 2,
      currentStock: 12,
      pricePerUnit: 2000,
      createdAt: '2026-01-01',
    ));
    await db.saveMenu(const MenuItemModel(
      id: 'm2',
      name: 'Es Teh',
      price: 5000,
      category: 'Minuman',
      stockMode: StockMode.direct,
      stockItemId: 'si_esteh',
      createdAt: '2026-01-01',
    ));
    expect(db.effectiveStockOf(db.menus.firstWhere((x) => x.id == 'm2')), 12);
  });
}
