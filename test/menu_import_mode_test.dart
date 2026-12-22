import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:dfresto_mobile/models/models.dart';
import 'package:dfresto_mobile/screens/inventory_screen.dart';
import 'package:dfresto_mobile/services/auth_service.dart';
import 'package:dfresto_mobile/services/excel_import_service.dart';
import 'package:dfresto_mobile/services/local_db_service.dart';
import 'package:dfresto_mobile/services/migration_service.dart';
import 'package:dfresto_mobile/services/security_service.dart';

/// Import menu dari template: mode stok harus menghasilkan entitas nyata,
/// bukan sekadar angka stok lama.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('dfresto_import_test_');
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

  test('template menu menghasilkan menu dengan mode dan entitas nyata', () async {
    final db = LocalDbService.instance;
    final rows = ExcelImportService.parseMenuItems(
      ExcelImportService.parseSpreadsheetBytes(
        ExcelImportService.generateMenuTemplateCsv(),
        'template_menu.csv',
      ),
    );

    for (final m in rows.successItems) {
      await InventoryScreen.persistImportedMenu(m, db.users.first);
    }

    final menus = db.menus;
    expect(menus.length, 4);

    final dada = menus.firstWhere((m) => m.name == 'Dada Ayam Goreng');
    expect(dada.stockMode, StockMode.pool);
    expect(dada.stock, isNull);
    expect(dada.stockPoolId, isNotNull);
    expect(
        db.stockPools.firstWhere((p) => p.id == dada.stockPoolId).name, 'Ayam');

    final nasi = menus.firstWhere((m) => m.name == 'Nasi Putih');
    expect(nasi.stockMode, StockMode.none);
    expect(nasi.stock, isNull);
    expect(nasi.stockItemId, isNull);
    expect(nasi.stockPoolId, isNull);

    final kotak = menus.firstWhere((m) => m.name == 'Kotak Bungkus');
    expect(kotak.stockMode, StockMode.direct);
    expect(kotak.stock, isNull, reason: 'stok pindah ke StockItem');
    expect(db.stockItems.firstWhere((s) => s.id == kotak.stockItemId).currentStock,
        100);

    // Menu tanpa stok harus lolos checkout
    await db.saveTransaction(
      cashier: db.users.first,
      cart: const [
        OrderItemModel(menuId: 'x', name: 'Nasi Putih', price: 4000, qty: 3),
      ],
      total: 12000,
      cashReceived: 12000,
      paymentMethod: 'Tunai',
      takeaway: false,
    );
  });

  test('dua baris dengan grup sama memakai satu pool', () async {
    final db = LocalDbService.instance;
    for (final name in ['Dada', 'Paha']) {
      await InventoryScreen.persistImportedMenu(
        MenuItemModel(
          id: '',
          name: name,
          price: 15000,
          category: 'Makanan',
          stockMode: StockMode.pool,
          stockGroup: 'Ayam',
          createdAt: '2026-01-01',
        ),
        db.users.first,
      );
    }

    expect(db.stockPools.length, 1);
    expect(db.menus.map((m) => m.stockPoolId).toSet().length, 1);
  });
}
