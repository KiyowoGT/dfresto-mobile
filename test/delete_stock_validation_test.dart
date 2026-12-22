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
    tempDir = await Directory.systemTemp.createTemp('dfresto_del_val_test_');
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

  test('T15: Delete StockItem & StockPool yang direferensikan menu -> Throw error', () async {
    final db = LocalDbService.instance;

    // 1. Uji StockItem yang direferensikan menu direct
    const stockItem = StockItemModel(
      id: 'si_mie',
      name: 'Mie Instan',
      category: 'Bahan',
      unit: 'bungkus',
      minStock: 5,
      currentStock: 20,
      pricePerUnit: 3000,
      createdAt: '2026-01-01',
    );
    await db.saveStockItem(stockItem);

    await db.saveMenu(const MenuItemModel(
      id: 'm_mie',
      name: 'Indomie Rebus',
      price: 8000,
      category: 'Makanan',
      stockMode: StockMode.direct,
      stockItemId: 'si_mie',
      createdAt: '2026-01-01',
    ));

    // Coba hapus stockItem saat menu masih ada
    expect(
      () => db.deleteStockItem('si_mie'),
      throwsA(isA<FormatException>()),
    );

    // 2. Uji StockPool yang direferensikan menu pool
    const pool = StockPoolModel(
      id: 'p_ikan',
      name: 'Ikan Nila',
      qty: 15,
    );
    await db.saveStockPool(pool);

    await db.saveMenu(const MenuItemModel(
      id: 'm_ikan',
      name: 'Ikan Nila Bakar',
      price: 25000,
      category: 'Makanan',
      stockMode: StockMode.pool,
      stockPoolId: 'p_ikan',
      createdAt: '2026-01-01',
    ));

    // Hapus pool saat masih dipakai menu: menu otomatis dilepas ke mode
    // tanpa stok (bukan error), lalu pool benar-benar terhapus.
    await db.deleteStockPool('p_ikan');
    expect(db.stockPools.any((p) => p.id == 'p_ikan'), isFalse);
    final detached = db.menus.firstWhere((m) => m.id == 'm_ikan');
    expect(detached.stockMode, StockMode.none);
    expect(detached.stockPoolId, isNull);
  });
}
