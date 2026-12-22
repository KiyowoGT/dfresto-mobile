import 'dart:convert';
import 'dart:io';

import '../models/models.dart';
import 'auth_service.dart';
import 'invitation_service.dart';
import 'local_db_service.dart';
import 'security_service.dart';

/// Hasil dari proses parsing paket update offline di Device 2 (Kasir)
class SyncPacketCheckResult {
  final bool isOwnerMatched;
  final bool isUserMatched;
  final String incomingUserId;
  final String incomingUsername;
  final String incomingOwnerId;
  final List<MenuItemModel> incomingMenus;
  final List<StockItemModel> incomingStocks;
  final List<String>? incomingPaymentMethods; // Tambahkan ini
  final List<StockPoolModel> incomingPools;
  final AppUser? incomingUser;

  const SyncPacketCheckResult({
    required this.isOwnerMatched,
    required this.isUserMatched,
    required this.incomingUserId,
    required this.incomingUsername,
    required this.incomingOwnerId,
    required this.incomingMenus,
    required this.incomingStocks,
    this.incomingPaymentMethods, // Tambahkan ini
    this.incomingPools = const [],
    this.incomingUser,
  });
}

class OfflineSyncService {
  OfflineSyncService._();

  static const String catalogPrefix = 'DFRCAT1-';
  static const String salesPrefix = 'DFRSAL1-';

  // -------------------------------------------------------------
  // 1. DEVICE 1 (OWNER) -> BUAT PAKET KATALOG & STAF (QR / LINK)
  // -------------------------------------------------------------
  static String createCatalogSyncPayload({
    AppUser? targetUser,
  }) {
    final db = LocalDbService.instance;
    final ownerCookie = SecurityService.readDeviceCookie() ?? {};
    final ownerId = (ownerCookie['installation_secret'] ?? '').toString();

    final payload = {
      'v': 1,
      'oid': ownerId,
      'ou': AuthService.instance.currentUser?.username ?? 'owner',
      'ts': DateTime.now().millisecondsSinceEpoch,
      'menus': db.menus.map((m) => m.toMap()).toList(),
      'stocks': db.stockItems.map((s) => s.toMap()).toList(),
      'pools': db.stockPools.map((p) => p.toMap()).toList(),
      'payment_methods': db.config.activePaymentMethods,
      if (targetUser != null) ...{
        'uid': targetUser.id,
        'u': targetUser.username,
        'p': targetUser.password,
        'pepper': SecurityService.devicePepper(),
        if (targetUser.pinHash != null && targetUser.pinHash!.isNotEmpty)
          'pinh': targetUser.pinHash,
        'n': targetUser.name,
        'r': targetUser.role,
        'perms': targetUser.permissions,
      },
    };

    final rawJson = jsonEncode(payload);
    final compressed = ZLibCodec().encode(utf8.encode(rawJson));
    final b64 = base64Url.encode(compressed).replaceAll('=', '');
    return '$catalogPrefix$b64';
  }

