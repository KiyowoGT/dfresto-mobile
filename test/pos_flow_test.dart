import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:dfresto_mobile/models/models.dart';
import 'package:dfresto_mobile/services/local_db_service.dart';
import 'package:dfresto_mobile/services/security_service.dart';

const _owner = AppUser(
  id: 'u1',
  username: 'owner',
  password: 'x',
  name: 'Owner',
  role: 'owner',
  permissions: AppPermission.all,
  mustChangeCredentials: false,
  createdAt: '2026-01-01',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('dfresto_pos_flow_');
    LocalDbService.overrideBaseDir = dir.path;
    SecurityService.overrideDirectory = dir.path;
    await LocalDbService.instance.resetAllData();
    await LocalDbService.instance.initialize();
    await LocalDbService.instance.openShift(cashier: _owner, openingCash: 100000);
    await LocalDbService.instance.saveStockItem(const StockItemModel(
      id: 'si_ayam',
      name: 'Ayam',
      category: 'Makanan',
      unit: 'porsi',
      minStock: 2,
      currentStock: 10,
      pricePerUnit: 15000,
      createdAt: '2026-01-01',
    ));
    await LocalDbService.instance.saveMenu(const MenuItemModel(
      id: 'm1',
      name: 'Ayam',
      price: 20000,
      category: 'Makanan',
      stockMode: StockMode.direct,
      stockItemId: 'si_ayam',
      createdAt: '2026-01-01',
    ));
  });

  tearDown(() {
    LocalDbService.overrideBaseDir = null;
    SecurityService.overrideDirectory = null;
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  test('pesanan ditahan tersimpan dan bisa dibuka lagi', () async {
    final db = LocalDbService.instance;
    await db.holdOrder(
      label: 'Meja 4',
      items: const [
        OrderItemModel(menuId: 'm1', name: 'Ayam', price: 20000, qty: 2),
      ],
      takeaway: false,
      cashier: _owner,
    );
    final held = db.heldOrders.single;
    expect(held.label, 'Meja 4');
    expect(held.totalItem, 2);
    expect(held.subtotal, 40000);
    // Tahanan tidak mengurangi stok sebelum dibayar.
    expect(db.effectiveStockOf(db.menus.single), 10);
    await db.deleteHeldOrder(held.id);
    expect(db.heldOrders, isEmpty);
  });

  test('diskon memotong total transaksi', () async {
    final db = LocalDbService.instance;
    final tx = await db.saveTransaction(
      cashier: _owner,
      cart: const [
        OrderItemModel(menuId: 'm1', name: 'Ayam', price: 20000, qty: 2),
      ],
      total: 40000,
      cashReceived: 40000,
      paymentMethod: 'Tunai',
      takeaway: false,
      discount: 5000,
    );
    expect(tx.discount, 5000);
    expect(db.transactions.single.discount, 5000);
  });

  test('void mengembalikan stok dan menandai transaksi', () async {
    final db = LocalDbService.instance;
    final tx = await db.saveTransaction(
      cashier: _owner,
      cart: const [
        OrderItemModel(menuId: 'm1', name: 'Ayam', price: 20000, qty: 3),
      ],
      total: 60000,
      cashReceived: 60000,
      paymentMethod: 'Tunai',
      takeaway: false,
    );
    expect(db.effectiveStockOf(db.menus.single), 7);
    await db.voidTransaction(id: tx.id, reason: 'salah input', actor: _owner);
    final saved = db.transactions.single;
    expect(saved.voided, isTrue);
    expect(saved.voidReason, 'salah input');
    expect(db.effectiveStockOf(db.menus.single), 10);
  });

  test('tutup kas menghitung selisih terhadap tunai sesi', () async {
    final db = LocalDbService.instance;
    await db.saveTransaction(
      cashier: _owner,
      cart: const [
        OrderItemModel(menuId: 'm1', name: 'Ayam', price: 20000, qty: 1),
      ],
      total: 20000,
      cashReceived: 20000,
      paymentMethod: 'Tunai',
      takeaway: false,
    );
    final shift = db.currentShift!;
    // Seharusnya 120.000; kas fisik hanya 115.000 -> kurang 5.000.
    final diff = await db.closeShift(
      shift: shift,
      cashier: _owner,
      closingCash: 115000,
    );
    expect(diff, -5000);
    expect(db.currentShift, isNull);
  });

  test('transaksi ditolak bila stok tidak cukup (tidak oversell)', () async {
    final db = LocalDbService.instance;
    expect(
      () => db.saveTransaction(
        cashier: _owner,
        cart: const [
          OrderItemModel(menuId: 'm1', name: 'Ayam', price: 20000, qty: 11),
        ],
        total: 220000,
        cashReceived: 220000,
        paymentMethod: 'Tunai',
        takeaway: false,
      ),
      throwsA(isA<Exception>()),
    );
    expect(db.effectiveStockOf(db.menus.single), 10);
  });

  test('tambah stok per ekor menambah ke sisa kemarin; hitung sisa catat susut',
      () async {
    final db = LocalDbService.instance;
    await db.saveStockPool(const StockPoolModel(
        id: 'p1', name: 'Ayam', qty: 6, unit: 'ekor', perUnit: 8));
    // Sisa kemarin 6 potong, beli 5 ekor -> 6 + 40 = 46.
    await db.addPoolStock(poolId: 'p1', units: 5, actor: _owner);
    expect(db.stockPools.single.qty, 46);
    // Sistem catat 46, nyata cuma 40 -> susut 6.
    final diff =
        await db.reconcilePool(poolId: 'p1', actualPortions: 40, actor: _owner);
    expect(diff, -6);
    expect(db.stockPools.single.qty, 40);
  });
}
