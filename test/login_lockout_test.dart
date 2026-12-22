import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:dfresto_mobile/models/models.dart';
import 'package:dfresto_mobile/services/local_db_service.dart';
import 'package:dfresto_mobile/services/security_service.dart';

const _owner = AppUser(
  id: 'u1',
  username: 'owner',
  password: 'x',
  name: 'Owner',
  role: 'owner',
  permissions: AppPermission.all,
  mustChangeCredentials: false,
  createdAt: '2026-01-01',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('dfresto_lock_');
    LocalDbService.overrideBaseDir = dir.path;
    SecurityService.overrideDirectory = dir.path;
    await LocalDbService.instance.resetAllData();
    await LocalDbService.instance.initialize();
    await LocalDbService.instance.updateOwnCredentialsAndUnlock(
      id: LocalDbService.instance.users.first.id,
      newUsername: 'boskue',
      newPassword: 'Password123',
    );
  });

  tearDown(() async {
    LocalDbService.overrideBaseDir = null;
    SecurityService.overrideDirectory = null;
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  test('5 tebakan salah mengunci login sementara', () async {
    final db = LocalDbService.instance;
    for (var i = 0; i < 5; i++) {
      expect(db.authenticate('boskue', 'salah$i'), isNull);
    }
    expect(db.loginLockoutSeconds, greaterThan(0));
    // Password benar tetap ditolak selama terkunci.
    expect(() => db.authenticate('boskue', 'Password123'),
        throwsA(isA<Exception>()));
  });

  test('login benar mereset hitungan salah', () async {
    final db = LocalDbService.instance;
    for (var i = 0; i < 3; i++) {
      expect(db.authenticate('boskue', 'salah$i'), isNull);
    }
    expect(db.loginFailCount, 3);
    expect(db.authenticate('boskue', 'Password123'), isNotNull);
    expect(db.loginFailCount, 0);
  });

  test('PIN salah ikut dihitung dan PIN benar mereset', () async {
    final db = LocalDbService.instance;
    await db.createUser(
      username: 'kasir1',
      password: '',
      name: 'Kasir',
      role: 'kasir',
      permissions: const [AppPermission.pos],
      pin: '123456',
    );
    expect(await db.authenticateByPinAsync('000000'), isNull);
    expect(db.loginFailCount, 1);
    expect(await db.authenticateByPinAsync('123456'), isNotNull);
    expect(db.loginFailCount, 0);
  });
}
