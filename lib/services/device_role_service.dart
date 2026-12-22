import 'dart:convert';
import 'local_db_service.dart';
import 'security_service.dart';

/// Service untuk mendeteksi apakah perangkat ini adalah:
/// - **Device Owner** (punya akun Owner & device cookie cocok), atau
/// - **Device Kasir** (hanya akun kasir, atau akun owner dengan device cookie berbeda).
///
/// Logika ini menentukan tampilan layar login adaptif:
/// - Device Owner: login Username + Password (lengkap).
/// - Device Kasir: login PIN-only 6 digit (cepat & aman).
class DeviceRoleService {
  DeviceRoleService._();
  static final DeviceRoleService instance = DeviceRoleService._();

  /// Apakah perangkat ini adalah perangkat resmi milik Owner?
  ///
  /// Kriteria:
  /// 1. Ada minimal 1 akun dengan role `owner` di database lokal.
  /// 2. `_device_cookie` di database lokal cocok dengan cookie fisik perangkat saat ini.
  bool isOwnerDevice() {
    final db = LocalDbService.instance;
    // 1. Cek ada akun owner di database lokal
    final hasOwner = db.users.any((u) => u.role.toLowerCase() == 'owner');
    if (!hasOwner) return false;

    // 2. Baca cookie perangkat fisik
    final currentCookie = SecurityService.readDeviceCookie();
    if (currentCookie == null) {
      // Perangkat belum diprovisi (fresh install) -> dianggap Owner device bawaan
      // jika masih ada default owner
      return db.canUseDefaultCredentials;
    }

    // 3. Baca cookie tersimpan di database lokal (disimpan saat provisi / restore)
    final storedCookieRaw = db.readMeta('_owner_device_cookie');
    if (storedCookieRaw == null) {
      // Belum ada penanda eksplisit, gunakan isDeviceProvisioned sebagai fallback
      return SecurityService.isDeviceProvisioned();
    }

    try {
      final storedCookie =
          Map<String, dynamic>.from(jsonDecode(storedCookieRaw) as Map);
      final currentSecret =
          currentCookie['installation_secret']?.toString() ?? '';
      final storedSecret =
          storedCookie['installation_secret']?.toString() ?? '';

      return currentSecret.isNotEmpty && currentSecret == storedSecret;
    } catch (_) {
      return false;
    }
  }

  /// Tandai perangkat saat ini sebagai perangkat resmi Owner.
  Future<void> markAsOwnerDevice() async {
    final cookie = SecurityService.readDeviceCookie();
    if (cookie != null) {
      await LocalDbService.instance.writeMeta(
        '_owner_device_cookie',
        jsonEncode(cookie),
      );
    }
  }

  /// Hapus status Owner device (misalnya saat kasir join via undangan).
  Future<void> clearOwnerDevice() async {
    await LocalDbService.instance.writeMeta('_owner_device_cookie', '');
  }

  /// Apakah perangkat ini hanya punya akun kasir (tanpa owner)?
  bool isCashierOnlyDevice() {
    final db = LocalDbService.instance;
    final hasKasir = db.users.any((u) => u.role.toLowerCase() != 'owner');
    final hasOwner = db.users.any((u) => u.role.toLowerCase() == 'owner');
    return hasKasir && !hasOwner;
  }
}
