import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:dfresto_mobile/models/models.dart';
import 'package:dfresto_mobile/services/business_preset_service.dart';
import 'package:dfresto_mobile/services/local_db_service.dart';
import 'package:dfresto_mobile/services/migration_service.dart';
import 'package:dfresto_mobile/services/security_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('dfresto_preset_test_');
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

  test('T8: Setelah template Warung Ayam, tiap menu ayam punya stockPoolId YANG SAMA, dan menu.stock == null', () async {
    final service = BusinessPresetService.instance;
    final db = LocalDbService.instance;

    await service.applyMenuTemplate(MenuTemplate.warungAyam);

    expect(db.stockPools.length, 1);
    final pool = db.stockPools.first;
    expect(pool.name, 'Ayam');
    expect(pool.qty, 40);

    expect(db.menus.length, 3);
    for (final m in db.menus) {
      expect(m.stockMode, StockMode.pool);
      expect(m.stockPoolId, pool.id, reason: 'Harus menunjuk ke pool Ayam yang sama');
      expect(m.stock, isNull, reason: 'menu.stock harus null');
    }
  });

  test('T9: Setelah template Warung Nasi, menu "Es Teh" punya stockItemId valid, StockItem punya currentStock == 50, menu.stock == null', () async {
    final service = BusinessPresetService.instance;
    final db = LocalDbService.instance;

    await service.applyMenuTemplate(MenuTemplate.warungNasi);

    final estehMenu = db.menus.firstWhere((m) => m.name == 'Es Teh');
    expect(estehMenu.stockMode, StockMode.direct);
    expect(estehMenu.stockItemId, isNotNull);
    expect(estehMenu.stock, isNull);

    final estehItem = db.stockItems.firstWhere((s) => s.id == estehMenu.stockItemId);
    expect(estehItem.name, 'Es Teh');
    expect(estehItem.currentStock, 50);

    final nasiGoreng = db.menus.firstWhere((m) => m.name == 'Nasi Goreng Spesial');
    expect(nasiGoreng.stockMode, StockMode.none);
    expect(nasiGoreng.stock, isNull);
  });

  test('T10: Setelah template CAMPURAN, tiap produk retail punya stockItemId yang menunjuk StockItem SAMA NAMA, menu.stock == null', () async {
    final service = BusinessPresetService.instance;
    final db = LocalDbService.instance;

    await service.seedCampuranRetail();

    expect(db.menus.length, 3);
    expect(db.stockItems.length, 3);

    for (final menu in db.menus) {
      expect(menu.stockMode, StockMode.direct);
      expect(menu.stockItemId, isNotNull);
      expect(menu.stock, isNull);

      final stockItem = db.stockItems.firstWhere((s) => s.id == menu.stockItemId);
      expect(stockItem.name, menu.name, reason: 'Nama StockItem dan Menu harus sama persis');
    }
  });

  test('T11: applyBusinessType(campuran) TANPA applyMenuTemplate -> TIDAK ADA produk retail contoh (murni ganti label)', () async {
    final service = BusinessPresetService.instance;
    final db = LocalDbService.instance;

    await service.applyBusinessType(BusinessType.campuran);

    expect(service.getBusinessType(), BusinessType.campuran);
    expect(service.hasChosenBusinessType(), isTrue);
    expect(db.menus, isEmpty, reason: 'Tidak boleh ada menu yang diseed');
    expect(db.stockItems, isEmpty, reason: 'Tidak boleh ada stock item yang diseed');
    expect(service.getLabels().productLabel, 'Produk & Menu');
  });

  test('T12: applyBusinessType(fnb) -> TIDAK ADA seed apa pun', () async {
    final service = BusinessPresetService.instance;
    final db = LocalDbService.instance;

    await service.applyBusinessType(BusinessType.fnb);

    expect(service.getBusinessType(), BusinessType.fnb);
    expect(service.hasChosenBusinessType(), isTrue);
    expect(db.menus, isEmpty, reason: 'Tidak boleh ada menu yang diseed');
    expect(db.stockItems, isEmpty, reason: 'Tidak boleh ada stock item yang diseed');
    expect(service.getLabels().productLabel, 'Menu');
  });

  test('T13: FNB + template Warung Ayam -> tidak ada produk retail yang ter-seed', () async {
    final service = BusinessPresetService.instance;
    final db = LocalDbService.instance;

    await service.applyBusinessType(BusinessType.fnb);
    await service.applyMenuTemplate(MenuTemplate.warungAyam);

    final retail = db.menus.where((m) => m.category == 'Retail').toList();
    expect(retail, isEmpty, reason: 'FNB tidak boleh seed retail');

    final retailStock = db.stockItems.where((s) => s.category == 'Retail').toList();
    expect(retailStock, isEmpty, reason: 'FNB tidak boleh ada stockItem retail');
  });

  test('T13b: Campuran uncheck retail -> retail tidak ikut ter-seed', () async {
    final service = BusinessPresetService.instance;
    final db = LocalDbService.instance;

    await service.applyBusinessType(BusinessType.campuran);
    await service.applyMenuTemplate(MenuTemplate.warungAyam, includeCampuranRetail: false);

    final retail = db.menus.where((m) => m.category == 'Retail').toList();
    expect(retail, isEmpty);
    expect(db.stockItems.where((s) => s.category == 'Retail'), isEmpty);
  });

  test('BusinessPreset: of(fnb) dan of(campuran) mengembalikan preset yang benar', () {
    final fnbPreset = BusinessPreset.of(BusinessType.fnb);
    expect(fnbPreset.type, BusinessType.fnb);
    expect(fnbPreset.defaultStockMode, StockMode.direct);
    expect(fnbPreset.showRetailTab, isFalse);
    expect(fnbPreset.defaultCategories, contains('Makanan'));

    final campuranPreset = BusinessPreset.of(BusinessType.campuran);
    expect(campuranPreset.type, BusinessType.campuran);
    expect(campuranPreset.defaultStockMode, StockMode.direct);
    expect(campuranPreset.showRetailTab, isTrue);
    expect(campuranPreset.defaultCategories, contains('Retail'));

    // Null fallback ke fnb
    final nullFallback = BusinessPreset.of(null);
    expect(nullFallback.type, BusinessType.fnb);
  });

  test('Idempotensi: applyMenuTemplate dipanggil 2x tidak menduplikasi data', () async {
    final service = BusinessPresetService.instance;
    final db = LocalDbService.instance;

    await service.applyMenuTemplate(MenuTemplate.warungAyam, includeCampuranRetail: true);
    final menuCount1 = db.menus.length;
    final poolCount1 = db.stockPools.length;
    final itemCount1 = db.stockItems.length;

    await service.applyMenuTemplate(MenuTemplate.warungAyam, includeCampuranRetail: true);
    expect(db.menus.length, menuCount1);
    expect(db.stockPools.length, poolCount1);
    expect(db.stockItems.length, itemCount1);
  });
}
