import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:dfresto_mobile/models/models.dart';
import 'package:dfresto_mobile/services/auth_service.dart';
import 'package:dfresto_mobile/services/invitation_service.dart';
import 'package:dfresto_mobile/services/local_db_service.dart';
import 'package:dfresto_mobile/services/security_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('dfresto_invitation_');
    LocalDbService.overrideBaseDir = tempDir.path;
    SecurityService.overrideDirectory = tempDir.path;
    LocalDbService.instance.resetAllData();
    await SecurityService.provisionDevice();
    await LocalDbService.instance.initialize();
  });

  tearDown(() {
    LocalDbService.instance.resetAllData();
    try {
      tempDir.deleteSync(recursive: true);
    } catch (_) {}
    LocalDbService.overrideBaseDir = null;
    SecurityService.overrideDirectory = null;
  });

  test('Undangan Karyawan: generate token dan parse roundtrip', () {
    final user = AppUser(
      id: 'u-1',
      username: 'budi_kasir',
      name: 'Budi Santoso',
      role: 'kasir',
      permissions: const ['pos'],
      password: 'v3\$salt\$hash',
      mustChangeCredentials: false,
      createdAt: DateTime.now().toIso8601String(),
    );

    const cfg = FirebaseEndpointConfig(
      projectId: 'warung-bakar-123',
      apiKey: 'AIzaSyTestApiKey123',
    );

    final token = InvitationService.createToken(user: user, config: cfg);
    expect(token.startsWith('DFRJOIN1-'), isTrue);

    final parsed = InvitationService.parseToken(token);
    expect(parsed, isNotNull);
    expect(parsed!['u'], 'budi_kasir');
    expect(parsed['r'], 'kasir');
    expect(parsed['pid'], 'warung-bakar-123');
    expect(parsed['key'], 'AIzaSyTestApiKey123');
    expect(parsed['pepper'], isNotEmpty);
  });

  test(
      'Undangan Karyawan: acceptInvitation mengonfigurasi Firebase, login awal, dan BISA login manual dengan password asli',
      () async {
    // 1. Di Device A (HP Owner): Ganti kredensial default lalu buat akun staf
    final defaultOwner = LocalDbService.instance.users.first;
    await LocalDbService.instance.updateOwnCredentialsAndUnlock(
      id: defaultOwner.id,
      newUsername: 'owner_toko',
      newPassword: 'PasswordOwner123',
    );

    final budi = await LocalDbService.instance.createUser(
      username: 'budi_kasir',
      password: 'PasswordKasirAsli123',
      name: 'Budi Santoso',
      role: 'kasir',
      permissions: const ['pos'],
    );

    const cfg = FirebaseEndpointConfig(
      projectId: 'warung-bakar-789',
      apiKey: 'AIzaSyTest789',
    );

    final token = InvitationService.createToken(user: budi, config: cfg);

    // 2. Di Device B (HP Karyawan): Perangkat baru
    final tempDir2 = await Directory.systemTemp.createTemp('dfresto_device_b_');
    LocalDbService.overrideBaseDir = tempDir2.path;
    SecurityService.overrideDirectory = tempDir2.path;
    LocalDbService.instance.resetAllData();
    await SecurityService.provisionDevice(); // Perlu provisi sebelum accept invitation
    await LocalDbService.instance.initialize(); // Perlu inisialisasi agar config bisa simpan

    // Terima undangan di Device B
    final acceptedUser = await InvitationService.acceptInvitation(token);
    expect(acceptedUser.username, 'budi_kasir');
    expect(AuthService.instance.currentUser?.username, 'budi_kasir');

    // Cek config Firebase terpasang
    final savedCfg = LocalDbService.instance.config;
    expect(savedCfg.projectId, 'warung-bakar-789');
    expect(savedCfg.isOnlineEnabled, isTrue);

    // 3. LOGOUT di Device B
    AuthService.instance.logout();
    expect(AuthService.instance.currentUser, isNull);

    // 4. LOGIN MANUAL dengan Username & Password asli di Device B
    final reLoginUser = LocalDbService.instance.authenticate(
      'budi_kasir',
      'PasswordKasirAsli123',
    );
    expect(reLoginUser, isNotNull,
        reason: 'Kasir harus bisa login manual pakai username & password asli di HP baru');
    expect(reLoginUser!.username, 'budi_kasir');
    expect(reLoginUser.role, 'kasir');

    // 5. Coba login dengan password salah -> HARUS DITOLAK
    final wrongPassUser = LocalDbService.instance.authenticate(
      'budi_kasir',
      'PasswordSalah123',
    );
    expect(wrongPassUser, isNull, reason: 'Password salah harus ditolak');

    tempDir2.deleteSync(recursive: true);
  });
}
