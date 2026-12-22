import 'test_storage_helper.dart';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:dfresto_mobile/models/models.dart';
import 'package:dfresto_mobile/services/local_db_service.dart';
import 'package:dfresto_mobile/services/security_service.dart';

/// Alur nyata: perangkat baru -> login default -> ganti kredensial ->
/// device cookie dibuat -> owner/owner ditolak permanen -> pindah device
/// lewat backup membawa akun + data + konfigurasi Firebase otomatis.
void main() {
  final storage = TestStorage();
  setUp(() => storage.setUp());
  tearDown(() => storage.tearDown());

    
  

  
  
  test('perangkat baru: kredensial default masih bisa dipakai', () {
    expect(SecurityService.isDeviceProvisioned(), isFalse);
    expect(LocalDbService.instance.canUseDefaultCredentials, isTrue);

    final user = LocalDbService.instance.authenticate('owner', 'owner');
    expect(user, isNotNull);
    expect(user!.mustChangeCredentials, isTrue);
    expect(File(SecurityService.deviceCookiePath).existsSync(), isFalse);
  });

  test('password tersimpan sebagai hash, bukan plaintext', () {
    final owner = LocalDbService.instance.users
        .firstWhere((u) => u.role == 'owner');
    expect(owner.password.contains(r'$'), isTrue);
    expect(owner.password, isNot(equals('owner')));
  });

  test('ganti kredensial membuat device cookie & mengunci akun default',
      () async {
    final owner = LocalDbService.instance.users
        .firstWhere((u) => u.role == 'owner');

    await LocalDbService.instance.updateOwnCredentialsAndUnlock(
      id: owner.id,
      newUsername: 'syahid_owner',
      newPassword: 'PasswordBaru123',
    );

    expect(File(SecurityService.deviceCookiePath).existsSync(), isTrue);
    expect(SecurityService.isDeviceProvisioned(), isTrue);

    expect(
      () => LocalDbService.instance.authenticate('owner', 'owner'),
      throwsA(isA<Exception>()),
    );

    expect(LocalDbService.instance.canUseDefaultCredentials, isFalse);
    expect(LocalDbService.instance.defaultOwner, isNull);

    final relogin = LocalDbService.instance.authenticate(
        'syahid_owner', 'PasswordBaru123');
    expect(relogin, isNotNull);
    expect(relogin!.mustChangeCredentials, isFalse);

    expect(
        LocalDbService.instance.authenticate(
            'syahid_owner', 'salahsekali'),
        isNull);
  });

  test('pindah device lewat backup membawa akun, data & config Firebase otomatis',
      () async {
    // Di device lama: ganti kredensial owner dulu, baru buat akun kasir & atur endpoint
    final owner = LocalDbService.instance.users.firstWhere((u) => u.role == 'owner');
    await LocalDbService.instance.updateOwnCredentialsAndUnlock(
      id: owner.id,
      newUsername: 'syahid_bos',
      newPassword: 'BosPassword123',
    );

    await LocalDbService.instance.saveConfig(
      const FirebaseEndpointConfig(
        isOnlineEnabled: true,
        autoSync: false, // matikan timer di unit test
        projectId: 'studio-8544978572-a05a9',
        apiKey: 'AIzaSyTestKey123',
        lastSyncMessage: 'Cloud Firebase Aktif',
      ),
    );
    await LocalDbService.instance.createUser(
      username: 'budi_kasir',
      password: 'kasirpass',
      name: 'Budi Kasir',
      role: 'kasir',
      permissions: [AppPermission.pos],
    );

    final backup = LocalDbService.instance.exportBackupJson();
    expect(backup.contains('dfresto_mobile_backup_v1'), isTrue);

    // Simulasi pindah ke perangkat baru yang masih bersih
    final cFile = File(SecurityService.deviceCookiePath);
    if (cFile.existsSync()) cFile.deleteSync();
    final dFile = File('${storage.tempDir.path}/dfresto_mobile_db.json');
    if (dFile.existsSync()) dFile.deleteSync();
    
    await LocalDbService.instance.resetAllData();
    expect(SecurityService.isDeviceProvisioned(), isFalse);
    expect(LocalDbService.instance.config.isOnlineEnabled, isFalse);

    // Import backup di halaman login perangkat baru
    final summary = await LocalDbService.instance.importBackupJson(backup);

    // Ringkasan & config Firebase terisi otomatis tanpa setting manual!
    expect(summary['is_online'], isTrue);
    expect(summary['project_id'], 'studio-8544978572-a05a9');
    expect(summary['users_count'], 2);

    final restoredCfg = LocalDbService.instance.config;
    expect(restoredCfg.isOnlineEnabled, isTrue);
    expect(restoredCfg.projectId, 'studio-8544978572-a05a9');
    expect(restoredCfg.apiKey, 'AIzaSyTestKey123');

    // Perangkat baru otomatis terprovisi (device cookie aktif)
    expect(SecurityService.isDeviceProvisioned(), isTrue);
    expect(
      () => LocalDbService.instance.authenticate('owner', 'owner'),
      throwsA(isA<Exception>()),
    );

    // Akun owner & kasir langsung bisa login
    expect(
        LocalDbService.instance.authenticate(
            'syahid_bos', 'BosPassword123'),
        isNotNull);
    expect(
        LocalDbService.instance.authenticate('budi_kasir', 'kasirpass'),
        isNotNull);
  });

  test('backup rusak ditolak saat restore', () async {
    final broken = LocalDbService.instance
        .exportBackupJson()
        .replaceFirst('"checksum": "', '"checksum": "0');
    expect(
      () => LocalDbService.instance.importBackupJson(broken),
      throwsA(isA<Exception>()),
    );
  });
}
