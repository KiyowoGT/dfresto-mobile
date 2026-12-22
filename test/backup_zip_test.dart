import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:dfresto_mobile/models/models.dart';
import 'package:dfresto_mobile/services/backup_zip_service.dart';
import 'package:dfresto_mobile/services/local_db_service.dart';
import 'package:dfresto_mobile/services/security_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('dfresto_zip_test_');
    LocalDbService.overrideBaseDir = tempDir.path;
    SecurityService.overrideDirectory = tempDir.path;
    LocalDbService.instance.resetAllData();
    await SecurityService.provisionDevice();
    await LocalDbService.instance.initialize();
  });

  tearDown(() {
    try {
      tempDir.deleteSync(recursive: true);
    } catch (_) {}
    LocalDbService.overrideBaseDir = null;
    SecurityService.overrideDirectory = null;
  });

  test('SimpleZip roundtrip pure Dart', () {
    final files = {
      'test.txt': utf8.encode('Halo dunia POS'),
      'folder/data.json': utf8.encode('{"kunci": 12345}'),
    };

    final zip = BackupZipService.createZip(files);
    expect(zip.length, greaterThan(100));

    final extracted = BackupZipService.extractZip(zip);
    expect(extracted.length, 2);
    expect(utf8.decode(extracted['test.txt']!), 'Halo dunia POS');
    expect(utf8.decode(extracted['folder/data.json']!), '{"kunci": 12345}');
  });

  test('createBackupArchive dan restoreFromZip membawa seluruh data perangkat',
      () async {
    final db = LocalDbService.instance;
    await db.updateOwnCredentialsAndUnlock(
      id: db.users.first.id,
      newUsername: 'bos_resto',
      newPassword: 'PasswordKuat123',
    );

    // Tambah stock item & menu
    await db.saveStockItem(StockItemModel(
      id: 'stok_bebek_1',
      name: 'Bebek Bakar Madu',
      category: 'Makanan',
      unit: 'porsi',
      minStock: 5,
      currentStock: 20,
      pricePerUnit: 25000,
      createdAt: DateTime.now().toIso8601String(),
    ));

    await db.saveMenu(MenuItemModel(
      id: 'menu_spesial_1',
      name: 'Bebek Bakar Madu',
      price: 45000,
      category: 'Makanan',
      stockMode: StockMode.direct,
      stockItemId: 'stok_bebek_1',
      createdAt: DateTime.now().toIso8601String(),
    ));

    // Buat ZIP backup
    final zipFile = await BackupZipService.createBackupArchive();
    expect(zipFile.existsSync(), isTrue);
    expect(zipFile.path.endsWith('.zip'), isTrue);

    // Ekstrak dan cek isinya
    final extracted = BackupZipService.extractZip(await zipFile.readAsBytes());
    expect(extracted.containsKey('manifest.json'), isTrue);
    expect(extracted.containsKey('database.json'), isTrue);
    expect(extracted.containsKey('device_cookie.json'), isTrue);
    expect(extracted.containsKey('checksum.json'), isTrue);

    final manifest = jsonDecode(utf8.decode(extracted['manifest.json']!)) as Map;
    expect(manifest['app'], 'dfresto_mobile');
    expect(manifest['summary']['menus_count'], greaterThanOrEqualTo(1));

    // Reset database di device 2 (pura-pura perangkat baru)
    final tempDir2 = await Directory.systemTemp.createTemp('dfresto_device2_');
    LocalDbService.overrideBaseDir = tempDir2.path;
    SecurityService.overrideDirectory = tempDir2.path;
    LocalDbService.instance.resetAllData();
    await LocalDbService.instance.initialize();

    // Pulihkan dari ZIP
    final summary = await BackupZipService.restoreFromZip(zipFile);
    expect(summary['users_count'], greaterThan(0));
    expect(summary['menus_count'], greaterThan(0));

    // Pastikan user bos_resto dan menu Bebek Bakar Madu pulih
    final restoredUser =
        LocalDbService.instance.authenticate('bos_resto', 'PasswordKuat123');
    expect(restoredUser, isNotNull);
    expect(
      LocalDbService.instance.menus.any((m) => m.name == 'Bebek Bakar Madu'),
      isTrue,
    );

    tempDir2.deleteSync(recursive: true);
  });
}
