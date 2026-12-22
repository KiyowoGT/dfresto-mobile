import 'package:flutter_test/flutter_test.dart';

import 'package:dfresto_mobile/models/models.dart';
import 'package:dfresto_mobile/services/auth_service.dart';
import 'package:dfresto_mobile/services/local_db_service.dart';

import 'test_storage_helper.dart';

void main() {
  final storage = TestStorage();
  setUp(() => storage.setUp());
  tearDown(() => storage.tearDown());

  test('kebijakan cutoff: data lama sebelum connectedAt tidak dikirim ke Firebase',
      () async {
    final db = LocalDbService.instance;
    final owner = db.authenticate('owner', 'owner')!;
    AuthService.instance.login(owner);

    // 1. Buat transaksi lama saat offline (2 jam yang lalu)
    final pastDate =
        DateTime.now().subtract(const Duration(hours: 2)).toIso8601String();
    if (db.menus.isEmpty) {
      await db.saveStockItem(StockItemModel(
        id: 'stk-ayam-uji',
        name: 'Ayam Uji',
        category: 'Makanan',
        unit: 'porsi',
        minStock: 2,
        currentStock: 50,
        pricePerUnit: 10000,
        createdAt: DateTime.now().toIso8601String(),
      ));
      await db.saveMenu(MenuItemModel(
        id: 'menu-test-1',
        name: 'Ayam Uji',
        price: 15000,
        category: 'Makanan',
        stockMode: StockMode.direct,
        stockItemId: 'stk-ayam-uji',
        createdAt: DateTime.now().toIso8601String(),
      ));
    }
    final menu = db.menus.first;
    final rawTx = await db.saveTransaction(
      cashier: owner,
      cart: [
        OrderItemModel(
            menuId: menu.id, name: menu.name, price: menu.price, qty: 2)
      ],
      total: 30000,
      cashReceived: 50000,
      paymentMethod: 'cash',
      takeaway: false,
    );
    final oldTx = rawTx;
    // Simpan data lama dengan tanggal 2 jam lalu
    await db.saveExpense(
      ExpenseModel(
        id: 'exp-old-1',
        name: 'Belanja Galon',
        date: pastDate,
        amount: 20000,
        description: 'Beli saat offline',
        createdAt: pastDate,
      ),
    );
    expect(db.hasLocalOperationalData, isTrue);

    // 2. Sekarang user menghubungkan Firebase & memilih "Tidak Usah (Hanya Data Baru)"
    final connectionTime = DateTime.now().toIso8601String();
    final cfg = FirebaseEndpointConfig(
      isOnlineEnabled: true,
      autoSync: false,
      projectId: 'studio-test-cut',
      apiKey: 'test-key',
      connectedAt: connectionTime, // CUTOFF AKTIF
      syncSchedule: 'manual',
    );
    await db.saveConfig(cfg);
    await db.purgeOldOperationalQueue(DateTime.parse(connectionTime));

    // Antrean transaksi lama harus sudah bersih
    final oldInQueue = db.syncQueue
        .where((q) => q.collection == 'transactions' && q.docId == oldTx.id);
    expect(oldInQueue.isEmpty, isTrue);

    // 3. Buat transaksi baru setelah cutoff
    final newTx = await db.saveTransaction(
      cashier: owner,
      cart: [
        OrderItemModel(
            menuId: menu.id, name: menu.name, price: menu.price, qty: 1)
      ],
      total: menu.price,
      cashReceived: 20000,
      paymentMethod: 'cash',
      takeaway: false,
    );

    // Transaksi baru masuk ke antrean sync
    final newInQueue = db.syncQueue
        .where((q) => q.collection == 'transactions' && q.docId == newTx.id);
    expect(newInQueue.isNotEmpty, isTrue);
  });

  test('jadwal sync: mode scheduled & manual menyimpan data di lokal tanpa auto-push siang hari',
      () async {
    final cfgScheduled = const FirebaseEndpointConfig(
      isOnlineEnabled: true,
      autoSync: true,
      projectId: 'studio-test-schedule',
      syncSchedule: 'scheduled',
      scheduledSyncHour: 23, // Jam 23:00 malam
    );

    // Jika saat ini bukan jam 23:00, autoSyncAllowedNow harus false
    final now = DateTime.now();
    if (now.hour != 23) {
      expect(cfgScheduled.autoSyncAllowedNow, isFalse);
    }

    final cfgManual = const FirebaseEndpointConfig(
      isOnlineEnabled: true,
      autoSync: true,
      projectId: 'studio-test-schedule',
      syncSchedule: 'manual',
    );
    // Mode manual tidak pernah auto-push
    expect(cfgManual.autoSyncAllowedNow, isFalse);

    final cfgRealtime = const FirebaseEndpointConfig(
      isOnlineEnabled: true,
      autoSync: true,
      projectId: 'studio-test-schedule',
      syncSchedule: 'auto',
    );
    // Mode realtime boleh auto-push
    expect(cfgRealtime.autoSyncAllowedNow, isTrue);
  });
}