  // -------------------------------------------------------------
  // 2. DEVICE 2 (KASIR) -> BACA & ANALISIS PAKET DARI OWNER
  // -------------------------------------------------------------
  static SyncPacketCheckResult? inspectCatalogPayload(String input) {
    String token = input.trim();
    final matchCat = RegExp(r'DFRCAT1-[a-zA-Z0-9+/=]+').firstMatch(token);
    final matchJoin = RegExp(r'DFRJOIN1-[a-zA-Z0-9+/=]+').firstMatch(token);
    if (matchCat != null) {
      token = matchCat.group(0)!;
    } else if (matchJoin != null) {
      token = matchJoin.group(0)!;
    }

    final isJoin = token.startsWith(InvitationService.prefix);
    final isCat = token.startsWith(catalogPrefix);
    if (!isJoin && !isCat) return null;

    final prefix = isJoin ? InvitationService.prefix : catalogPrefix;
    final b64 = token.substring(prefix.length);
    try {
      // Decode Base64 dengan URL safe (tanda - jadi + dan _ jadi /)
      final urlSafeB64 = b64.replaceAll('-', '+').replaceAll('_', '/');
      final padLen = (4 - (urlSafeB64.length % 4)) % 4;
      final normalized = urlSafeB64 + ('=' * padLen);
      final decompressed = ZLibCodec().decode(base64Url.decode(normalized));
      final map = jsonDecode(utf8.decode(decompressed)) as Map<String, dynamic>;

      final incomingOwnerId = (map['oid'] ?? '').toString();
      final currentCookie = SecurityService.readDeviceCookie() ?? {};
      final storedOwnerId = (currentCookie['paired_owner_id'] ?? currentCookie['installation_secret'] ?? '').toString();

      final isOwnerMatched = storedOwnerId.isEmpty || storedOwnerId == incomingOwnerId;

      final incomingUserId = (map['uid'] ?? '').toString();
      final incomingUsername = (map['u'] ?? '').toString();
      final currentLoggedIn = AuthService.instance.currentUser;
      final isUserMatched = currentLoggedIn == null ||
          incomingUserId.isEmpty ||
          currentLoggedIn.id == incomingUserId ||
          currentLoggedIn.username.toLowerCase() == incomingUsername.toLowerCase();

      final menusRaw = (map['menus'] as List?) ?? [];
      final menus = menusRaw
          .whereType<Map>()
          .map((e) => MenuItemModel.fromMap(Map<String, dynamic>.from(e)))
          .toList();

      final stocksRaw = (map['stocks'] as List?) ?? [];
      final stocks = stocksRaw
          .whereType<Map>()
          .map((e) => StockItemModel.fromMap(Map<String, dynamic>.from(e)))
          .toList();

      // Tambahkan pengambilan payment methods jika ada di paket
      final paymentMethods = (map['payment_methods'] is List)
          ? List<String>.from(map['payment_methods'])
          : null;
      final pools = ((map['pools'] as List?) ?? [])
          .whereType<Map>()
          .map((e) => StockPoolModel.fromMap(Map<String, dynamic>.from(e)))
          .toList();


      AppUser? incomingUser;
      if (incomingUsername.isNotEmpty) {
        final role = (map['r'] ?? 'kasir').toString();
        final rawPassword = (map['p'] ?? '').toString();
        final pepper = (map['pepper'] ?? '').toString();
        String finalPassword = rawPassword;
        if (rawPassword.startsWith('v3\$') && pepper.isNotEmpty) {
          final parts = rawPassword.split('\$');
          if (parts.length == 3) {
            finalPassword = 'v3p\$${parts[1]}\$$pepper\$${parts[2]}';
          }
        }
        // PIN hash ikut dibawa; v3 -> v3p agar valid di perangkat ini.
        String? pinHash = map['pinh']?.toString();
        if (pinHash != null && pinHash.startsWith('v3\$') && pepper.isNotEmpty) {
          final pp = pinHash.split('\$');
          if (pp.length == 3) pinHash = 'v3p\$${pp[1]}\$$pepper\$${pp[2]}';
        }
        final permsRaw = map['perms'];
        final perms = (permsRaw is List)
            ? List<String>.from(permsRaw)
            : AppPermission.presetForRole(role);

        incomingUser = AppUser(
          id: incomingUserId.isNotEmpty ? incomingUserId : 'USR-KSR-${incomingUsername.toUpperCase()}',
          username: incomingUsername,
          password: finalPassword,
          name: (map['n'] ?? incomingUsername).toString(),
          role: role,
          permissions: perms,
          mustChangeCredentials: false,
          createdAt: DateTime.now().toIso8601String(),
          pinHash: (pinHash != null && pinHash.isNotEmpty) ? pinHash : null,
        );
      }

      return SyncPacketCheckResult(
        isOwnerMatched: isOwnerMatched,
        isUserMatched: isUserMatched,
        incomingUserId: incomingUserId,
        incomingUsername: incomingUsername,
        incomingOwnerId: incomingOwnerId,
        incomingMenus: menus,
        incomingStocks: stocks,
        incomingPaymentMethods: paymentMethods, // Isi ini
        incomingPools: pools,
        incomingUser: incomingUser,
      );
    } catch (_) {
      return null;
    }
  }

