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
    tempDir = await Directory.systemTemp.createTemp('dfresto_val_test_');
    LocalDbService.overrideBaseDir = tempDir.path;
    SecurityService.overrideDirectory = tempDir.path;
    await LocalDbService.instance.resetAllData();
    await LocalDbService.instance.initialize();
    // Aktifkan schema universal
    await MigrationService.instance.setSchemaVersion(DbSchemaVersion.universal);
  });

  tearDown(() async {
    LocalDbService.overrideBaseDir = null;
    SecurityService.overrideDirectory = null;
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  test('T8: Save menu direct tanpa stockItemId -> Throw FormatException', () async {
    final db = LocalDbService.instance;
    expect(
      () => db.saveMenu(const MenuItemModel(
        id: 'm1',
        name: 'Kopi Susu',
        price: 8000,
        category: 'Minuman',
        stockMode: StockMode.direct,
        stockItemId: null,
        createdAt: '2026-01-01',
      )),
      throwsA(isA<FormatException>()),
    );
  });

  test('T9: Save menu pool tanpa stockPoolId -> Throw FormatException', () async {
    final db = LocalDbService.instance;
    expect(
      () => db.saveMenu(const MenuItemModel(
        id: 'm2',
        name: 'Ayam Kremes',
        price: 16000,
        category: 'Makanan',
        stockMode: StockMode.pool,
        stockPoolId: null,
        createdAt: '2026-01-01',
      )),
      throwsA(isA<FormatException>()),
    );
  });

  test('T10: Save menu direct dengan stockItemId yang tidak ada -> Throw FormatException', () async {
    final db = LocalDbService.instance;
    expect(
      () => db.saveMenu(const MenuItemModel(
        id: 'm3',
        name: 'Roti Bakar',
        price: 12000,
        category: 'Makanan',
        stockMode: StockMode.direct,
        stockItemId: 'item-yang-tidak-eksis',
        createdAt: '2026-01-01',
      )),
      throwsA(isA<FormatException>()),
    );
  });
}
