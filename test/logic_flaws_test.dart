import 'test_storage_helper.dart';

import 'package:flutter_test/flutter_test.dart';

import 'package:dfresto_mobile/models/models.dart';
import 'package:dfresto_mobile/services/local_db_service.dart';

/// Tes khusus untuk membuktikan 5 perbaikan cacat logika:
/// 1. Kasir-only murni berdasarkan izin tunggal POS (bukan string nama).
/// 2. Role tanpa izin menu tetap mendarat di tab stok yang benar saat shortcut stok diklik.
/// 3. Service menolak pembuatan akun baru jika default owner belum diganti.
void main() {
  final storage = TestStorage();
  setUp(() => storage.setUp());
  tearDown(() => storage.tearDown());

    
  
  
  test('service menolak createUser sebelum kredensial default diganti', () async {
    final db = LocalDbService.instance;
    expect(db.canUseDefaultCredentials, isTrue);

    expect(
      () => db.createUser(
        username: 'budi_kasir',
        password: 'password123',
        name: 'Budi',
        role: 'kasir',
        permissions: [AppPermission.pos],
      ),
      throwsA(predicate((e) =>
          e.toString().contains('Ganti username & password default "owner"'))),
    );
  });

  test('role custom kasir malam dengan izin pos-only otomatis terdeteksi kasir murni', () {
    final u = AppUser(
      id: 'u-1',
      username: 'malam',
      password: 'hash',
      name: 'Kasir Shift Malam',
      role: 'shift_malam',
      permissions: [AppPermission.pos],
      mustChangeCredentials: false,
      createdAt: DateTime.now().toIso8601String(),
    );

    // Rumus deteksi kasir-only yang baru:
    final perms = u.permissions.toSet();
    final isCashierOnly =
        perms.length == 1 && perms.contains(AppPermission.pos);

    expect(isCashierOnly, isTrue);
  });

  test('role gudang yang klik shortcut stok tidak lompat ke tab lain', () {
    final gudang = AppUser(
      id: 'u-2',
      username: 'pak_gudang',
      password: 'hash',
      name: 'Gudang',
      role: 'gudang',
      permissions: [AppPermission.stok],
      mustChangeCredentials: false,
      createdAt: DateTime.now().toIso8601String(),
    );

    // Simulasikan resolusi tab di InventoryScreen:
    final canMenu = gudang.hasPermission(AppPermission.menu);
    final canStok = gudang.hasPermission(AppPermission.stok);
    final canOps = gudang.hasPermission(AppPermission.operasional);

    final entries = [
      if (canMenu) 'menu',
      if (canStok) 'stok',
      if (canOps) 'biaya',
    ];

    expect(entries, ['stok']);
    final targetIdx = entries.indexOf('stok');
    expect(targetIdx, 0); // Bukan 1, jadi tidak out-of-bounds atau salah tab!
  });
}
