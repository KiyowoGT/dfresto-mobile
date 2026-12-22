import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:dfresto_mobile/models/models.dart';
import 'package:dfresto_mobile/services/local_db_service.dart';
import 'package:dfresto_mobile/services/offline_sync_service.dart';
import 'package:dfresto_mobile/services/security_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('dfresto_offline_sync_test_');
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

  test('Penyelarasan katalog berbasis ID produk: update nama, tambah baru, hapus yang ditarik, dan lindungi riwayat transaksi', () async {
    final db = LocalDbService.instance;

    // 1. Kasir di Device 2 sudah punya:
    // - Menu 1 (ID: MNU-MKN-01, nama: 'ayam')
    // - Menu 2 (ID: MNU-MNM-02, nama: 'Es Teh')
    await db.saveStockItem(StockItemModel(
      id: 'STK-AYAM',
      name: 'ayam',
      category: 'Makanan',
      unit: 'porsi',
      minStock: 2,
      currentStock: 20,
      pricePerUnit: 10000,
      createdAt: DateTime.now().toIso8601String(),
    ));
    await db.saveStockItem(StockItemModel(
      id: 'STK-ESTEH',
      name: 'Es Teh',
      category: 'Minuman',
      unit: 'porsi',
      minStock: 5,
      currentStock: 50,
      pricePerUnit: 2000,
      createdAt: DateTime.now().toIso8601String(),
    ));
    final m1 = MenuItemModel(
      id: 'MNU-MKN-01',
      name: 'ayam',
      price: 15000,
      category: 'Makanan',
      stockMode: StockMode.direct,
      stockItemId: 'STK-AYAM',
      createdAt: DateTime.now().toIso8601String(),
    );
    final m2 = MenuItemModel(
      id: 'MNU-MNM-02',
      name: 'Es Teh',
      price: 5000,
      category: 'Minuman',
      stockMode: StockMode.direct,
      stockItemId: 'STK-ESTEH',
      createdAt: DateTime.now().toIso8601String(),
    );
    await db.saveMenu(m1);
    await db.saveMenu(m2);

    // Kasir melakukan transaksi menjual Menu 2 (Es Teh)
    final cashier = db.users.first;
    await db.saveTransaction(
      cashier: cashier,
      cart: [
        OrderItemModel(
          menuId: m2.id,
          name: m2.name,
          price: m2.price,
          qty: 2,
        ),
      ],
      total: 10000,
      cashReceived: 10000,
      paymentMethod: 'cash',
      takeaway: false,
    );

    expect(db.transactions.length, 1);
    expect(db.transactions.first.items.first.name, 'Es Teh');

    // 2. Sekarang Owner (Device 1) mengirim paket baru:
    // - Menu 1 (ID sama: MNU-MKN-01) tapi nama diubah jadi 'Ayam Goreng Lengkuas' & harga naik jadi 18000
    // - Menu 2 (ID: MNU-MNM-02) SUDAH TIDAK ADA (Dihapus oleh Owner)
    // - Menu 3 (ID: MNU-SNK-03) BARU ditambahkan
    final incomingM1 = MenuItemModel(
      id: 'MNU-MKN-01',
      name: 'Ayam Goreng Lengkuas',
      price: 18000,
      category: 'Makanan',
      stockMode: StockMode.none,
      createdAt: DateTime.now().toIso8601String(),
    );
    final incomingM3 = MenuItemModel(
      id: 'MNU-SNK-03',
      name: 'Tahu Goreng',
      price: 8000,
      category: 'Snack',
      stockMode: StockMode.none,
      createdAt: DateTime.now().toIso8601String(),
    );

    final checkResult = SyncPacketCheckResult(
      isOwnerMatched: true,
      isUserMatched: true,
      incomingUserId: cashier.id,
      incomingUsername: cashier.username,
      incomingOwnerId: 'owner-secret-123',
      incomingMenus: [incomingM1, incomingM3],
      incomingStocks: [],
    );

    // Terapkan sinkronisasi ke Kasir
    await OfflineSyncService.applyCatalogSync(checkResult, wipeOldAccountData: false);

    // 3. Verifikasi hasil rekonsiliasi:
    // Menu aktif sekarang harus ada 2: MNU-MKN-01 dan MNU-SNK-03
    expect(db.menus.length, 2);

    // MNU-MKN-01 namanya terupdate menjadi 'Ayam Goreng Lengkuas' (bukan dobel/bukan terhapus)
    final updatedM1 = db.menus.firstWhere((m) => m.id == 'MNU-MKN-01');
    expect(updatedM1.name, 'Ayam Goreng Lengkuas');
    expect(updatedM1.price, 18000);

    // Menu 2 (Es Teh) sudah terhapus dari katalog aktif
    expect(db.menus.any((m) => m.id == 'MNU-MNM-02'), isFalse);

    // Menu 3 (Tahu Goreng) sukses masuk
    expect(db.menus.any((m) => m.id == 'MNU-SNK-03'), isTrue);

    // 4. KUNCI UTAMA: Transaksi masa lalu TIDAK BOLEH RUSAK ATAU HILANG
    expect(db.transactions.length, 1);
    expect(db.transactions.first.items.first.name, 'Es Teh');
    expect(db.transactions.first.total, 10000);
  });

  test('Owner menggabungkan transaksi dari multi-kasir tanpa saling timpa', () async {
    final db = LocalDbService.instance;
    expect(db.transactions.length, 0);

    // Kasir 1 mengirim transaksi TRX-D2-001
    final tx1 = TransactionModel(
      id: 'TRX-D2-001',
      invoice: 'INV-001',
      userId: 'USR-KSR-01',
      cashierName: 'Kasir 1',
      date: DateTime.now().toIso8601String(),
      total: 50000,
      cashReceived: 50000,
      changeAmount: 0,
      paymentMethod: 'cash',
      takeaway: false,
      items: [],
      synced: false,
    );

    // Kasir 2 mengirim transaksi TRX-D3-002
    final tx2 = TransactionModel(
      id: 'TRX-D3-002',
      invoice: 'INV-002',
      userId: 'USR-KSR-02',
      cashierName: 'Kasir 2',
      date: DateTime.now().toIso8601String(),
      total: 75000,
      cashReceived: 100000,
      changeAmount: 25000,
      paymentMethod: 'cash',
      takeaway: false,
      items: [],
      synced: false,
    );

    await db.saveTransactionDirect(tx1);
    await db.saveTransactionDirect(tx2);

    // Keduanya bergabung utuh di pembukuan Owner
    expect(db.transactions.length, 2);
    expect(db.transactions.any((t) => t.id == 'TRX-D2-001'), isTrue);
    expect(db.transactions.any((t) => t.id == 'TRX-D3-002'), isTrue);
  });
}
