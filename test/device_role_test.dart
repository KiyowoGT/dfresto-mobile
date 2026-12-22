import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:dfresto_mobile/services/device_role_service.dart';
import 'package:dfresto_mobile/services/local_db_service.dart';
import 'package:dfresto_mobile/services/security_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('dfresto_device_role_test_');
    LocalDbService.overrideBaseDir = tempDir.path;
    SecurityService.overrideDirectory = tempDir.path;
    LocalDbService.instance.resetAllData();
    await LocalDbService.instance.initialize();
  });

  tearDown(() async {
    LocalDbService.overrideBaseDir = null;
    SecurityService.overrideDirectory = null;
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  test('Fresh install dengan akun owner default terdeteksi sebagai Owner Device', () {
    expect(LocalDbService.instance.canUseDefaultCredentials, isTrue);
    expect(DeviceRoleService.instance.isOwnerDevice(), isTrue);
  });

  test('Device hanya punya akun kasir (tanpa owner) terdeteksi BUKAN Owner Device', () async {
    final db = LocalDbService.instance;
    await db.prepareDeviceForStaffJoin();
    await db.createUser(
      username: 'kasir1',
      password: 'password123',
      name: 'Kasir Satu',
      role: 'kasir',
      permissions: ['pos'],
      pin: '123456',
    );

    expect(db.users.length, 1);
    expect(db.users.first.role, 'kasir');
    expect(DeviceRoleService.instance.isOwnerDevice(), isFalse);
    expect(DeviceRoleService.instance.isCashierOnlyDevice(), isTrue);
  });

  test('Login PIN 6-digit berhasil untuk kasir dengan PIN', () async {
    final db = LocalDbService.instance;
    await db.prepareDeviceForStaffJoin();
    final kasir = await db.createUser(
      username: 'kasir1',
      password: 'password123',
      name: 'Kasir Satu',
      role: 'kasir',
      permissions: ['pos'],
      pin: '654321',
    );

    expect(kasir.pinHash, isNotNull);

    // PIN valid
    final authed = db.authenticateByPin('654321');
    expect(authed, isNotNull);
    expect(authed!.username, 'kasir1');

    // PIN salah
    final wrong = db.authenticateByPin('000000');
    expect(wrong, isNull);

    // PIN bukan 6 digit
    final short = db.authenticateByPin('123');
    expect(short, isNull);
  });

  test('Owner ganti password memprovisi device dan menjadikannya Owner Device resmi', () async {
    final db = LocalDbService.instance;
    final defaultOwner = db.users.firstWhere((u) => u.role == 'owner');

    await db.updateOwnCredentialsAndUnlock(
      id: defaultOwner.id,
      newUsername: 'bossowner',
      newPassword: 'PasswordKuat123',
    );

    expect(SecurityService.isDeviceProvisioned(), isTrue);
    expect(DeviceRoleService.instance.isOwnerDevice(), isTrue);

    // Akun owner tidak bisa login via PIN
    final pinAuth = db.authenticateByPin('123456');
    expect(pinAuth, isNull);

    // Owner login via username/password
    final ownerAuth = db.authenticate('bossowner', 'PasswordKuat123');
    expect(ownerAuth, isNotNull);
    expect(ownerAuth!.role, 'owner');
  });

  test('Restore backup ke device kasir mengubahnya menjadi Owner Device', () async {
    final db = LocalDbService.instance;
    final defaultOwner = db.users.firstWhere((u) => u.role == 'owner');

    // 1. Setup HP owner: ganti kredensial lalu buat backup
    await db.updateOwnCredentialsAndUnlock(
      id: defaultOwner.id,
      newUsername: 'ownerasli',
      newPassword: 'PasswordOwner123',
    );
    final backupJson = db.exportBackupJson();

    // 2. Simulasi HP kasir baru
    await db.prepareDeviceForStaffJoin();
    await db.createUser(
      username: 'kasirlama',
      password: 'password123',
      name: 'Kasir Lama',
      role: 'kasir',
      permissions: ['pos'],
      pin: '111111',
    );
    expect(DeviceRoleService.instance.isOwnerDevice(), isFalse);

    // 3. Import backup dari HP owner ke HP kasir
    await db.importBackupJson(backupJson);

    // 4. HP sekarang resmi jadi Owner Device & data kasir lama tertimpa
    expect(DeviceRoleService.instance.isOwnerDevice(), isTrue);
    final restoredOwner = db.authenticate('ownerasli', 'PasswordOwner123');
    expect(restoredOwner, isNotNull);
    expect(restoredOwner!.username, 'ownerasli');
  });
}