  // -------------------------------------------------------------
  // 3. REKONSILIASI KATALOG BERBASIS ID PRODUK (DI DEVICE 2)
  // -------------------------------------------------------------
  static Future<void> applyCatalogSync(
    SyncPacketCheckResult check, {
    required bool wipeOldAccountData,
  }) async {
    final db = LocalDbService.instance;

    // A. Handle Kasus Akun Berbeda
    if (check.incomingUser != null) {
      if (wipeOldAccountData) {
        // Hapus akun kasir lama permanen
        await db.prepareDeviceForStaffJoin();
      }
      // Pasang / Update akun kasir
      await db.updateUser(check.incomingUser!);
      AuthService.instance.login(check.incomingUser!);
    }

    // Catat paired owner id
    if (check.incomingOwnerId.isNotEmpty) {
      final currentCookie = SecurityService.readDeviceCookie() ?? {};
      currentCookie['paired_owner_id'] = check.incomingOwnerId;
      try {
        await File(SecurityService.deviceCookiePath)
            .writeAsString(jsonEncode(currentCookie), flush: true);
      } catch (_) {}
    }

    // B. Rekonsiliasi Menus Berbasis `id`
    final incomingMenuMap = {for (final m in check.incomingMenus) m.id: m};
    final currentMenus = db.menus;

    for (final incoming in check.incomingMenus) {
      await db.saveMenu(incoming);
    }
    // Hapus menu yang sudah tidak ada di paket Device 1
    for (final local in currentMenus) {
      if (!incomingMenuMap.containsKey(local.id)) {
        await db.deleteMenu(local.id);
      }
    }

    // C. Rekonsiliasi Stocks Berbasis `id`
    final incomingStockMap = {for (final s in check.incomingStocks) s.id: s};
    final currentStocks = db.stockItems;

    for (final incoming in check.incomingStocks) {
      await db.saveStockItem(incoming);
    }
    // Hapus stock yang sudah tidak ada di paket Device 1
    for (final local in currentStocks) {
      if (!incomingStockMap.containsKey(local.id)) {
        await db.deleteStockItem(local.id);
      }
    }

    // D. Sinkronkan grup stok bersama
    for (final p in check.incomingPools) {
      await db.saveStockPool(p);
    }

    // E. Update Payment Methods jika ada di paket
    if (check.incomingPaymentMethods != null) {
      final cfg = db.config.copyWith(activePaymentMethods: check.incomingPaymentMethods);
      await db.saveConfig(cfg);
    }
  }

  // -------------------------------------------------------------
  // 4. DEVICE 2 (KASIR) -> BUAT PAKET TRANSAKSI UNTUK OWNER
  // -------------------------------------------------------------
  static String createSalesSyncPayload() {
    final db = LocalDbService.instance;
    final user = AuthService.instance.currentUser;
    final payload = {
      'v': 1,
      'uid': user?.id ?? '',
      'u': user?.username ?? 'kasir',
      'ts': DateTime.now().millisecondsSinceEpoch,
      'transactions': db.transactions.map((t) => t.toMap()).toList(),
    };

    final rawJson = jsonEncode(payload);
    final compressed = ZLibCodec().encode(utf8.encode(rawJson));
    final b64 = base64Url.encode(compressed).replaceAll('=', '');
    return '$salesPrefix$b64';
  }

  // -------------------------------------------------------------
  // 5. DEVICE 1 (OWNER) -> GABUNGKAN TRANSAKSI DARI KASIR
  // -------------------------------------------------------------
  static Future<int> mergeSalesFromPayload(String input) async {
    String token = input.trim();
    final match = RegExp(r'DFRSAL1-[a-zA-Z0-9_-]+').firstMatch(token);
    if (match != null) token = match.group(0)!;
    if (!token.startsWith(salesPrefix)) {
      throw const FormatException('Bukan paket laporan penjualan kasir yang valid.');
    }

    final b64 = token.substring(salesPrefix.length);
    final padLen = (4 - (b64.length % 4)) % 4;
    final normalized = b64 + ('=' * padLen);
    final decompressed = ZLibCodec().decode(base64Url.decode(normalized));
    final map = jsonDecode(utf8.decode(decompressed)) as Map<String, dynamic>;

    final txRaw = (map['transactions'] as List?) ?? [];
    final incomingTxs = txRaw
        .whereType<Map>()
        .map((e) => TransactionModel.fromMap(Map<String, dynamic>.from(e)))
        .toList();

    final db = LocalDbService.instance;
    int mergedCount = 0;

    for (final tx in incomingTxs) {
      // Upsert transaksi berbasis id (tidak menghapus transaksi device lain)
      final exists = db.transactions.any((t) => t.id == tx.id);
      if (!exists) {
        await db.saveTransactionDirect(tx);
        mergedCount++;
      }
    }

    return mergedCount;
  }
}
