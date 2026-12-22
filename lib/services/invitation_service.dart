import 'dart:convert';
import 'dart:io';
import '../models/models.dart';
import 'auth_service.dart';
import 'local_db_service.dart';
import 'security_service.dart';

/// Service untuk membuat & memproses Undangan Akses Karyawan / Staf
/// lewat QR Code atau Tautan WhatsApp satu kali klik.
class InvitationService {
  static const String prefix = 'DFRJOIN1-';

  /// Buat token undangan dari akun staf & konfigurasi toko
  /// Dilengkapi katalog menu & stok terkini agar offline langsung jalan
  static String createToken({
    required AppUser user,
    required FirebaseEndpointConfig config,
  }) {
    final db = LocalDbService.instance;
    final payload = {
      'v': 2,
      'u': user.username,
      'uid': user.id,
      'p': user.password,
      'pepper': SecurityService.devicePepper(),
      'n': user.name,
      'r': user.role,
      'perms': user.permissions,
      // PIN hash ikut dikirim agar login PIN langsung jalan di HP kasir
      if (user.pinHash != null && user.pinHash!.isNotEmpty)
        'pinh': user.pinHash,
      'pid': config.projectId.trim(),
      'key': config.apiKey.trim(),
      'ep': config.customEndpoint.trim(),
      'oid': SecurityService.readDeviceCookie()?['installation_secret'] ?? '',
      'ou': AuthService.instance.currentUser?.username ?? 'owner',
      'ts': DateTime.now().millisecondsSinceEpoch,
      'menus': db.menus.map((m) => m.toMap()).toList(),
      'stocks': db.stockItems.map((s) => s.toMap()).toList(),
    };

    final rawJson = jsonEncode(payload);
    // Kompresi ZLib untuk menampung seluruh katalog menu & stok dalam QR
    final compressed = ZLibCodec().encode(utf8.encode(rawJson));
    final b64 = base64Url.encode(compressed).replaceAll('=', '');
    return '$prefix$b64';
  }

