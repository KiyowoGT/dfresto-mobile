import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:dfresto_mobile/services/local_db_service.dart';
import 'package:dfresto_mobile/services/security_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('dfresto_wipe_test_');
    LocalDbService.overrideBaseDir = tempDir.path;
    SecurityService.overrideDirectory = tempDir.path;
    LocalDbService.instance.resetAllData();
    await LocalDbService.instance.initialize();
  });

  tearDown(() {
    try {
      tempDir.deleteSync(recursive: true);
    } catch (_) {}
    LocalDbService.overrideBaseDir = null;
    SecurityService.overrideDirectory = null;
  });

  test('wipeAllLocalData menghapus file fisik DB dan cookie perangkat', () async {
    // 1. Setup user owner baru & provisi device
    final defaultOwner = LocalDbService.instance.defaultOwner!;
    await LocalDbService.instance.updateOwnCredentialsAndUnlock(
      id: defaultOwner.id,
      newUsername: 'bos_toko',
      newPassword: 'PasswordKuat123',
    );
    expect(SecurityService.isDeviceProvisioned(), isTrue);
    expect(LocalDbService.instance.canUseDefaultCredentials, isFalse);

    // 2. Verifikasi autentikasi password
    final wrongAuth = LocalDbService.instance.authenticate('bos_toko', 'salah123');
    expect(wrongAuth, isNull);

    final correctAuth = LocalDbService.instance.authenticate('bos_toko', 'PasswordKuat123');
    expect(correctAuth, isNotNull);

    // 3. Jalankan wipeAllLocalData
    await LocalDbService.instance.wipeAllLocalData();

    // 4. Periksa kondisi kembali bersih murni
    expect(SecurityService.isDeviceProvisioned(), isFalse);
    expect(LocalDbService.instance.canUseDefaultCredentials, isTrue);
    expect(LocalDbService.instance.users.length, 1);
    expect(LocalDbService.instance.users.first.username, 'owner');
    expect(LocalDbService.instance.users.first.mustChangeCredentials, isTrue);

    // Login default owner/owner bisa masuk kembali
    final loginDefault = LocalDbService.instance.authenticate('owner', 'owner');
    expect(loginDefault, isNotNull);
  });
}
