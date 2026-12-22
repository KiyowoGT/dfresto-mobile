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
    tempDir = await Directory.systemTemp.createTemp('dfresto_wipe_old_kasir_');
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

  test('scan undangan baru wajib menghapus seluruh akun kasir lama dan menu lama di HP', () async {
    final db = LocalDbService.instance;

    // Ganti kredensial default dulu
    final defaultOwner = db.users.first;
    await db.updateOwnCredentialsAndUnlock(
      id: defaultOwner.id,
      newUsername: 'owner_resmi',
      newPassword: 'PasswordResmi123',
    );

    // 1. HP Kasir punya data lama: akun kasir 'yanto' dan menu lama
    await db.createUser(
      username: 'yanto',
      password: 'password123',
      name: 'Yanto Kasir Lama',
      role: 'kasir',
      permissions: const ['pos'],
    );
    await db.saveMenu(MenuItemModel(
      id: 'menu-lama-1',
      name: 'Menu Lama Basi',
      price: 10000,
      category: 'Makanan',
      stockMode: StockMode.none,
      createdAt: DateTime.now().toIso8601String(),
    ));

    expect(db.users.any((u) => u.username == 'yanto'), isTrue);
    expect(db.menus.length, 1);

    // 2. Di Device 1 (Owner): Kosongkan menu lama, buat menu baru toko resmi
    await db.deleteMenu('menu-lama-1');
    final menuResmi = MenuItemModel(
      id: 'MNU-MKN-01',
      name: 'Ayam Goreng Spesial',
      price: 25000,
      category: 'Makanan',
      stockMode: StockMode.none,
      createdAt: DateTime.now().toIso8601String(),
    );
    await db.saveMenu(menuResmi);

    // Owner menerbitkan token untuk kasir baru 'dani_kasir' (membawa paket menu resmi)
    final dani = AppUser(
      id: 'u-dani',
      username: 'dani_kasir',
      name: 'Dani Kasir Baru',
      role: 'kasir',
      permissions: const ['pos'],
      password: 'v3\$salt\$hash',
      mustChangeCredentials: false,
      createdAt: DateTime.now().toIso8601String(),
    );
    const cfg = FirebaseEndpointConfig(projectId: 'toko-baru-123');
    final token = InvitationService.createToken(user: dani, config: cfg);

    // 3. Simulasikan HP Kasir (Device 2) yang masih menyimpan menu lama basi
    await db.saveMenu(MenuItemModel(
      id: 'menu-lama-1',
      name: 'Menu Lama Basi',
      price: 10000,
      category: 'Makanan',
      stockMode: StockMode.none,
      createdAt: DateTime.now().toIso8601String(),
    ));

    // HP Kasir men-scan token undangan baru
    final accepted = await InvitationService.acceptInvitation(token);
    expect(accepted.username, 'dani_kasir');

    // 4. Verifikasi mutlak:
    // - Akun kasir lama 'yanto' HARUS LENYAP
    expect(db.users.any((u) => u.username == 'yanto'), isFalse);
    // - Menu lama basi HARUS LENYAP
    expect(db.menus.any((m) => m.id == 'menu-lama-1'), isFalse);
    // - Menu resmi dari Owner langsung masuk otomatis saat scan offline
    expect(db.menus.any((m) => m.id == 'MNU-MKN-01'), isTrue);
    expect(db.menus.firstWhere((m) => m.id == 'MNU-MKN-01').name, 'Ayam Goreng Spesial');
    // - Akun aktif sekarang adalah 'dani_kasir'
    expect(db.users.any((u) => u.username == 'dani_kasir'), isTrue);
    expect(AuthService.instance.currentUser?.username, 'dani_kasir');
  });
}
