import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:dfresto_mobile/models/models.dart';
import 'package:dfresto_mobile/services/auth_service.dart';
import 'package:dfresto_mobile/services/local_db_service.dart';
import 'package:dfresto_mobile/services/security_service.dart';

AppUser _user(String role, List<String> perms, {String id = 'x'}) => AppUser(
      id: id,
      username: 'uji',
      password: '',
      name: 'Uji',
      role: role,
      permissions: perms,
      mustChangeCredentials: false,
      createdAt: '2026-01-01',
    );

MenuItemModel _menu() => const MenuItemModel(
      id: '',
      name: 'Ayam',
      category: 'Makanan',
      price: 10000,
      stockMode: StockMode.none,
      createdAt: '2026-01-01',
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('dfresto_guard_');
    LocalDbService.overrideBaseDir = dir.path;
    SecurityService.overrideDirectory = dir.path;
    await LocalDbService.instance.resetAllData();
    await LocalDbService.instance.initialize();
    AuthService.instance.logout();
  });

  tearDown(() async {
    AuthService.instance.logout();
    LocalDbService.overrideBaseDir = null;
    SecurityService.overrideDirectory = null;
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  test('role gudang tidak bisa menyimpan menu', () async {
    AuthService.instance.login(_user('gudang', [AppPermission.stok]));
    expect(() => LocalDbService.instance.saveMenu(_menu()),
        throwsA(isA<Exception>()));
  });

  test('gudang tetap bisa mengubah stok', () async {
    AuthService.instance.login(_user('gudang', [AppPermission.stok]));
    await LocalDbService.instance.saveStockItem(const StockItemModel(
      id: '',
      name: 'Beras',
      category: 'Bahan Pokok',
      unit: 'kg',
      currentStock: 5,
      pricePerUnit: 10000,
      minStock: 1,
      createdAt: '2026-01-01',
    ));
    expect(LocalDbService.instance.stockItems, isNotEmpty);
  });

  test('kasir tidak bisa mengubah metode pembayaran/config', () async {
    AuthService.instance.login(_user('kasir', [AppPermission.pos]));
    expect(
      () => LocalDbService.instance
          .saveConfig(LocalDbService.instance.config.copyWith(projectId: 'z')),
      throwsA(isA<Exception>()),
    );
  });

  test('pemegang izin audit saja tidak bisa membuat akun', () async {
    AuthService.instance.login(_user('pengawas', [AppPermission.audit]));
    expect(
      () => LocalDbService.instance.createUser(
        username: 'baru',
        password: 'Password123',
        name: 'Baru',
        role: 'kasir',
        permissions: const [AppPermission.pos],
      ),
      throwsA(isA<Exception>()),
    );
  });

  test('kasir tidak bisa membatalkan transaksi', () async {
    // kasir yang boleh menyiapkan menu, tapi tanpa izin laporan
    final kasir = _user('kasir', [AppPermission.pos, AppPermission.menu]);
    AuthService.instance.login(kasir);
    await LocalDbService.instance.saveMenu(_menu());
    expect(
      () => LocalDbService.instance.voidTransaction(
        id: 'tidak-ada',
        reason: 'salah',
        actor: kasir,
      ),
      throwsA(isA<Exception>()),
    );
  });

  test('owner lolos semua pagar', () async {
    AuthService.instance
        .login(_user('owner', AppPermission.all, id: 'owner-uji'));
    await LocalDbService.instance.saveMenu(_menu());
    expect(LocalDbService.instance.menus, isNotEmpty);
  });
}
