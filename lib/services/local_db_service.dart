import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../models/models.dart';
import 'auth_service.dart';
import 'code_generator_service.dart';
import 'menu_photo_service.dart';
import 'migration_service.dart';
import 'security_service.dart';

class LocalDbService extends ChangeNotifier {
  static final LocalDbService instance = LocalDbService._();
  LocalDbService._();

  File? _file;
  Map<String, dynamic> _data = {};
  bool _isInitialized = false;
  Timer? _syncTimer;
  bool _isSyncing = false;

  bool get isInitialized => _isInitialized;
  bool get isSyncing => _isSyncing;

  List<AppUser> get users =>
      _readList('users').map((e) => AppUser.fromMap(e)).toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  List<MenuItemModel> get menus =>
      _readList('menus').map((e) => MenuItemModel.fromMap(e)).toList()
        ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

  List<StockItemModel> get stockItems =>
      _readList('stock_items').map((e) => StockItemModel.fromMap(e)).toList()
        ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

  List<StockHistoryModel> get stockHistory =>
      _readList('stock_history').map((e) => StockHistoryModel.fromMap(e)).toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  List<ExpenseModel> get expenses =>
      _readList('expenses').map((e) => ExpenseModel.fromMap(e)).toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  List<ActivityLogModel> get activityLogs =>
      _readList('activity_logs').map((e) => ActivityLogModel.fromMap(e)).toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  List<TransactionModel> get transactions =>
      _readList('transactions').map((e) => TransactionModel.fromMap(e)).toList()
        ..sort((a, b) => b.date.compareTo(a.date));

  /// Pesanan ditahan (lokal perangkat, tidak disinkron).
  List<HeldOrderModel> get heldOrders => _readList('held_orders')
      .map((e) => HeldOrderModel.fromMap(e))
      .toList()
    ..sort((a, b) => a.createdAt.compareTo(b.createdAt));

  List<ShiftModel> get shifts =>
      _readList('shifts').map((e) => ShiftModel.fromMap(e)).toList();

  /// Sesi kas yang masih terbuka, kalau ada.
  ShiftModel? get currentShift =>
      shifts.where((s) => s.isOpen).firstOrNull;

  List<StockPoolModel> get stockPools =>
      _readList('stock_pools').map((e) => StockPoolModel.fromMap(e)).toList();

  /// Stok efektif sebuah menu: dari StockItem (direct), StockPool (pool), atau legacy fallback.
  int effectiveStockOf(MenuItemModel menu) {
    switch (menu.stockMode) {
      case StockMode.direct:
        if (menu.stockItemId != null) {
          final item = stockItems.where((s) => s.id == menu.stockItemId).firstOrNull;
          if (item != null) return item.currentStock;
        }
        return menu.stock ?? 0;
      case StockMode.pool:
        if (menu.stockPoolId != null) {
          final pool = stockPools.where((p) => p.id == menu.stockPoolId).firstOrNull;
          if (pool != null) return pool.qty;
        }
        // Integrity warning: jika sudah universal, menu.stockPoolId wajib ada
        assert(menu.stockPoolId != null, 'Integritas rusak: Menu pool "${menu.name}" tanpa stockPoolId');
        final pool = stockPools.where((p) => p.name == (menu.stockGroup ?? '')).firstOrNull;
        return pool?.qty ?? 0;
      case StockMode.none:
      case StockMode.recipe:
        return 0;
    }
  }

  List<SyncQueueItem> get syncQueue =>
      _readList('sync_queue').map((e) => SyncQueueItem.fromMap(e)).toList()
        ..sort((a, b) => a.createdAt.compareTo(b.createdAt));

  int get pendingSyncCount => _readList('sync_queue').length;

  FirebaseEndpointConfig get config => FirebaseEndpointConfig.fromMap(
      Map<String, dynamic>.from(_data['config'] ?? {}));

  bool get isDeviceProvisioned => SecurityService.isDeviceProvisioned();

  bool get canUseDefaultCredentials => defaultOwner != null;

  AppUser? get defaultOwner {
    final list = _readList('users');
    final owner = list.firstWhere(
      (e) =>
          e['role'] == 'owner' && e['must_change_credentials'] == true,
      orElse: () => <String, dynamic>{},
    );
    if (owner.isEmpty) return null;
    return AppUser.fromMap(Map<String, dynamic>.from(owner));
  }

  /// Diisi test supaya data uji tidak pernah menimpa data aplikasi asli.
  static String? overrideBaseDir;

  Future<File> resolveDbFile() => _resolveDbFile();

  /// Reload isi data dari disk (dipakai saat rollback migrasi atau restore)
  Future<void> reloadFromDisk() async {
    final file = await _resolveDbFile();
    if (file.existsSync()) {
      try {
        final raw = await file.readAsString();
        _data = _decodeDbFile(raw);
      } catch (_) {
        _data = {};
      }
    }
    notifyListeners();
  }

  Future<File> _resolveDbFile() async {
    if (overrideBaseDir != null) {
      _file = File('$overrideBaseDir/dfresto_mobile_db.json');
      return _file!;
    }
    if (Platform.environment.containsKey('FLUTTER_TEST')) {
      return File('${Directory.systemTemp.path}/dfresto_test_fallback_db.json');
    }
    if (_file != null && _file!.existsSync()) return _file!;

    final baseDir = SecurityService.resolveAppDirectory();
    _file = File('$baseDir/dfresto_mobile_db.json');
    return _file!;
  }

  Future<void> initialize() async {
    // Normalisasi data lama tetap jalan walau instance sudah terinisialisasi
    // (mis. reload/restart di tengah sesi panjang).
    if (_normalizeNoneStock()) await _persist();
    if (_isInitialized) return;
    final file = await _resolveDbFile();

    if (file.existsSync()) {
      try {
        final raw = await file.readAsString();
        try {
          _data = _decodeDbFile(raw);
        } on Exception catch (e) {
          if (e.toString().contains('DB_TERKUNCI')) {
            _data = {};
            _storageLocked = true;
          } else {
            // HMAC gagal: file diutak-atik. Kunci, jangan timpa data lama.
            _data = {};
            _storageLocked = true;
          }
        }
      } catch (_) {
        _data = {};
      }
    }

    _seedDefaultsIfNeeded();
    _normalizeNoneStock();
    _isInitialized = true;
    await _persist();
    try {
      await MigrationService.instance.migrateIfNeeded();
    } catch (_) {}
    await _housekeep();
    notifyListeners();
    _restartAutoSyncTimer();
  }

  // ---------------- DATA LIFECYCLE (arsip + purge) ----------------

  /// Arsip transaksi bulan lama ke file terpisah + pangkas log & antrean.
  /// Dipanggil otomatis saat aplikasi dibuka.
  Future<void> _housekeep() async {
    try {
      final cutoff = DateTime(
        DateTime.now().year,
        DateTime.now().month - 1,
      ); // bulan berjalan + bulan lalu tetap di file utama
      final byMonth = <String, List<Map<String, dynamic>>>{};
      final keep = <Map<String, dynamic>>[];
      for (final t in _readList('transactions')) {
        final d =
            DateTime.tryParse((t['date'] ?? t['created_at'] ?? '').toString());
        if (d != null && d.isBefore(cutoff)) {
          final key =
              '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}';
          (byMonth[key] ??= []).add(Map<String, dynamic>.from(t));
        } else {
          keep.add(Map<String, dynamic>.from(t));
        }
      }
      if (byMonth.isNotEmpty) {
        final dir = (await _resolveDbFile()).parent;
        for (final entry in byMonth.entries) {
          final f = File('${dir.path}/dfresto_archive_${entry.key}.json.gz');
          if (!f.existsSync()) {
            await f.writeAsBytes(
                gzip.encode(utf8.encode(jsonEncode(entry.value))),
                flush: true);
          }
        }
        _data['transactions'] = keep;
      }

      // Pangkas log aktivitas: simpan 500 terakhir
      final logs = _readList('activity_logs');
      if (logs.length > 500) {
        _data['activity_logs'] = logs.sublist(logs.length - 500);
      }
      // Pangkas riwayat stok: simpan 1000 terakhir
      final hist = _readList('stock_history');
      if (hist.length > 1000) {
        _data['stock_history'] = hist.sublist(hist.length - 1000);
      }
      // Buang antrean sync macet > 14 hari
      final q = _readList('sync_queue');
      final qKeep = q.where((item) {
        final c = DateTime.tryParse((item['createdAt'] ?? '').toString());
        return c == null ||
            DateTime.now().difference(c) < const Duration(days: 14);
      }).toList();
      if (qKeep.length != q.length) _data['sync_queue'] = qKeep;

      if (byMonth.isNotEmpty ||
          logs.length > 500 ||
          hist.length > 1000 ||
          qKeep.length != q.length) {
        await _persist();
        debugPrint('Housekeeping DB selesai.');
      }
    } catch (e) {
      debugPrint('Housekeeping dilewati: $e');
    }
  }

  /// Semua transaksi (file utama + arsip bulanan) untuk laporan.
  List<TransactionModel> allTransactions() {
    final out = transactions;
    try {
      final dir = _file?.parent;
      if (dir == null || !dir.existsSync()) return out;
      final files = dir
          .listSync()
          .whereType<File>()
          .where((f) =>
              f.path.contains('dfresto_archive_') &&
              f.path.endsWith('.json.gz'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));
      for (final f in files) {
        final list = jsonDecode(utf8.decode(gzip.decode(f.readAsBytesSync())));
        if (list is List) {
          out.addAll(list.map((e) => TransactionModel.fromMap(
              Map<String, dynamic>.from(e as Map))));
        }
      }
      out.sort((a, b) => b.date.compareTo(a.date));
    } catch (_) {}
    return out;
  }

  /// Rapikan data lama: menu mode none yang masih menyimpan `stock` (sering 0)
  /// dibuat `null`, agar tidak dianggap "stok habis" oleh validasi/UI.
  /// Idempotent, sekali jalan tiap start tanpa bump skema.
  bool _normalizeNoneStock() {
    final list = _data['menus'];
    if (list is! List) return false;
    var changed = false;
    for (final raw in list) {
      if (raw is! Map) continue;
      final isNone = raw['stock_mode']?.toString() == 'none';
      if (isNone && raw['stock'] != null) {
        raw['stock'] = null;
        changed = true;
      }
    }
    if (changed) _data['menus'] = list;
    return changed;
  }