  /// Ekstrak data dari token atau link
  static Map<String, dynamic>? parseToken(String input) {
    String token = input.trim();
    // Jika user paste link panjang (contoh: dfresto://join?token=... atau teks WA)
    final match = RegExp(r'DFRJOIN1-[a-zA-Z0-9_-]+').firstMatch(token);
    if (match != null) {
      token = match.group(0)!;
    }

    if (!token.startsWith(prefix)) return null;
    final b64 = token.substring(prefix.length);

    try {
      // Normalisasi padding Base64
      final padLen = (4 - (b64.length % 4)) % 4;
      final normalized = b64 + ('=' * padLen);
      final rawBytes = base64Url.decode(normalized);

      // Coba dekompresi ZLib (v2 terkompresi) atau baca teks langsung (v1)
      String jsonStr;
      try {
        jsonStr = utf8.decode(ZLibCodec().decode(rawBytes));
      } catch (_) {
        jsonStr = utf8.decode(rawBytes);
      }

      final map = jsonDecode(jsonStr);
      if (map is Map && map['u'] != null && map['r'] != null) {
        return Map<String, dynamic>.from(map);
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Pasang data toko & login akun staf otomatis dari undangan
  static Future<AppUser> acceptInvitation(String rawToken) async {
    final data = parseToken(rawToken);
    if (data == null) {
      throw const FormatException('Format undangan tidak valid atau rusak.');
    }

    // Undangan staf membawa kredensial apa adanya (token statis, mudah
    // difoto). Akun owner wajib lewat QR Pindahkan Owner yang dinamis.
    if ((data['r'] ?? '').toString().toLowerCase() == 'owner') {
      throw const FormatException(
        'Ini undangan Owner. Pakai menu "Pindahkan Owner ke HP Baru" '
        '(Pengaturan > Backup & Keamanan Data), bukan scan undangan staf.',
      );
    }

    final db = LocalDbService.instance;
    await db.initialize();

    // 1. Provisi device jika belum
    if (!SecurityService.isDeviceProvisioned()) {
      await SecurityService.provisionDevice();
    }

    // 2. Terapkan konfigurasi database / Firebase toko jika ada
    final pid = (data['pid'] ?? '').toString().trim();
    final key = (data['key'] ?? '').toString().trim();
    final ep = (data['ep'] ?? '').toString().trim();

    // 3. Bersihkan katalog menu & stok lama di perangkat kasir,
    // serta hapus akun kasir lama agar tidak ada akun ganda/data usang.
    await db.prepareDeviceForStaffJoin();

    // Terapkan katalog menu & stok langsung dari paket undangan (offline langsung ready)
    final menusRaw = (data['menus'] as List?) ?? [];
    for (final m in menusRaw) {
      if (m is Map) {
        await db.saveMenu(MenuItemModel.fromMap(Map<String, dynamic>.from(m)));
      }
    }
    final stocksRaw = (data['stocks'] as List?) ?? [];
    for (final s in stocksRaw) {
      if (s is Map) {
        await db.saveStockItem(StockItemModel.fromMap(Map<String, dynamic>.from(s)));
      }
    }

    // Simpan ID owner pengundang untuk validasi
    final newOwnerId = (data['oid'] ?? '').toString();
    if (newOwnerId.isNotEmpty) {
      final currentCookie = SecurityService.readDeviceCookie() ?? {};
      currentCookie['paired_owner_id'] = newOwnerId;
      final f = File(SecurityService.deviceCookiePath);
      try {
        await f.writeAsString(jsonEncode(currentCookie), flush: true);
      } catch (_) {}
    }

    if (pid.isNotEmpty || ep.isNotEmpty) {
      final newCfg = db.config.copyWith(
        isOnlineEnabled: true,
        projectId: pid,
        apiKey: key,
        customEndpoint: ep,
        lastSyncMessage: 'Tersambung via Undangan Toko',
      );
      await db.saveConfig(newCfg);
      
      // Paksa tarik data dari cloud segera setelah tersambung
      try {
        await db.triggerSync(force: true);
      } catch (_) {}
    }

    // 4. Pasang / update akun staf di database lokal
    final username = data['u'].toString().trim();
    final name = (data['n'] ?? username).toString().trim();
    final role = data['r'].toString().trim();
    final rawPassword = data['p'].toString();
    final pepper = (data['pepper'] ?? '').toString();
    // ponytail: hash v3 terikat pepper perangkat asal; ubah ke v3p agar PIN
    // bisa diverifikasi di perangkat ini (sama seperti password).
    String? remotePinHash = data['pinh']?.toString();
    final perms = (data['perms'] is List)
        ? List<String>.from(data['perms'] as List)
        : AppPermission.presetForRole(role);

    // Siapkan hash password yang bisa diverifikasi di perangkat ini
    String finalPassword = rawPassword;
    if (rawPassword.startsWith('v3\$') && pepper.isNotEmpty) {
      final parts = rawPassword.split('\$');
      if (parts.length == 3) {
        finalPassword = 'v3p\$${parts[1]}\$$pepper\$${parts[2]}';
      }
    }

    if (remotePinHash != null &&
        remotePinHash.startsWith('v3\$') &&
        pepper.isNotEmpty) {
      final pp = remotePinHash.split('\$');
      if (pp.length == 3) remotePinHash = 'v3p\$${pp[1]}\$$pepper\$${pp[2]}';
    }

    // Cari user yang sudah ada atau buat baru tanpa double-hash
    AppUser? targetUser = db.users
        .where((u) => u.username.toLowerCase() == username.toLowerCase())
        .firstOrNull;

    if (targetUser == null) {
      targetUser = AppUser(
        id: 'user-${DateTime.now().microsecondsSinceEpoch}',
        username: username,
        password: finalPassword,
        name: name.isEmpty ? username : name,
        role: role,
        permissions: perms,
        mustChangeCredentials: false,
        createdAt: DateTime.now().toIso8601String(),
        pinHash: (remotePinHash != null && remotePinHash.isNotEmpty)
            ? remotePinHash
            : null,
      );
    } else {
      targetUser = targetUser.copyWith(
        name: name,
        role: role,
        permissions: perms,
        password: finalPassword,
        pinHash: (remotePinHash != null && remotePinHash.isNotEmpty)
            ? remotePinHash
            : targetUser.pinHash,
      );
    }

    await db.updateUser(targetUser);

    // 4. Langsung login akun staf
    AuthService.instance.login(targetUser);
    return targetUser;
  }
}
