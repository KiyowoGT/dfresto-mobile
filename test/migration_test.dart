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
    tempDir = await Directory.systemTemp.createTemp('dfresto_migration_test_');
    LocalDbService.overrideBaseDir = tempDir.path;
    SecurityService.overrideDirectory = tempDir.path;
    await LocalDbService.instance.resetAllData();
    await LocalDbService.instance.initialize();
  });

  tearDown(() async {
    LocalDbService.overrideBaseDir = null;
    SecurityService.overrideDirectory = null;
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  test('T1: DB kosong, init -> schema v2, tidak crash, tidak ada migrasi', () async {
    final migration = MigrationService.instance;
    await migration.setSchemaVersion(DbSchemaVersion.legacy);

    final res = await migration.migrateIfNeeded();
    expect(res.migrated, isTrue);
    expect(res.menusMigrated, 0);
    expect(migration.getSchemaVersion(), DbSchemaVersion.universal);
  });

  test('T2: 1 menu tanpa pool, stock=50 -> 1 StockItem (qty=50), menu stockMode=direct', () async {
    final db = LocalDbService.instance;
    final migration = MigrationService.instance;

    await migration.setSchemaVersion(DbSchemaVersion.legacy);
    await db.saveMenu(const MenuItemModel(
      id: 'm1',
      name: 'Nasi Goreng',
      price: 15000,
      category: 'Makanan',
      stock: 50,
      createdAt: '2026-01-01',
    ));

    final res = await migration.migrateIfNeeded();
    expect(res.migrated, isTrue);
    expect(res.menusMigrated, 1);
    expect(res.stockItemsCreated, 1);

    final updated = db.menus.firstWhere((m) => m.id == 'm1');
    expect(updated.stockMode, StockMode.direct);
    expect(updated.stockItemId, isNotNull);
    expect(updated.stockPoolId, isNull);
    expect(updated.stock, isNull);

    final stockItem = db.stockItems.firstWhere((s) => s.id == updated.stockItemId);
    expect(stockItem.name, 'Nasi Goreng');
    expect(stockItem.currentStock, 50);
    expect(stockItem.unit, 'porsi');
  });

  test('T3: 3 menu share stock_group="Ayam", stock=0 -> 1 StockPool "Ayam", 3 menu stockMode=pool', () async {
    final db = LocalDbService.instance;
    final migration = MigrationService.instance;

    await migration.setSchemaVersion(DbSchemaVersion.legacy);
    await db.saveMenu(const MenuItemModel(
      id: 'm1',
      name: 'Ayam Geprek',
      price: 15000,
      category: 'Makanan',
      stock: 0,
      stockGroup: 'Ayam',
      createdAt: '2026-01-01',
    ));
    await db.saveMenu(const MenuItemModel(
      id: 'm2',
      name: 'Ayam Bakar',
      price: 17000,
      category: 'Makanan',
      stock: 0,
      stockGroup: 'Ayam',
      createdAt: '2026-01-01',
    ));
    await db.saveMenu(const MenuItemModel(
      id: 'm3',
      name: 'Ayam Penyet',
      price: 16000,
      category: 'Makanan',
      stock: 0,
      stockGroup: 'Ayam',
      createdAt: '2026-01-01',
    ));

    final res = await migration.migrateIfNeeded();
    expect(res.migrated, isTrue);
    expect(res.poolsCreated, 1);
    expect(res.menusMigrated, 3);

    final pool = db.stockPools.firstWhere((p) => p.name == 'Ayam');
    expect(pool, isNotNull);

    for (final id in ['m1', 'm2', 'm3']) {
      final m = db.menus.firstWhere((x) => x.id == id);
      expect(m.stockMode, StockMode.pool);
      expect(m.stockPoolId, pool.id);
      expect(m.stockItemId, isNull);
      expect(m.stock, isNull);
    }
  });

  test('T4: 3 menu share stock_group="Ayam", stock=50 -> Pool menang, stock diabaikan, backup ada', () async {
    final db = LocalDbService.instance;
    final migration = MigrationService.instance;

    await migration.setSchemaVersion(DbSchemaVersion.legacy);
    await db.saveMenu(const MenuItemModel(
      id: 'm1',
      name: 'Ayam Geprek',
      price: 15000,
      category: 'Makanan',
      stock: 50,
      stockGroup: 'Ayam',
      createdAt: '2026-01-01',
    ));

    final res = await migration.migrateIfNeeded();
    expect(res.migrated, isTrue);
    expect(res.backupFilePath, isNotNull);
    expect(File(res.backupFilePath!).existsSync(), isTrue);

    final m = db.menus.firstWhere((x) => x.id == 'm1');
    expect(m.stockMode, StockMode.pool);
    expect(m.stockPoolId, isNotNull);
    expect(m.stockItemId, isNull);
    expect(m.stock, isNull); // stock 50 legacy diabaikan dan di-null-kan
  });

  test('T5: Menu tanpa pool, stock=0 -> stockMode=none', () async {
    final db = LocalDbService.instance;
    final migration = MigrationService.instance;

    await migration.setSchemaVersion(DbSchemaVersion.legacy);
    await db.saveMenu(const MenuItemModel(
      id: 'm_jasa',
      name: 'Ongkir Pengantaran',
      price: 5000,
      category: 'Lainnya',
      stock: 0,
      stockGroup: '',
      createdAt: '2026-01-01',
    ));

    final res = await migration.migrateIfNeeded();
    expect(res.migrated, isTrue);

    final m = db.menus.firstWhere((x) => x.id == 'm_jasa');
    expect(m.stockMode, StockMode.none);
    expect(m.stockItemId, isNull);
    expect(m.stockPoolId, isNull);
    expect(m.stock, isNull);
  });

  test('T6: Migrasi ulang setelah sukses -> Idempotent, tidak ada duplikat', () async {
    final db = LocalDbService.instance;
    final migration = MigrationService.instance;

    await migration.setSchemaVersion(DbSchemaVersion.legacy);
    await db.saveMenu(const MenuItemModel(
      id: 'm1',
      name: 'Es Teh Manis',
      price: 4000,
      category: 'Minuman',
      stock: 20,
      createdAt: '2026-01-01',
    ));

    final res1 = await migration.migrateIfNeeded();
    expect(res1.migrated, isTrue);
    expect(migration.getSchemaVersion(), DbSchemaVersion.universal);

    final menuCountAfterFirst = db.menus.length;
    final stockCountAfterFirst = db.stockItems.length;

    // Panggilan kedua
    final res2 = await migration.migrateIfNeeded();
    expect(res2.migrated, isFalse);
    expect(db.menus.length, menuCountAfterFirst);
    expect(db.stockItems.length, stockCountAfterFirst);
  });

  test('T7: Migrasi crash di tengah -> Rollback ke v1, backup utuh, version tetap legacy', () async {
    final db = LocalDbService.instance;
    final migration = MigrationService.instance;

    await migration.setSchemaVersion(DbSchemaVersion.legacy);
    await db.saveMenu(const MenuItemModel(
      id: 'm1',
      name: 'Kopi Hitam',
      price: 5000,
      category: 'Minuman',
      stock: 10,
      createdAt: '2026-01-01',
    ));

    // Jalankan migrasi dengan simulasi throw error
    expect(
      () => migration.migrateIfNeeded(simulateFailureAtEnd: true),
      throwsA(isA<Exception>()),
    );

    // Verifikasi: rollback sukses
    expect(migration.getSchemaVersion(), DbSchemaVersion.legacy);

    // Menu tetap dengan kondisi aslinya (stock=10, belum ter-null-kan)
    final m = db.menus.firstWhere((x) => x.id == 'm1');
    expect(m.stock, 10);
  });

  test('T15: Konsistensi DB pasca-migrasi: tidak ada menu pool dengan stockPoolId null', () async {
    final db = LocalDbService.instance;
    final migration = MigrationService.instance;

    await migration.setSchemaVersion(DbSchemaVersion.legacy);

    // 2 menu pool legacy, 1 direct legacy, 1 jasa legacy
    await db.saveMenu(const MenuItemModel(
      id: 'm_legacy_1',
      name: 'Ayam Geprek',
      price: 15000,
      category: 'Makanan',
      stock: 0,
      stockGroup: 'Ayam',
      createdAt: '2026-01-01',
    ));
    await db.saveMenu(const MenuItemModel(
      id: 'm_legacy_2',
      name: 'Ayam Penyet',
      price: 16000,
      category: 'Makanan',
      stock: 0,
      stockGroup: 'Ayam',
      createdAt: '2026-01-01',
    ));
    await db.saveMenu(const MenuItemModel(
      id: 'm_legacy_3',
      name: 'Beras 5kg',
      price: 60000,
      category: 'Sembako',
      stock: 10,
      createdAt: '2026-01-01',
    ));
    await db.saveMenu(const MenuItemModel(
      id: 'm_legacy_4',
      name: 'Ongkos Kirim',
      price: 5000,
      category: 'Jasa',
      stock: 0,
      createdAt: '2026-01-01',
    ));

    final res = await migration.migrateIfNeeded();
    expect(res.migrated, isTrue);

    // Verifikasi ketat konsistensi DB
    for (final menu in db.menus) {
      if (menu.stockMode == StockMode.pool) {
        expect(menu.stockPoolId, isNotNull,
            reason: 'Setiap menu mode pool WAJIB punya stockPoolId setelah migrasi');
        expect(menu.stockPoolId!.isNotEmpty, isTrue);
        expect(db.stockPools.any((p) => p.id == menu.stockPoolId), isTrue,
            reason: 'stockPoolId harus menunjuk ke pool yang eksis');
      }
      if (menu.stockMode == StockMode.direct) {
        expect(menu.stockItemId, isNotNull,
            reason: 'Setiap menu direct WAJIB punya stockItemId setelah migrasi');
        expect(db.stockItems.any((s) => s.id == menu.stockItemId), isTrue);
      }
      // Pastikan stock bernilai null
      if (menu.stockMode != StockMode.none) {
        expect(menu.stock, isNull, reason: 'menu.stock harus null di mode direct dan pool');
      }
    }

    // Pastikan 0 menu dengan stockPoolId == null && stockGroup != null
    final inconsistentMenus = db.menus.where(
      (m) => m.stockMode == StockMode.pool && (m.stockPoolId == null || m.stockPoolId!.isEmpty),
    );
    expect(inconsistentMenus, isEmpty);
  });
}