  void _seedDefaultsIfNeeded() {
    _data['users'] ??= <dynamic>[];
    _data['menus'] ??= <dynamic>[];
    _data['stock_items'] ??= <dynamic>[];
    _data['stock_history'] ??= <dynamic>[];
    _data['expenses'] ??= <dynamic>[];
    _data['transactions'] ??= <dynamic>[];
    _data['activity_logs'] ??= <dynamic>[];
    _data['stock_pools'] ??= <dynamic>[];
    _data['held_orders'] ??= <dynamic>[];
    _data['shifts'] ??= <dynamic>[];
    _data['sync_queue'] ??= <dynamic>[];
    _data['config'] ??= const FirebaseEndpointConfig().toMap();

    final usersList = _data['users'] as List;
    if (usersList.isEmpty) {
      final now = DateTime.now().toIso8601String();
      usersList.add(
        AppUser(
          id: 'user-owner-default',
          username: 'owner',
          password: SecurityService.hashPassword('owner'),
          name: 'Owner',
          role: 'owner',
          permissions: AppPermission.all,
          mustChangeCredentials: true,
          createdAt: now,
        ).toMap(),
      );
    }
  }

  List<Map<String, dynamic>> _readList(String key) {
    final raw = _data[key];
    if (raw is! List) return [];
    return raw
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  /// True kalau file database terenkripsi tapi kunci perangkat tidak tersedia.
  /// Selama terkunci, _persist tidak menulis apa pun agar data lama tidak hilang.
  bool _storageLocked = false;
  bool get isStorageLocked => _storageLocked;

  // ------------------- META (Key-Value Store) -------------------

  /// Baca nilai metadata string dari key-value store lokal.
  /// Pagar izin di lapisan data, bukan cuma UI. Tanpa login (mis. saat
  /// inisialisasi/restore) guard dilewati.
  void _require(String permission) {
    final user = AuthService.instance.currentUser;
    if (user == null) return;
    if (user.role.toLowerCase() == 'owner') return;
    if (!user.hasPermission(permission)) {
      throw Exception('Akun @${user.username} tidak punya izin '
          '${AppPermission.labels[permission] ?? permission}.');
    }
  }

  String? readMeta(String key) {
    final v = _data['meta'];
    if (v is! Map) return null;
    final raw = v[key];
    return raw?.toString();
  }

  /// Tulis nilai metadata string ke key-value store lokal.
  Future<void> writeMeta(String key, String value) async {
    final meta = _data['meta'];
    final map = meta is Map
        ? Map<String, dynamic>.from(meta)
        : <String, dynamic>{};
    map[key] = value;
    _data['meta'] = map;
    await _persist();
  }

  Future<void> _persist() async {
    final file = await _resolveDbFile();
    if (_storageLocked) return;
    try {
      final dbKey = SecurityService.getDatabaseKey();
      // gzip dulu baru enkripsi: JSON memampat 3-6x, file utama berhenti
      // membengkak walau riwayat panjang.
      final gzipB64 = base64.encode(gzip.encode(utf8.encode(jsonEncode(_data))));
      final String payload;
      if (dbKey != null) {
        // Enkripsi ChaCha20 + HMAC-SHA256 (Authenticated Encryption)
        payload = jsonEncode({'format': 'dfresto_gz_v1', 'env': SecurityService.encryptPayload(gzipB64, dbKey)});
      } else {
        // Perangkat belum diprovisi (fresh install sebelum onboarding owner)
        payload = jsonEncode({'format': 'dfresto_gz_plain_v1', 'data': gzipB64});
      }
      // Atomic write: tulis ke file sementara (nama unik agar persist yang
      // berjalan bersamaan tidak saling menimpa) lalu rename. Rename atomik di
      // level filesystem, jadi crash saat menulis tidak menyisakan file utama
      // setengah tertulis.
      final tmp = File('${file.path}.${DateTime.now().microsecondsSinceEpoch}.tmp');
      await tmp.writeAsString(payload, flush: true);
      await tmp.rename(file.path);
    } catch (e) {
      debugPrint('Gagal menyimpan database lokal: $e');
    }
  }

  /// Buka isi database dari teks file (mendukung format lama & ter-gzip).
  static Map<String, dynamic> _decodeDbFile(String raw) {
    final parsed = jsonDecode(raw);
    if (parsed is! Map) return {};
    if (parsed['format'] == 'dfresto_gz_plain_v1') {
      final bytes = gzip.decode(base64.decode(parsed['data'].toString()));
      return Map<String, dynamic>.from(jsonDecode(utf8.decode(bytes)));
    }
    if (parsed['format'] == 'dfresto_gz_v1') {
      final dbKey = SecurityService.getDatabaseKey();
      if (dbKey == null) throw Exception('DB_TERKUNCI');
      final inner = Map<String, dynamic>.from(parsed['env'] as Map);
      final b64 = SecurityService.decryptPayload(inner, dbKey);
      final bytes = gzip.decode(base64.decode(b64));
      return Map<String, dynamic>.from(jsonDecode(utf8.decode(bytes)));
    }
    return Map<String, dynamic>.from(parsed);
  }

  void _enqueue(String collection, String docId, String action,
      Map<String, dynamic> data) {
    final queue = (_data['sync_queue'] as List?) ?? <dynamic>[];
    final item = SyncQueueItem(
      id: 'q-${DateTime.now().microsecondsSinceEpoch}',
      collection: collection,
      docId: docId,
      action: action,
      data: data,
      createdAt: DateTime.now().toIso8601String(),
    );
    queue.add(item.toMap());
    _data['sync_queue'] = queue;
  }

  Future<void> _mutate(
    String collection,
    String docId,
    String action,
    Map<String, dynamic> data, {
    bool updateInStore = true,
    bool persist = true,
  }) async {
    final list = (_data[collection] as List?) ?? <dynamic>[];
    final idx = list.indexWhere((e) => e is Map && e['id'] == docId);

    if (action == 'delete') {
      if (idx != -1) list.removeAt(idx);
    } else if (action == 'upsert' && updateInStore) {
      if (idx != -1) {
        list[idx] = data;
      } else {
        list.add(data);
      }
    }

    _data[collection] = list;
    if (config.isOnlineEnabled) {
      _enqueue(collection, docId, action, data);
    }
    if (persist) {
      await _persist();
      notifyListeners();

      // Kick immediate background sync if online & schedule allows
      final cfg = config;
      if (cfg.isOnlineEnabled && cfg.autoSync && cfg.autoSyncAllowedNow) {
        unawaited(triggerSync(silent: true));
      }
    }
  }


  /// Apakah ada transaksi, biaya, atau mutasi stok lokal yang sudah ada?
  bool get hasLocalOperationalData =>
      transactions.isNotEmpty || expenses.isNotEmpty || stockHistory.isNotEmpty;

  /// Masukkan seluruh data lokal lama (menu, stok, transaksi, biaya) ke antrean sync
  Future<void> markAllExistingDataForCloud() async {
    for (final m in menus) {
      _enqueue('menus', m.id, 'upsert', m.toMap());
    }
    for (final s in stockItems) {
      _enqueue('stock_items', s.id, 'upsert', s.toMap());
    }
    for (final t in transactions) {
      _enqueue('transactions', t.id, 'upsert', t.toMap());
    }
    for (final e in expenses) {
      _enqueue('expenses', e.id, 'upsert', e.toMap());
    }
    await _persist();
    notifyListeners();
  }

  /// Bersihkan antrean untuk data operasional yang dibuat sebelum cutoff
  Future<void> purgeOldOperationalQueue(DateTime cutoff) async {
    final queue = (_data['sync_queue'] as List?) ?? <dynamic>[];
    queue.removeWhere((raw) {
      if (raw is! Map) return false;
      final col = raw['collection']?.toString() ?? '';
      if (col == 'transactions' || col == 'expenses' || col == 'stock_history') {
        final data = raw['data'] as Map?;
        final dStr = data?['date'] ?? data?['created_at'] ?? raw['created_at'];
        final d = DateTime.tryParse(dStr?.toString() ?? '');
        return d != null && d.isBefore(cutoff);
      }
      return false;
    });
    _data['sync_queue'] = queue;
    await _persist();
    notifyListeners();
  }

  // ------------------- AUDIT LOG (AKTIVITAS TIM) -------------------
  Future<void> logActivity({
    required String action,
    required String target,
    required String detail,
    String? actorId,
    String? actorName,
    String? actorRole,
  }) async {
    final now = DateTime.now().toIso8601String();
    final log = ActivityLogModel(
      id: 'log-${DateTime.now().microsecondsSinceEpoch}',
      actorId: actorId ?? 'system',
      actorName: actorName ?? 'Sistem',
      actorRole: actorRole ?? '',
      action: action,
      target: target,
      detail: detail,
      createdAt: now,
    );
    // Masukkan ke local storage & antre sync
    await _mutate('activity_logs', log.id, 'upsert', log.toMap());
  }

  // ------------------- USER ACTIONS -------------------
  Future<AppUser> createUser({
    required String username,
    required String password,
    required String name,
    required String role,
    required List<String> permissions,
    String? actorId,
    String? actorName,
    String? actorRole,
    String? pin,
  }) async {
    if (canUseDefaultCredentials) {
      throw Exception(
        'Ganti username & password default "owner" dulu sebelum membuat akun baru.',
      );
    }
    // Satu owner saja: jalur pemulihan akun hanya mengenali owner pertama.
    if (role.toLowerCase() == 'owner' &&
        users.any((u) => u.role.toLowerCase() == 'owner')) {
      throw Exception(
          'Sudah ada akun Owner. Gunakan role lain, atau hapus owner lama dulu.');
    }
    final cleanUsername = username.trim().toLowerCase();
    final exists = users.any(
        (u) => u.username.toLowerCase() == cleanUsername);
    if (exists) {
      throw Exception('Username "$cleanUsername" sudah dipakai.');
    }
    // Password kosong disimpan kosong (bukan hash dari string kosong) supaya
    // akun tanpa password jelas terdeteksi dan login diarahkan ke PIN.
    final hashedPassword =
        password.trim().isEmpty ? '' : SecurityService.hashPassword(password);
    String? pinHash;
    if (pin != null && pin.trim().isNotEmpty) {
      final cleanPin = pin.trim();
      if (!RegExp(r'^\d{6}$').hasMatch(cleanPin)) {
        throw Exception('PIN harus tepat 6 digit angka.');
      }
      pinHash = SecurityService.hashPassword(cleanPin);
    }
    final user = AppUser(
      id: CodeGeneratorService.generateUserId(role: role),
      username: cleanUsername,
      password: hashedPassword,
      name: name.trim().isEmpty ? cleanUsername : name.trim(),
      role: role,
      permissions: permissions,
      mustChangeCredentials: false,
      createdAt: DateTime.now().toIso8601String(),
      pinHash: pinHash,
    );
    await _mutate('users', user.id, 'upsert', user.toMap());
    await logActivity(
      action: 'create',
      target: 'user',
      detail: 'Membuat akun @$cleanUsername (${user.role.toUpperCase()})',
      actorId: actorId,
      actorName: actorName,
      actorRole: actorRole,
    );
    return user;
  }

  Future<void> updateUser(AppUser user) async {
    final me = AuthService.instance.currentUser;
    if (me == null || me.id != user.id) _require(AppPermission.users);
    if (user.role.toLowerCase() == 'owner') {
      final otherOwner = users.any((u) =>
          u.id != user.id && u.role.toLowerCase() == 'owner');
      if (otherOwner) {
        throw Exception(
            'Sudah ada akun Owner lain. Satu perangkat hanya boleh 1 owner.');
      }
    }
    await _mutate('users', user.id, 'upsert', user.toMap());
  }

  Future<void> deleteUser(String id, {String? actorId, String? actorName, String? actorRole}) async {
    _require(AppPermission.users);
    final remainingOwners =
        users.where((u) => u.role == 'owner' && u.id != id).length;
    final target = users.where((u) => u.id == id).firstOrNull;
    if (target != null && target.role == 'owner' && remainingOwners == 0) {
      throw Exception('Minimal harus ada 1 akun Owner.');
    }
    final uName = target?.name ?? id;
    final uRole = target?.role ?? '';
    await _mutate('users', id, 'delete', {'id': id});
    await logActivity(
      action: 'delete',
      target: 'user',
      detail: 'Menghapus akun $uName ($uRole)',
      actorId: actorId,
      actorName: actorName,
      actorRole: actorRole,
    );
  }

  Future<void> updateOwnCredentialsAndUnlock({
    required String id,
    required String newUsername,
    required String newPassword,
  }) async {
    final cleanUsername = newUsername.trim().toLowerCase();
    final owner = users.where((u) => u.id == id).firstOrNull;
    if (owner == null) return;
    final duplicate = users.any((u) =>
        u.id != id && u.username.toLowerCase() == cleanUsername);
    if (duplicate) {
      throw Exception('Username "$cleanUsername" sudah dipakai akun lain.');
    }

    // Provisi device DULU: pepper password harus sudah final saat hashing,
    // kalau tidak, password baru langsung tidak bisa diverifikasi.
    await SecurityService.provisionDevice();

    final cookie = SecurityService.readDeviceCookie();
    if (cookie != null) {
      final meta = _data['meta'];
      final metaMap = meta is Map ? Map<String, dynamic>.from(meta) : <String, dynamic>{};
      metaMap['_owner_device_cookie'] = jsonEncode(cookie);
      _data['meta'] = metaMap;
    }

    final hashedPassword = SecurityService.hashPassword(newPassword);
    final updated = owner.copyWith(
      username: cleanUsername,
      password: hashedPassword,
      mustChangeCredentials: false,
    );
    await updateUser(updated);
    notifyListeners();
  }

  // ------------------- SECURITY RECOVERY (LUPA KREDENSIAL) -------------------

  SecurityRecoveryModel? get securityRecovery {
    final raw = _data['security_recovery'];
    if (raw is! Map) return null;
    final model = SecurityRecoveryModel.fromMap(Map<String, dynamic>.from(raw));
    return model.masterKeyHash.isEmpty ? null : model;
  }

  bool get hasSecurityRecovery => securityRecovery != null;

  /// Simpan kunci darurat + 2 pertanyaan kustom (setelah kredensial diganti).
  /// Mengembalikan kunci darurat plaintext (hanya sekali tampil).
  Future<String> setupSecurityRecovery({
    required String question1,
    required String answer1,
    required String question2,
    required String answer2,
  }) async {
    final q1 = question1.trim();
    final q2 = question2.trim();
    if (q1.length < 5 || q2.length < 5) {
      throw Exception('Pertanyaan minimal 5 karakter.');
    }
    if (q1.toLowerCase() == q2.toLowerCase()) {
      throw Exception('Kedua pertanyaan tidak boleh sama.');
    }
    if (SecurityService.normalizeAnswer(answer1).length < 4 ||
        SecurityService.normalizeAnswer(answer2).length < 4) {
      throw Exception('Jawaban minimal 4 karakter.');
    }

    // Jawaban di-hash bersama pepper rahasia perangkat (installation_secret
    // di cookie). Database saja tidak cukup untuk serangan kamus.
    final pepper = SecurityService.devicePepper();
    if (pepper.isEmpty) {
      throw Exception(
          'Perangkat belum terprovisi. Ganti kredensial owner terlebih dahulu.');
    }

    final plainKey = SecurityService.generateRecoveryKey();
    _data['security_recovery'] = SecurityRecoveryModel(
      masterKeyHash: SecurityService.hashRecoveryKey(plainKey),
      question1: q1,
      answer1Hash: SecurityService.hashAnswer(answer1, pepper),
      question2: q2,
      answer2Hash: SecurityService.hashAnswer(answer2, pepper),
      pepperId: SecurityService.pepperId(pepper),
      createdAt: DateTime.now().toIso8601String(),
    ).toMap();
    await _persist();
    notifyListeners();
    await logActivity(
      action: 'config',
      target: 'security',
      detail: 'Membuat Kunci Darurat & 2 pertanyaan keamanan kustom',
      actorName: 'Owner',
      actorRole: 'owner',
    );
    return plainKey;
  }

  /// Terbitkan ulang kunci darurat baru (kunci lama hangus).
  Future<String> rotateRecoveryKey() async {
    final current = securityRecovery;
    if (current == null) throw Exception('Data pemulihan belum ada.');
    final plainKey = SecurityService.generateRecoveryKey();
    _data['security_recovery'] = current
        .copyWith(
          masterKeyHash: SecurityService.hashRecoveryKey(plainKey),
          failedAttempts: 0,
          lastUsedAt: DateTime.now().toIso8601String(),
          clearLockout: true,
        )
        .toMap();
    await _persist();
    notifyListeners();
    return plainKey;
  }

  Future<void> _registerRecoveryFailure() async {
    final current = securityRecovery;
    if (current == null) return;
    final attempts = current.failedAttempts + 1;
    String? lockUntil;
    if (attempts >= 5) {
      lockUntil =
          DateTime.now().add(const Duration(minutes: 30)).toIso8601String();
    } else if (attempts >= 3) {
      lockUntil =
          DateTime.now().add(const Duration(minutes: 1)).toIso8601String();
    }
    _data['security_recovery'] = current
        .copyWith(failedAttempts: attempts, lockedUntil: lockUntil)
        .toMap();
    await _persist();
    notifyListeners();
  }

  Future<void> clearRecoveryLockout() async {
    final current = securityRecovery;
    if (current == null) return;
    _data['security_recovery'] = current
        .copyWith(failedAttempts: 0, clearLockout: true)
        .toMap();
    await _persist();
    notifyListeners();
  }

  /// Cek kunci darurat; mengembalikan username owner bila cocok.
  Future<String> verifyRecoveryKeyOnly(String key) async {
    final rec = securityRecovery;
    if (rec == null) throw Exception('Perangkat ini belum punya Kunci Darurat.');
    if (rec.isLockedOut) {
      throw Exception(
          'Terkunci ${rec.remainingLockoutSeconds ~/ 60 + 1} menit lagi karena salah ${rec.failedAttempts}×.');
    }
    if (!SecurityService.verifyRecoveryKey(key, rec.masterKeyHash)) {
      await _registerRecoveryFailure();
      throw Exception('Kunci Darurat salah.');
    }
    final owner = users.where((u) => u.role == 'owner').firstOrNull;
    if (owner == null) throw Exception('Akun owner tidak ditemukan.');
    return owner.username;
  }

  /// Cek 2 jawaban pertanyaan kustom; mengembalikan username owner bila cocok.
  Future<String> verifyRecoveryAnswers(
      String answer1, String answer2) async {
    final rec = securityRecovery;
    if (rec == null) throw Exception('Perangkat ini belum punya pertanyaan.');
    if (rec.isLockedOut) {
      throw Exception(
          'Terkunci ${rec.remainingLockoutSeconds ~/ 60 + 1} menit lagi karena salah ${rec.failedAttempts}×.');
    }
    final pepper = SecurityService.devicePepper();
    if (pepper.isEmpty) {
      throw Exception(
          'Cookie perangkat hilang. Gunakan jalur Kunci Darurat, atau restore backup lalu login.');
    }
    if (rec.pepperId != SecurityService.pepperId(pepper)) {
      throw Exception(
          'Pertanyaan keamanan dibuat di perangkat lain. Gunakan jalur Kunci Darurat, lalu perbarui pertanyaan di Pengaturan.');
    }
    final ok1 = SecurityService.verifyAnswer(answer1, rec.answer1Hash, pepper);
    final ok2 = SecurityService.verifyAnswer(answer2, rec.answer2Hash, pepper);
    if (!ok1 || !ok2) {
      await _registerRecoveryFailure();
      throw Exception('Jawaban pertanyaan keamanan salah.');
    }
    final owner = users.where((u) => u.role == 'owner').firstOrNull;
    if (owner == null) throw Exception('Akun owner tidak ditemukan.');
    return owner.username;
  }

  /// Reset password owner setelah kunci/jawaban terverifikasi.
  Future<void> resetOwnerPasswordAfterRecovery(String newPassword) async {
    if (newPassword.length < 8) {
      throw Exception('Password baru minimal 8 karakter.');
    }
    final owner = users.where((u) => u.role == 'owner').firstOrNull;
    if (owner == null) throw Exception('Akun owner tidak ditemukan.');

    await SecurityService.provisionDevice();
    await updateUser(owner.copyWith(
      password: SecurityService.hashPassword(newPassword),
      mustChangeCredentials: false,
    ));
    await clearRecoveryLockout();
    await logActivity(
      action: 'auth',
      target: 'security',
      detail: 'Reset password owner via jalur pemulihan darurat',
      actorId: owner.id,
      actorName: owner.name,
      actorRole: owner.role,
    );
  }

  AppUser? authenticate(String username, String password) {
    if (loginLockoutSeconds > 0) {
      throw Exception(
          'Terlalu banyak percobaan. Tunggu ${(loginLockoutSeconds / 60).ceil()} menit lagi.');
    }
    final clean = username.trim().toLowerCase();
    final user = _authenticateUnchecked(clean, password);
    if (user == null) {
      _registerLoginFailure();
    } else {
      clearLoginFailures();
    }
    return user;
  }

  AppUser? _authenticateUnchecked(String clean, String password) {

    // Jika kredensial default 'owner' sudah tidak diizinkan (owner sudah ganti kredensial),
    // tolak total percobaan login dengan kredensial default
    if (clean == SecurityService.defaultUsername &&
        password == SecurityService.defaultPassword &&
        !canUseDefaultCredentials) {
      throw Exception(
          'Perangkat ini sudah terkonfigurasi. Kredensial default (owner/owner) dinonaktifkan.');
    }

    final found = users
        .where((u) => u.username.toLowerCase() == clean)
        .firstOrNull;
    if (found == null) return null;

    final stored = found.password;
    if (stored.isEmpty) {
      throw Exception(
          'Akun @${found.username} tidak punya password. Login pakai PIN, '
          'atau setel password lewat Owner.');
    }
    bool valid = false;
    if (stored.contains(r'$')) {
      valid = SecurityService.verifyPassword(password, stored);
      // Fallback: Akun bawaan 'owner' yang digenerate sebelum cookie/pepper dibuat
      if (!valid &&
          found.mustChangeCredentials &&
          password == SecurityService.defaultPassword) {
        valid = SecurityService.verifyPassword(password, stored, pepper: '');
      }
    } else {
      valid = (stored == password);
    }

    if (!valid) return null;
    return found;
  }

  // ------------------- ANTI TEBAK (RATE LIMIT) -------------------
  // Disimpan di meta supaya bertahan walau aplikasi ditutup: penebak tidak
  // bisa mengulang dengan me-restart.
  static const String _kFailCount = 'login_fail_count';
  static const String _kLockUntil = 'login_lock_until';

  /// Sisa detik kunci login (0 = tidak terkunci).
  int get loginLockoutSeconds {
    final until = DateTime.tryParse(readMeta(_kLockUntil) ?? '');
    if (until == null) return 0;
    final diff = until.difference(DateTime.now()).inSeconds;
    return diff > 0 ? diff : 0;
  }

  int get loginFailCount => int.tryParse(readMeta(_kFailCount) ?? '0') ?? 0;

  /// Kunci bertingkat: 5x salah = 1 menit, 10x = 10 menit, 15x = 30 menit.
  /// Hanya perangkat ini; login yang benar mereset hitungan.
  /// Ditulis sinkron ke memori supaya layar login langsung tahu statusnya,
  /// penyimpanan ke disk jalan di latar.
  void _registerLoginFailure() {
    final attempts = loginFailCount + 1;
    final minutes = attempts >= 15
        ? 30
        : attempts >= 10
            ? 10
            : attempts >= 5
                ? 1
                : 0;
    _setMeta(_kFailCount, '$attempts');
    if (minutes > 0) {
      _setMeta(_kLockUntil,
          DateTime.now().add(Duration(minutes: minutes)).toIso8601String());
    }
    unawaited(_persist());
  }

  void clearLoginFailures() {
    if (loginFailCount == 0 && loginLockoutSeconds == 0) return;
    _setMeta(_kFailCount, '0');
    _setMeta(_kLockUntil, '');
    unawaited(_persist());
  }

  void _setMeta(String key, String value) {
    final meta = _data['meta'];
    final map =
        meta is Map ? Map<String, dynamic>.from(meta) : <String, dynamic>{};
    map[key] = value;
    _data['meta'] = map;
  }

  /// Login cepat untuk kasir menggunakan PIN 6-digit.
  /// Pin di-hash dan dicocokkan dengan pin_hash tiap user.
  /// Hanya diizinkan untuk user dengan role non-owner (kasir / staff).
  AppUser? authenticateByPin(String pin) {
    if (loginLockoutSeconds > 0) return null;
    final clean = pin.trim();
    if (clean.length != 6) return null;
    if (!RegExp(r'^\d{6}$').hasMatch(clean)) return null;

    for (final u in users) {
      // Owner tetap login via username/password (keamanan lebih tinggi).
      if (u.role.toLowerCase() == 'owner') continue;
      final stored = u.pinHash;
      if (stored == null || stored.isEmpty) continue;
      if (SecurityService.verifyPassword(clean, stored)) {
        clearLoginFailures();
        return u;
      }
    }
    _registerLoginFailure();
    return null;
  }

  /// Versi async: hashing 20.000 putaran per akun dijalankan di isolate agar
  /// UI tidak freeze.
  Future<AppUser?> authenticateByPinAsync(String pin) async {
    if (loginLockoutSeconds > 0) {
      throw Exception(
          'Terlalu banyak percobaan. Tunggu ${(loginLockoutSeconds / 60).ceil()} menit lagi.');
    }
    final clean = pin.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(clean)) return null;
    final cands = users
        .where((u) =>
            u.role.toLowerCase() != 'owner' &&
            (u.pinHash ?? '').isNotEmpty)
        .toList();
    if (cands.isEmpty) return null;
    final pepper = SecurityService.devicePepper();
    final hashes = cands.map((u) => u.pinHash!).toList();
    final idx = await compute(_findPinMatch, [clean, pepper, ...hashes]);
    if (idx < 0) {
      _registerLoginFailure();
      return null;
    }
    clearLoginFailures();
    return cands[idx];
  }

  /// Set / ganti PIN kasir (6 digit). Dipanggil oleh Owner dari halaman Akun.
  Future<void> setUserPin({
    required String userId,
    required String pin,
    String? actorId,
    String? actorName,
    String? actorRole,
  }) async {
    _require(AppPermission.users);
    final clean = pin.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(clean)) {
      throw Exception('PIN harus tepat 6 digit angka.');
    }
    final target = users.where((u) => u.id == userId).firstOrNull;
    if (target == null) throw Exception('Akun tidak ditemukan.');
    if (target.role.toLowerCase() == 'owner') {
      throw Exception('Owner login dengan username & password, bukan PIN.');
    }
    final updated = target.copyWith(
      pinHash: SecurityService.hashPassword(clean),
    );
    await _mutate('users', updated.id, 'upsert', updated.toMap());
    await logActivity(
      action: 'update',
      target: 'user',
      detail: 'Mengatur PIN 6-digit untuk akun @${target.username}',
      actorId: actorId,
      actorName: actorName,
      actorRole: actorRole,
    );
  }

  /// Hapus PIN kasir.
  Future<void> clearUserPin(
    String userId, {
    String? actorId,
    String? actorName,
    String? actorRole,
  }) async {
    final target = users.where((u) => u.id == userId).firstOrNull;
    if (target == null) throw Exception('Akun tidak ditemukan.');
    final updated = target.copyWith(pinHash: '');
    await _mutate('users', updated.id, 'upsert', updated.toMap());
  }

  // ------------------- BACKUP & RESTORE -------------------
  String exportBackupJson({String? recoveryKey}) {
    final cleanData = Map<String, dynamic>.from(_data);
    cleanData.remove('sync_queue'); // Antrean lokal tidak perlu diekspor
    // Transaksi yang sudah diarsipkan bulan lalu ikut dibawa agar backup utuh.
    try {
      final dir = _file?.parent;
      if (dir != null && dir.existsSync()) {
        final archived = <dynamic>[];
        for (final f in dir
            .listSync()
            .whereType<File>()
            .where((f) => f.path.contains('dfresto_archive_'))) {
          final list = jsonDecode(utf8.decode(gzip.decode(f.readAsBytesSync())));
          if (list is List) archived.addAll(list);
        }
        if (archived.isNotEmpty) {
          cleanData['transactions'] = [
            ...?cleanData['transactions'] as List?,
            ...archived,
          ];
        }
      }
    } catch (_) {}

    // Sertakan cookie perangkat terverifikasi agar pepper password tetap cocok
    // di perangkat tujuan saat restore.
    final cookie = SecurityService.readDeviceCookie();
    if (cookie != null) {
      cleanData['_device_cookie'] = cookie;
    }

    return SecurityService.signBackup(cleanData, recoveryKey: recoveryKey);
  }

  /// Memulihkan seluruh isi backup (akun, menu, stok, transaksi, dan konfigurasi
  /// database termasuk endpoint Firebase). Mengembalikan ringkasan hasil restore
  /// agar layar Backup & Restore bisa menampilkannya ke user.
  Future<Map<String, dynamic>> importBackupJson(String rawJson,
      {String? recoveryKey}) async {
    final payload = SecurityService.verifyAndUnwrapBackup(rawJson,
        recoveryKey: recoveryKey);

    // Pulihkan cookie perangkat jika ada di backup (memastikan pepper cocok)
    if (payload.containsKey('_device_cookie') && payload['_device_cookie'] is Map) {
      final cookieMap = Map<String, dynamic>.from(payload['_device_cookie'] as Map);
      await SecurityService.restoreDeviceCookie(cookieMap);
      // Sinkronkan juga sebagai cookie resmi owner di metadata
      final meta = _data['meta'];
      final metaMap = meta is Map ? Map<String, dynamic>.from(meta) : <String, dynamic>{};
      metaMap['_owner_device_cookie'] = jsonEncode(cookieMap);
      _data['meta'] = metaMap;
    } else {
      await SecurityService.provisionDevice();
    }

    for (final col in [
      'users',
      'menus',
      'stock_items',
      'stock_history',
      'expenses',
      'transactions',
      'activity_logs',
      'security_recovery',
      'stock_pools',
    ]) {
      if (payload.containsKey(col)) {
        _data[col] = payload[col];
      }
    }

    // Config cloud (Firebase/local) juga diimpor jika ada di dalam backup
    if (payload.containsKey('config') && payload['config'] is Map) {
      _data['config'] = payload['config'];
    }

    _storageLocked = false;
    // Arsip bulanan lama dihapus: transaksi arsip sudah ikut di payload.
    try {
      final dir = (await _resolveDbFile()).parent;
      for (final f in dir
          .listSync()
          .whereType<File>()
          .where((f) => f.path.contains('dfresto_archive_'))) {
        f.deleteSync();
      }
    } catch (_) {}
    await _persist();
    notifyListeners();

    // Jika backup berisi endpoint Firebase yang aktif, restart timer auto-sync
    final cfg = config;
    if (cfg.isOnlineEnabled && cfg.autoSync) {
      _restartAutoSyncTimer();
    }

    final restoredCfg = FirebaseEndpointConfig.fromMap(
        Map<String, dynamic>.from(_data['config'] ?? {}));

    return {
      'users_count': (_data['users'] as List?)?.length ?? 0,
      'menus_count': (_data['menus'] as List?)?.length ?? 0,
      'stock_items_count': (_data['stock_items'] as List?)?.length ?? 0,
      'transactions_count': (_data['transactions'] as List?)?.length ?? 0,
      'expenses_count': (_data['expenses'] as List?)?.length ?? 0,
      'is_online': restoredCfg.isOnlineEnabled,
      'project_id': restoredCfg.projectId,
      'custom_endpoint': restoredCfg.customEndpoint,
    };
  }

  // ------------------- MENU ACTIONS -------------------
  void _validateMenu(MenuItemModel m) {
    // Validasi schema universal (hanya jika schema sudah di versi universal)
    final isUniversal = readMeta('schema_version') == DbSchemaVersion.universal.toString();
    if (!isUniversal) return;

    switch (m.stockMode) {
      case StockMode.direct:
        if (m.stockItemId == null || m.stockItemId!.isEmpty) {
          throw const FormatException('direct butuh stockItemId');
        }
        if (m.stockPoolId != null && m.stockPoolId!.isNotEmpty) {
          throw const FormatException('direct tidak boleh punya stockPoolId');
        }
        if (m.stock != null) {
          throw const FormatException('direct: stock harus null');
        }
        if (!stockItems.any((s) => s.id == m.stockItemId)) {
          throw const FormatException('stockItemId tidak ditemukan di inventaris');
        }
        break;

      case StockMode.pool:
        if (m.stockPoolId == null || m.stockPoolId!.isEmpty) {
          throw const FormatException('pool butuh stockPoolId');
        }
        if (m.stockItemId != null && m.stockItemId!.isNotEmpty) {
          throw const FormatException('pool tidak boleh punya stockItemId');
        }
        if (m.stock != null) {
          throw const FormatException('pool: stock harus null');
        }
        if (!stockPools.any((p) => p.id == m.stockPoolId)) {
          throw const FormatException('stockPoolId tidak ditemukan di stock pools');
        }
        break;

      case StockMode.recipe:
        throw UnimplementedError('Recipe belum didukung Fase 1');

      case StockMode.none:
        if ((m.stockItemId != null && m.stockItemId!.isNotEmpty) ||
            (m.stockPoolId != null && m.stockPoolId!.isNotEmpty)) {
          throw const FormatException('none tidak boleh punya link');
        }
        break;
    }
  }

  Future<void> saveMenu(MenuItemModel item, {String? actorId, String? actorName, String? actorRole}) async {
    _require(AppPermission.menu);
    _validateMenu(item);
    final payload = item.id.isEmpty
        ? item
            .copyWith(id: CodeGeneratorService.generateMenuId(category: item.category))
            .copyWith(createdAt: DateTime.now().toIso8601String())
        : item;
    final isNew = item.id.isEmpty;
    await _mutate('menus', payload.id, 'upsert', payload.toMap());
    await logActivity(
      action: isNew ? 'create' : 'update',
      target: 'menu',
      detail: isNew ? 'Menambah menu "${payload.name}" (Rp ${payload.price})' : 'Mengubah menu "${payload.name}" (Rp ${payload.price})',
      actorId: actorId,
      actorName: actorName,
      actorRole: actorRole,
    );
  }

  Future<void> deleteMenu(String id, {String? actorId, String? actorName, String? actorRole}) async {
    _require(AppPermission.menu);
    final m = menus.where((x) => x.id == id).firstOrNull;
    final name = m?.name ?? id;
    await _mutate('menus', id, 'delete', {'id': id});
    // Buang file fotonya supaya penyimpanan tidak bocor (file yatim).
    try {
      await MenuPhotoService.delete(id);
    } catch (_) {}
    await logActivity(
      action: 'delete',
      target: 'menu',
      detail: 'Menghapus menu "$name"',
      actorId: actorId,
      actorName: actorName,
      actorRole: actorRole,
    );
  }

  // ------------------- STOCK ACTIONS -------------------
  Future<void> saveStockItem(
    StockItemModel item, {
    String? actorId,
    String? actorName,
    String? actorRole,
  }) async {
    _require(AppPermission.stok);
    final isNew = item.id.isEmpty;
    final payload = isNew
        ? item
            .copyWith(id: CodeGeneratorService.generateStockId(category: item.category))
            .copyWith(createdAt: DateTime.now().toIso8601String())
        : item;
    await _mutate('stock_items', payload.id, 'upsert', payload.toMap());
    await logActivity(
      action: isNew ? 'create' : 'update',
      target: 'stock',
      detail: isNew
          ? 'Menambah bahan "${payload.name}" (Stok: ${payload.currentStock} ${payload.unit})'
          : 'Mengubah bahan "${payload.name}" (Stok: ${payload.currentStock} ${payload.unit})',
      actorId: actorId,
      actorName: actorName,
      actorRole: actorRole,
    );
  }

  Future<void> saveStockPool(StockPoolModel pool) async {
    _require(AppPermission.stok);
    final id = pool.id.isEmpty
        ? 'pool-${DateTime.now().microsecondsSinceEpoch}'
        : pool.id;
    await _mutate('stock_pools', id, 'upsert', pool.copyWith().toMap()
      ..['id'] = id);
  }

  /// Tambah stok grup dalam satuan beli (mis. +5 ekor = +40 potong).
  /// Sisa kemarin tidak dihapus, hanya ditambah.
  /// source: 'buy' (Beli Baru -> catat expense) atau 'warehouse' (Ambil Gudang -> potong stock item).
  Future<void> addPoolStock({
    required String poolId,
    required int units,
    String source = 'buy',
    int cost = 0,
    String? warehouseItemId,
    int warehouseItemQty = 0,
    AppUser? actor,
  }) async {
    _require(AppPermission.stok);
    final pool = stockPools.where((p) => p.id == poolId).firstOrNull;
    if (pool == null || units <= 0) return;
    final add = units * pool.perUnit;
    final now = DateTime.now().toIso8601String();

    if (source == 'warehouse' && warehouseItemId != null && warehouseItemId.isNotEmpty) {
      final stockItem = stockItems.where((s) => s.id == warehouseItemId).firstOrNull;
      if (stockItem == null) throw Exception('Bahan baku gudang tidak ditemukan');
      final deductQty = warehouseItemQty > 0 ? warehouseItemQty : units;
      if (stockItem.currentStock < deductQty) {
        throw Exception('Stok gudang ${stockItem.name} tidak cukup (sisa: ${stockItem.currentStock} ${stockItem.unit})');
      }
      final updatedStock = stockItem.copyWith(currentStock: stockItem.currentStock - deductQty);
      await _mutate('stock_items', stockItem.id, 'upsert', updatedStock.toMap());

      final history = StockHistoryModel(
        id: 'hist-${DateTime.now().microsecondsSinceEpoch}',
        stockItemId: stockItem.id,
        itemName: stockItem.name,
        unit: stockItem.unit,
        type: 'out',
        qty: deductQty,
        totalPrice: 0,
        notes: 'Konversi ke porsi pool: ${pool.name} (+$add porsi)',
        createdBy: actor?.name ?? 'Admin',
        createdAt: now,
      );
      await _mutate('stock_history', history.id, 'upsert', history.toMap());
    } else if (source == 'buy' && cost > 0) {
      await saveExpense(
        ExpenseModel(
          id: '',
          name: 'Belanja Porsi / Pool',
          date: now,
          amount: cost,
          description: 'Belanja stok ${pool.name} ($units ${pool.unit} = +$add porsi)',
          createdAt: now,
        ),
        autoNote: true,
        fromStock: true,
      );
    }

    await _mutate('stock_pools', pool.id, 'upsert',
        pool.copyWith(qty: pool.qty + add).toMap());
    await logActivity(
      action: 'pool_add',
      target: 'stock_pool',
      detail: '${pool.name}: +$units ${pool.unit} (+$add porsi, sumber: $source), sisa ${pool.qty + add}',
      actorId: actor?.id,
      actorName: actor?.name,
      actorRole: actor?.role,
    );
  }

  /// Hitung sisa nyata. Selisih dengan catatan sistem dicatat sebagai susut
  /// (negatif) atau lebih (positif). Jika susut (diff < 0), otomatis catat ExpenseModel
  /// kategori "Susut" dengan nominal kerugian (estimated/cost). Mengembalikan selisih.
  Future<int> reconcilePool({
    required String poolId,
    required int actualPortions,
    int unitCostPerPortion = 0,
    AppUser? actor,
  }) async {
    _require(AppPermission.stok);
    final pool = stockPools.where((p) => p.id == poolId).firstOrNull;
    if (pool == null) return 0;
    final diff = actualPortions - pool.qty;
    final now = DateTime.now().toIso8601String();

    await _mutate('stock_pools', pool.id, 'upsert',
        pool.copyWith(qty: actualPortions < 0 ? 0 : actualPortions).toMap());

    // Fix #8: Catat kerugian susut sebagai ExpenseModel kategori "Susut"
    if (diff < 0) {
      final lostQty = -diff;
      // Hitung nominal: gunakan unitCostPerPortion jika diberikan,
      // atau cari rata-rata harga beli bahan jika ada link ke StockItem,
      // atau fallback estimasi 0 jika belum diset.
      int lossAmount = lostQty * unitCostPerPortion;
      if (lossAmount <= 0 && pool.linkedItemId != null) {
        final linkedItem = stockItems.where((s) => s.id == pool.linkedItemId).firstOrNull;
        if (linkedItem != null && pool.perUnit > 0) {
          final costPerPorsi = (linkedItem.pricePerUnit / pool.perUnit).round();
          lossAmount = lostQty * costPerPorsi;
        }
      }

      if (lossAmount > 0) {
        await saveExpense(
          ExpenseModel(
            id: '',
            name: 'Susut / Rusak',
            category: 'Susut',
            date: now,
            amount: lossAmount,
            description: 'Susut ${pool.name}: $lostQty porsi hilang/rusak',
            createdAt: now,
          ),
          autoNote: true,
          fromStock: true,
        );
      }
    }

    await logActivity(
      action: 'pool_count',
      target: 'stock_pool',
      detail: '${pool.name}: sistem ${pool.qty}, hitung nyata $actualPortions, '
          'selisih $diff porsi${diff < 0 ? ' (susut/terbuang)' : ''}',
      actorId: actor?.id,
      actorName: actor?.name,
      actorRole: actor?.role,
    );
    return diff;
  }

  Future<void> deleteStockPool(String id) async {
    _require(AppPermission.stok);
    // Hapus relasi menu dulu
    final menusToUpdate = menus.where((m) => m.stockPoolId == id);
    for (final m in menusToUpdate) {
      await saveMenu(m.copyWith(clearStockPoolId: true, stockMode: StockMode.none));
    }
    await _mutate('stock_pools', id, 'delete', {'id': id});
  }

  Future<void> deleteStockItem(String id, {String? actorId, String? actorName, String? actorRole}) async {
    _require(AppPermission.stok);
    // Tolak jika ada menu yang masih terhubung ke item ini
    final referencedMenu = menus.where((m) => m.stockItemId == id).firstOrNull;
    if (referencedMenu != null) {
      throw FormatException(
          'Bahan ini masih dipakai oleh menu "${referencedMenu.name}". Ubah atau hapus menu tersebut terlebih dahulu.');
    }
    final s = stockItems.where((x) => x.id == id).firstOrNull;
    final name = s?.name ?? id;
    await _mutate('stock_items', id, 'delete', {'id': id});
    await logActivity(
      action: 'delete',
      target: 'stock',
      detail: 'Menghapus bahan baku "$name"',
      actorId: actorId,
      actorName: actorName,
      actorRole: actorRole,
    );
  }

  Future<void> recordStockMovement({
    required StockItemModel item,
    required String type,
    required int qty,
    required String notes,
    String? reason,
    required String createdBy,
    String? actorId,
    String? actorRole,
    bool autoExpense = true,
    int? unitPrice,
  }) async {
    _require(AppPermission.stok);
    final newQty =
        type == 'in' ? item.currentStock + qty : item.currentStock - qty;
    if (newQty < 0) throw Exception('Stok tidak cukup! Sisa: ${item.currentStock}');

    final updated = item.copyWith(currentStock: newQty);
    await _mutate('stock_items', item.id, 'upsert', updated.toMap());

    final now = DateTime.now().toIso8601String();
    // Harga satuan boleh diisi saat beli; default ke harga bahan.
    final totalPrice = type == 'in' ? (unitPrice ?? item.pricePerUnit) * qty : 0;
    final history = StockHistoryModel(
      id: 'hist-${DateTime.now().microsecondsSinceEpoch}',
      stockItemId: item.id,
      itemName: item.name,
      unit: item.unit,
      type: type,
      qty: qty,
      totalPrice: totalPrice,
      notes: notes,
      reason: reason,
      createdBy: createdBy,
      createdAt: now,
    );
    await _mutate('stock_history', history.id, 'upsert', history.toMap());
    await logActivity(
      action: 'update',
      target: 'stock',
      detail: type == 'in'
          ? 'Stok Masuk: +$qty ${item.unit} ${item.name} ($notes)'
          : 'Stok Keluar: -$qty ${item.unit} ${item.name} ($notes)',
      actorId: actorId,
      actorName: createdBy,
      actorRole: actorRole,
    );

    if (type == 'in' && autoExpense && totalPrice > 0) {
      await saveExpense(
        ExpenseModel(
          id: '',
          name: 'Pembelian Stok',
          date: now,
          amount: totalPrice,
          description: 'Beli ${item.name} ($qty ${item.unit}) — $notes',
          createdAt: now,
        ),
        autoNote: true,
        fromStock: true,
      );
    } else if (type == 'out' && autoExpense && item.pricePerUnit > 0) {
      // Fix #8: alasan keluar susut/rusak/kadaluarsa -> catat expense kerugian.
      // Pakai field reason bila ada; notes hanya cadangan untuk data lama.
      final lower = '${reason ?? ''} $notes'.toLowerCase();
      if (lower.contains('susut') || lower.contains('rusak') || lower.contains('kadaluarsa')) {
        final loss = item.pricePerUnit * qty;
        await saveExpense(
          ExpenseModel(
            id: '',
            name: 'Susut / Rusak',
            category: 'Susut',
            date: now,
            amount: loss,
            description: 'Susut ${item.name} ($qty ${item.unit}) — $notes',
            createdAt: now,
          ),
          autoNote: true,
          fromStock: true,
        );
      }
    }
  }

  // ------------------- EXPENSE ACTIONS -------------------
  Future<void> saveExpense(
    ExpenseModel expense, {
    bool autoNote = false,
    bool fromStock = false,
    String? actorId,
    String? actorName,
    String? actorRole,
  }) async {
    if (!fromStock) _require(AppPermission.operasional);
    final now = DateTime.now().toIso8601String();
    final isNew = expense.id.isEmpty;
    final payload = isNew
        ? expense.copyWith(
            id: 'exp-${DateTime.now().microsecondsSinceEpoch}',
            createdAt: now,
          )
        : expense;
    await _mutate('expenses', payload.id, 'upsert', payload.toMap());
    if (!autoNote) {
      await logActivity(
        action: isNew ? 'create' : 'update',
        target: 'expense',
        detail: isNew
            ? 'Mencatat biaya "${payload.name}" (Rp ${payload.amount}): ${payload.description}'
            : 'Mengubah biaya "${payload.name}" (Rp ${payload.amount})',
        actorId: actorId,
        actorName: actorName,
        actorRole: actorRole,
      );
    }
  }

  Future<void> deleteExpense(String id, {String? actorId, String? actorName, String? actorRole}) async {
    _require(AppPermission.operasional);
    final e = expenses.where((x) => x.id == id).firstOrNull;
    final name = e?.name ?? id;
    final amt = e?.amount ?? 0;
    await _mutate('expenses', id, 'delete', {'id': id});
    await logActivity(
      action: 'delete',
      target: 'expense',
      detail: 'Menghapus biaya "$name" (Rp $amt)',
      actorId: actorId,
      actorName: actorName,
      actorRole: actorRole,
    );
  }

  // ------------------- PESANAN DITAHAN (LOKAL) -------------------
  /// Simpan keranjang yang belum dibayar. Lokal saja: tahanan milik HP ini.
  Future<void> holdOrder({
    required String label,
    required List<OrderItemModel> items,
    required bool takeaway,
    required AppUser cashier,
  }) async {
    _require(AppPermission.pos);
    final list = (_data['held_orders'] as List?) ?? <dynamic>[];
    list.add(HeldOrderModel(
      id: 'hold-${DateTime.now().microsecondsSinceEpoch}',
      label: label.trim().isEmpty ? 'Tanpa label' : label.trim(),
      items: items,
      takeaway: takeaway,
      cashierId: cashier.id,
      cashierName: cashier.name.isNotEmpty ? cashier.name : cashier.username,
      createdAt: DateTime.now().toIso8601String(),
    ).toMap());
    _data['held_orders'] = list;
    await _persist();
    notifyListeners();
  }

  Future<void> deleteHeldOrder(String id) async {
    _require(AppPermission.pos);
    final list = (_data['held_orders'] as List?) ?? <dynamic>[];
    list.removeWhere((e) => e is Map && e['id'] == id);
    _data['held_orders'] = list;
    await _persist();
    notifyListeners();
  }

  // ------------------- SESI KAS (SHIFT) -------------------
  Future<ShiftModel> openShift({
    required AppUser cashier,
    required int openingCash,
  }) async {
    _require(AppPermission.pos);
    final shift = ShiftModel(
      id: 'shift-${DateTime.now().microsecondsSinceEpoch}',
      cashierId: cashier.id,
      cashierName: cashier.name.isNotEmpty ? cashier.name : cashier.username,
      openedAt: DateTime.now().toIso8601String(),
      openingCash: openingCash,
    );
    final list = (_data['shifts'] as List?) ?? <dynamic>[];
    list.add(shift.toMap());
    _data['shifts'] = list;
    await _persist();
    notifyListeners();
    await logActivity(
      action: 'shift_open',
      target: 'shift',
      detail: 'Buka sesi kas, modal awal Rp $openingCash',
      actorId: cashier.id,
      actorName: shift.cashierName,
      actorRole: cashier.role,
    );
    return shift;
  }

  /// Tutup sesi kas. Mengembalikan selisih kas (negatif = kurang).
  Future<int> closeShift({
    required ShiftModel shift,
    required AppUser cashier,
    required int closingCash,
  }) async {
    _require(AppPermission.pos);
    final expected = shift.openingCash + cashTotalSince(shift.openedAt);
    final diff = closingCash - expected;
    final list = (_data['shifts'] as List?) ?? <dynamic>[];
    final idx = list.indexWhere((e) => e is Map && e['id'] == shift.id);
    if (idx != -1) {
      list[idx] = shift
          .copyWith(
              closedAt: DateTime.now().toIso8601String(),
              closingCash: closingCash)
          .toMap();
      _data['shifts'] = list;
      await _persist();
      notifyListeners();
    }
    await logActivity(
      action: 'shift_close',
      target: 'shift',
      detail: 'Tutup sesi kas. Kas fisik Rp $closingCash, '
          'seharusnya Rp $expected, selisih Rp $diff',
      actorId: cashier.id,
      actorName: shift.cashierName,
      actorRole: cashier.role,
    );
    return diff;
  }

  /// Total tunai masuk sejak [since] (dasar hitung kas seharusnya).
  int cashTotalSince(String since) => transactions
      .where((t) => !t.voided && t.date.compareTo(since) >= 0)
      .where((t) => t.paymentMethod == 'Tunai')
      .fold(0, (s, t) => s + t.total);

  // ------------------- TRANSACTION ACTIONS -------------------
  Future<String> generateInvoice() async {
    final today = DateTime.now();
    final dateStr =
        '${today.year}${today.month.toString().padLeft(2, '0')}${today.day.toString().padLeft(2, '0')}';
    final countToday = transactions
        .where((t) => t.date.startsWith(
            '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}'))
        .length;
    return 'INV-$dateStr-${(countToday + 1).toString().padLeft(4, '0')}';
  }

  Future<TransactionModel> saveTransaction({
    required AppUser cashier,
    required List<OrderItemModel> cart,
    required int total,
    required int cashReceived,
    required String paymentMethod,
    required bool takeaway,
    int discount = 0,
  }) async {
    _require(AppPermission.pos);
    final now = DateTime.now().toIso8601String();
    // Jaga-jaga kalau sesi belum dibuka: bikin sesi implisit (modal 0) supaya
    // transaksi tidak hilang. Di layar POS, gate sesi tetap tampil lebih dulu.
    if (currentShift == null) {
      await openShift(cashier: cashier, openingCash: 0);
    }
    final invoice = await generateInvoice();

    final tx = TransactionModel(
      id: CodeGeneratorService.generateTransactionId(deviceShort: cashier.role == 'owner' ? 'OWN' : 'KSR'),
      invoice: invoice,
      userId: cashier.id,
      cashierName: cashier.name.isNotEmpty ? cashier.name : cashier.username,
      date: now,
      total: total,
      cashReceived: cashReceived,
      changeAmount:
          cashReceived - total > 0 ? cashReceived - total : 0,
      paymentMethod: paymentMethod,
      takeaway: takeaway,
      items: cart,
      synced: false,
      discount: discount > total ? total : discount,
    );

    // Fix #6: Validasi aggregate stok seluruh cart sebelum memotong apa pun
    final directNeeded = <String, int>{}; // stockItemId -> total qty
    final poolNeeded = <String, int>{};   // stockPoolId -> total qty

    for (final ci in cart) {
      final menu = menus.where((m) => m.id == ci.menuId).firstOrNull;
      if (menu == null || menu.stockMode == StockMode.none) continue;
      if (menu.stockMode == StockMode.direct && menu.stockItemId != null) {
        directNeeded[menu.stockItemId!] = (directNeeded[menu.stockItemId!] ?? 0) + ci.qty;
      } else if (menu.stockMode == StockMode.pool) {
        final pid = menu.stockPoolId ?? (stockPools.where((p) => p.name == (menu.stockGroup ?? '')).firstOrNull?.id);
        if (pid != null) {
          poolNeeded[pid] = (poolNeeded[pid] ?? 0) + ci.qty;
        }
      }
    }

    for (final entry in directNeeded.entries) {
      final item = stockItems.where((s) => s.id == entry.key).firstOrNull;
      final have = item?.currentStock ?? 0;
      if (have < entry.value) {
        throw InsufficientStock('Stok ${item?.name ?? "produk"} tidak cukup (butuh total ${entry.value}, sisa $have).');
      }
    }

    for (final entry in poolNeeded.entries) {
      final pool = stockPools.where((p) => p.id == entry.key).firstOrNull;
      final have = pool?.qty ?? 0;
      if (have < entry.value) {
        throw InsufficientStock('Stok grup ${pool?.name ?? "porsi"} tidak cukup (butuh total ${entry.value}, sisa $have).');
      }
    }

    // Fix #7: Atomic memory staging.
    // Seluruh validasi aggregate, potong stok, antrean sync, dan invoice dihitung dalam
    // memori murni. JIKA dan HANYA JIKA seluruh tahap berhasil 100%, commit ke file 1x.
    // Jika crash/exception di tengah loop: file storage tidak tersentuh (zero disk I/O),
    // state memori dipulihkan tanpa rollback rewrite file.
    final stockItemsBefore = { for (var e in stockItems) (e).id : (e).toMap() };
    final stockPoolsBefore = { for (var e in stockPools) (e).id : (e).toMap() };
    final menusBefore = { for (var e in menus) (e).id : (e).toMap() };
    final syncQueueLenBefore = ((_data['sync_queue'] as List?) ?? []).length;

    try {
      // Kurangi stok sesuai mode produk secara berurutan dalam staging memori
      for (final ci in cart) {
        final menu = menus.where((m) => m.id == ci.menuId).firstOrNull;
        if (menu == null || menu.stockMode == StockMode.none) continue;

        if (menu.stockMode == StockMode.direct) {
          if (menu.stockItemId != null) {
            final item = stockItems.where((s) => s.id == menu.stockItemId).firstOrNull;
            if (item == null || item.currentStock < ci.qty) {
              throw InsufficientStock('Stok ${menu.name} tidak cukup (sisa ${item?.currentStock ?? 0}).');
            }
            final newQty = item.currentStock - ci.qty;
            await _mutate('stock_items', item.id, 'upsert',
                item.copyWith(currentStock: newQty).toMap(), persist: false);
          } else if (menu.stock != null) {
            // Legacy fallback
            if (menu.stock! < ci.qty) {
              throw InsufficientStock('Stok ${menu.name} tidak cukup (sisa ${menu.stock}).');
            }
            final newStock = menu.stock! - ci.qty;
            await _mutate('menus', menu.id, 'upsert',
                menu.copyWith(stock: newStock).toMap(), persist: false);
          }
        } else if (menu.stockMode == StockMode.pool) {
          StockPoolModel? pool;
          if (menu.stockPoolId != null) {
            pool = stockPools.where((p) => p.id == menu.stockPoolId).firstOrNull;
          }
          if (pool == null) {
            assert(false, 'Integritas rusak: pool "${menu.stockPoolId}" tidak ditemukan');
            pool = stockPools.where((p) => p.name == (menu.stockGroup ?? '')).firstOrNull;
          }
          if (pool == null || pool.qty < ci.qty) {
            throw InsufficientStock('Stok grup ${pool?.name ?? menu.name} tidak cukup (sisa ${pool?.qty ?? 0}).');
          }
          final rest = pool.qty - ci.qty;
          await _mutate('stock_pools', pool.id, 'upsert',
              pool.copyWith(qty: rest).toMap(), persist: false);
        }
      }

      await _mutate('transactions', tx.id, 'upsert', tx.toMap(), persist: false);

      // Seluruh operasi valid: tulis ke persistent storage HANYA 1 KALI (Single Commit)
      await _persist();
      notifyListeners();

      await logActivity(
        action: 'create',
        target: 'transaction',
        detail: 'Transaksi #${tx.invoice} senilai Rp ${tx.total} (${tx.items.length} menu, ${tx.paymentMethod.toUpperCase()})',
        actorId: cashier.id,
        actorName: cashier.name.isNotEmpty ? cashier.name : cashier.username,
        actorRole: cashier.role,
      );
      return tx;
    } catch (e) {
      // Rollback memori tanpa disk I/O sama sekali:
      // Kembalikan objek yang terubah di memori, pangkas sync_queue yang tertambah
      _data['stock_items'] = stockItemsBefore.values.toList();
      _data['stock_pools'] = stockPoolsBefore.values.toList();
      _data['menus'] = menusBefore.values.toList();
      final currentQueue = (_data['sync_queue'] as List?) ?? [];
      if (currentQueue.length > syncQueueLenBefore) {
        _data['sync_queue'] = currentQueue.sublist(0, syncQueueLenBefore);
      }
      notifyListeners();
      rethrow;
    }
  }

  /// Batalkan transaksi (void): stok dikembalikan, omzet tidak dihitung.
  Future<void> voidTransaction({
    required String id,
    required String reason,
    required AppUser actor,
  }) async {
    // Samakan dengan tombol di struk: owner/manajer atau pemegang izin laporan.
    if (actor.role.toLowerCase() != 'owner' &&
        actor.role.toLowerCase() != 'manajer' &&
        !actor.hasPermission(AppPermission.laporan)) {
      throw Exception('Akun @${actor.username} tidak berhak membatalkan transaksi.');
    }
    final tx = transactions.where((t) => t.id == id).firstOrNull;
    if (tx == null) throw Exception('Transaksi tidak ditemukan.');
    if (tx.voided) throw Exception('Transaksi ini sudah dibatalkan.');

    // Kembalikan stok sesuai mode produk
    for (final ci in tx.items) {
      final menu = menus.where((m) => m.id == ci.menuId).firstOrNull;
      if (menu == null || menu.stockMode == StockMode.none) continue;

      if (menu.stockMode == StockMode.direct) {
        if (menu.stockItemId != null) {
          final item = stockItems.where((s) => s.id == menu.stockItemId).firstOrNull;
          if (item != null) {
            await _mutate('stock_items', item.id, 'upsert',
                item.copyWith(currentStock: item.currentStock + ci.qty).toMap());
          }
        } else if (menu.stock != null) {
          await _mutate('menus', menu.id, 'upsert',
              menu.copyWith(stock: menu.stock! + ci.qty).toMap());
        }
      } else if (menu.stockMode == StockMode.pool) {
        StockPoolModel? pool;
        if (menu.stockPoolId != null) {
          pool = stockPools.where((p) => p.id == menu.stockPoolId).firstOrNull;
        }
        if (pool == null) {
          assert(false, 'Integritas rusak: pool "${menu.stockPoolId}" tidak ditemukan');
          pool = stockPools.where((p) => p.name == (menu.stockGroup ?? '')).firstOrNull;
        }
        if (pool != null) {
          await _mutate('stock_pools', pool.id, 'upsert',
              pool.copyWith(qty: pool.qty + ci.qty).toMap());
        }
      }
    }

    await _mutate(
      'transactions',
      id,
      'upsert',
      tx
          .copyWith(
            voided: true,
            voidReason: reason,
            voidedBy: actor.name.isNotEmpty ? actor.name : actor.username,
            voidedAt: DateTime.now().toIso8601String(),
          )
          .toMap(),
    );
    await logActivity(
      action: 'void',
      target: 'transaction',
      detail: 'Void #${tx.invoice} (Rp ${tx.total}). Alasan: $reason',
      actorId: actor.id,
      actorName: actor.name.isNotEmpty ? actor.name : actor.username,
      actorRole: actor.role,
    );
  }

  /// Simpan langsung objek transaksi (dipakai oleh merge offline P2P)
  Future<void> saveTransactionDirect(TransactionModel tx) async {
    await _mutate('transactions', tx.id, 'upsert', tx.toMap());
  }

  // ------------------- CONFIG & SYNC -------------------
  Future<void> saveConfig(FirebaseEndpointConfig cfg) async {
    _require(AppPermission.syncConfig);
    _data['config'] = cfg.toMap();
    await _persist();
    notifyListeners();
    _restartAutoSyncTimer();

    if (cfg.isOnlineEnabled && cfg.autoSync && cfg.autoSyncAllowedNow) {
      unawaited(triggerSync(silent: true));
    }
  }

  void _restartAutoSyncTimer() {
    _syncTimer?.cancel();
    final cfg = config;
    if (!cfg.isOnlineEnabled || !cfg.autoSync) return;

    // Untuk auto: tiap N detik. Untuk scheduled: cek tiap 60 detik apakah sudah jam sepi.
    final interval = cfg.syncSchedule == 'scheduled'
        ? const Duration(seconds: 60)
        : Duration(seconds: cfg.syncIntervalSeconds);

    _syncTimer = Timer.periodic(interval, (_) {
      if (config.autoSyncAllowedNow) {
        triggerSync(silent: true);
      }
    });
  }

  Future<void> triggerSync({bool silent = false, bool force = false}) async {
    final cfg = config;
    if (!cfg.isOnlineEnabled || !cfg.hasValidEndpoint) return;
    if (!force && !cfg.autoSyncAllowedNow) return; // hormati jadwal user
    if (_isSyncing) return;

    _isSyncing = true;
    notifyListeners();

    try {
      final queue = syncQueue;
      if (queue.isNotEmpty) {
        for (final q in queue) {
          await _pushToCloud(q, cfg);
          final currentQueue = (_data['sync_queue'] as List?) ?? <dynamic>[];
          currentQueue.removeWhere((e) => e is Map && e['id'] == q.id);
          _data['sync_queue'] = currentQueue;
          await _persist();
        }
      }

      // Pull remote transactions & menus updates when connected
      await _pullFromCloud(cfg);

      final nowIso = DateTime.now().toIso8601String();
      final updatedCfg = cfg.copyWith(
        lastSyncAt: nowIso,
        lastSyncMessage: 'Tersinkronisasi ke Firebase (${queue.length} berkas)',
        lastScheduledSyncAt:
            cfg.syncSchedule == 'scheduled' ? nowIso : cfg.lastScheduledSyncAt,
      );
      _data['config'] = updatedCfg.toMap();
      await _persist();
    } catch (e) {
      if (!silent) rethrow;
      final updatedCfg = cfg.copyWith(
        lastSyncMessage: 'Koneksi gagal • ${_trimErr(e)}',
      );
      _data['config'] = updatedCfg.toMap();
      await _persist();
    } finally {
      _isSyncing = false;
      notifyListeners();
    }
  }

  String _trimErr(Object e) {
    final s = e.toString().replaceAll('Exception: ', '');
    return s.length > 60 ? '${s.substring(0, 60)}…' : s;
  }

  Future<void> testConnection(FirebaseEndpointConfig cfg) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 8);
    try {
      var url = Uri.parse(cfg.firestoreBaseUrl);
      if (cfg.apiKey.isNotEmpty) {
        url = url.replace(queryParameters: {'key': cfg.apiKey});
      }
      final req = await client.getUrl(url);
      final res = await req.close();
      if (res.statusCode >= 200 && res.statusCode < 500) {
        await res.drain();
        return;
      }
      throw Exception('HTTP ${res.statusCode}');
    } finally {
      client.close(force: true);
    }
  }

  Map<String, dynamic> _toFirestoreFields(Map<String, dynamic> data) {
    final fields = <String, dynamic>{};
    data.forEach((key, value) {
      if (value == null) return;
      if (key == 'id') return;
      if (value is int) {
        fields[key] = {'integerValue': value.toString()};
      } else if (value is double) {
        fields[key] = {'doubleValue': value};
      } else if (value is bool) {
        fields[key] = {'booleanValue': value};
      } else if (value is List) {
        fields[key] = {
          'arrayValue': {
            'values': value
                .map((e) => e is Map
                    ? {'mapValue': {'fields': _toFirestoreFields(Map<String, dynamic>.from(e))}}
                    : {'stringValue': e.toString()})
                .toList()
          }
        };
      } else if (value is Map) {
        fields[key] = {
          'mapValue':
              {'fields': _toFirestoreFields(Map<String, dynamic>.from(value))}
        };
      } else {
        fields[key] = {'stringValue': value.toString()};
      }
    });
    return fields;
  }

  dynamic _fromFirestoreValue(dynamic val) {
    if (val is! Map) return val;
    if (val.containsKey('integerValue')) {
      return int.tryParse(val['integerValue'].toString());
    }
    if (val.containsKey('doubleValue')) {
      return (val['doubleValue'] as num).toDouble();
    }
    if (val.containsKey('booleanValue')) return val['booleanValue'] as bool;
    if (val.containsKey('stringValue')) return val['stringValue'] as String;
    if (val.containsKey('arrayValue')) {
      final values = (val['arrayValue'] as Map?)?['values'];
      if (values is List) {
        return values.map((v) => _fromFirestoreValue(v)).toList();
      }
      return [];
    }
    if (val.containsKey('mapValue')) {
      final fields = (val['mapValue'] as Map?)?['fields'];
      if (fields is Map) return _fromFirestoreFields(Map<String, dynamic>.from(fields));
      return <String, dynamic>{};
    }
    return null;
  }

  Map<String, dynamic> _fromFirestoreFields(Map<String, dynamic> fields) {
    final out = <String, dynamic>{};
    fields.forEach((k, v) {
      out[k] = _fromFirestoreValue(v);
    });
    return out;
  }

  String _collectionPath(String col) {
    const map = {
      'users': 'users',
      'menus': 'menus',
      'stock_items': 'stock_items',
      'stock_history': 'stock_transaction_history',
      'expenses': 'expenses',
      'transactions': 'transactions',
      'activity_logs': 'activity_logs',
      'stock_pools': 'stock_pools',
    };
    return map[col] ?? col;
  }

  Future<void> _pushToCloud(
      SyncQueueItem item, FirebaseEndpointConfig cfg) async {
    // Kebijakan: jika connectedAt terpasang (user memilih tidak push data lama),
    // data operasional (transaksi, pengeluaran, mutasi stok, log) yang tanggalnya
    // lebih lama dari connectedAt TIDAK BOLEH dikirim ke Firebase.
    if (cfg.connectedAt != null) {
      final connDate = DateTime.tryParse(cfg.connectedAt!);
      if (connDate != null) {
        final itemDateStr = item.data['date'] ??
            item.data['created_at'] ??
            item.createdAt;
        final itemDate = DateTime.tryParse(itemDateStr.toString());
        if (itemDate != null && itemDate.isBefore(connDate)) {
          // Lewati tanpa dikirim ke cloud
          return;
        }
      }
    }
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      final col = _collectionPath(item.collection);
      final base = Uri.parse('${cfg.firestoreBaseUrl}/$col');
      final key = cfg.apiKey.isEmpty ? null : cfg.apiKey;

      if (item.action == 'delete') {
        var delUri = base.replace(path: '${base.path}/${item.docId}');
        if (key != null) delUri = delUri.replace(queryParameters: {'key': key});
        final req = await client.deleteUrl(delUri);
        final res = await req.close();
        await res.drain();
        return;
      }

      final docUri = base.replace(path: '${base.path}/${item.docId}');
      var patchUri = docUri;
      if (key != null) patchUri = patchUri.replace(queryParameters: {'key': key});
      final req = await client.patchUrl(patchUri);
      req.headers.contentType = ContentType.json;
      req.write(jsonEncode({'fields': _toFirestoreFields(item.data)}));
      final res = await req.close();
      await res.drain();
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw Exception('Gagal push ${item.collection} (HTTP ${res.statusCode})');
      }
    } finally {
      client.close(force: true);
    }
  }

  Future<void> _pullFromCloud(FirebaseEndpointConfig cfg) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      for (final col in ['menus', 'stock_items', 'transactions']) {
        final pathCol = _collectionPath(col);
        var uri = Uri.parse('${cfg.firestoreBaseUrl}/$pathCol?pageSize=200');
        if (cfg.apiKey.isNotEmpty) {
          uri = uri.replace(queryParameters: {
            'pageSize': '200',
            'key': cfg.apiKey,
          });
        }
        final req = await client.getUrl(uri);
        final res = await req.close();
        if (res.statusCode != 200) {
          await res.drain();
          continue;
        }
        final body = await res.transform(utf8.decoder).join();
        final decoded = jsonDecode(body);
        final docs = (decoded is Map ? decoded['documents'] : null) as List?;
        if (docs == null || docs.isEmpty) continue;

        final local = (_data[col] as List?) ?? <dynamic>[];
        final localIds = local
            .whereType<Map>()
            .map((e) => e['id']?.toString())
            .whereType<String>()
            .toSet();

        for (final doc in docs) {
          if (doc is! Map) continue;
          final name = doc['name']?.toString() ?? '';
          final docId = name.split('/').last;
          if (docId.isEmpty || localIds.contains(docId)) continue;
          final fields = doc['fields'];
          if (fields is! Map) continue;
          final item =
              _fromFirestoreFields(Map<String, dynamic>.from(fields));
          item['id'] = docId;
          local.add(item);
        }
        _data[col] = local;
      }
      await _persist();
    } finally {
      client.close(force: true);
    }
  }

  /// Bersihkan seluruh data staf lama & katalog lama saat menerima undangan baru.
  Future<void> prepareDeviceForStaffJoin() async {
    // HAPUS seluruh user, termasuk default owner, agar kasir tidak bisa membuat akun baru
    _data['users'] = <dynamic>[];

    _data['menus'] = <dynamic>[];
    _data['stock_items'] = <dynamic>[];
    _data['stock_history'] = <dynamic>[];
    _data['expenses'] = <dynamic>[];
    _data['transactions'] = <dynamic>[];
    _data['sync_queue'] = <dynamic>[];

    await _persist();
    notifyListeners();
  }

  Future<void> resetAllData() async {
    _syncTimer?.cancel();
    _storageLocked = false;
    _data = {};
    _isInitialized = false;
    _file = null;
    await initialize();
  }

  /// Hapus permanen seluruh file database dan cookie perangkat dari disk,
  /// lalu inisialisasi ulang ke kondisi awal pabrik (fresh install).
  Future<void> wipeAllLocalData() async {
    _syncTimer?.cancel();
    _storageLocked = false;
    _data = {};
    _isInitialized = false;
    final file = await _resolveDbFile();
    if (file.existsSync()) {
      try {
        file.deleteSync();
      } catch (_) {}
    }
    _file = null;
    final cookieFile = File(SecurityService.deviceCookiePath);
    if (cookieFile.existsSync()) {
      try {
        cookieFile.deleteSync();
      } catch (_) {}
    }
    await initialize();
    notifyListeners();
  }
}

int _findPinMatch(List<String> args) {
  for (var i = 2; i < args.length; i++) {
    if (SecurityService.verifyPassword(args[0], args[i], pepper: args[1])) {
      return i - 2;
    }
  }
  return -1;
}
