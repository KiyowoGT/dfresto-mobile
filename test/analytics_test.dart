import 'test_storage_helper.dart';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dfresto_mobile/models/models.dart';
import 'package:dfresto_mobile/screens/analytics_screen.dart';
import 'package:dfresto_mobile/services/auth_service.dart';
import 'package:dfresto_mobile/services/local_db_service.dart';
import 'package:dfresto_mobile/theme/app_theme.dart';

void main() {
  final storage = TestStorage();
  setUp(() => storage.setUp());
  tearDown(() => storage.tearDown());

    
  
  
  testWidgets('AnalyticsScreen menampilkan KPI, breakdown biaya, dan menu',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final db = LocalDbService.instance;

    await tester.runAsync(() async {
      final user = db.authenticate('owner', 'owner')!;
      AuthService.instance.login(user);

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
      await db.saveTransaction(
        cashier: user,
        cart: [
          OrderItemModel(
              menuId: menu.id, name: menu.name, price: menu.price, qty: 2)
        ],
        total: menu.price * 2,
        cashReceived: 50000,
        paymentMethod: 'cash',
        takeaway: false,
      );

      final now = DateTime.now().toIso8601String();
      await db.saveExpense(
        ExpenseModel(
          id: '',
          name: 'Listrik & Air Toko',
          date: now,
          amount: 50000,
          description: 'Tagihan bulan ini',
          createdAt: now,
        ),
      );
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(),
        home: const AnalyticsScreen(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Estimasi Laba Bersih Periode Ini'), findsOneWidget);
    expect(find.text('Pemasukan (Omzet)'), findsOneWidget);
    expect(find.text('Total Pengeluaran'), findsOneWidget);
    expect(find.text('Nilai Aset Stok Bahan'), findsOneWidget);
    expect(find.text('Rincian Komposisi Pengeluaran'), findsOneWidget);
    expect(find.text('Grafik Pendapatan vs Pengeluaran'), findsOneWidget);
    expect(find.text('Performa Penjualan & Menu Terlaris'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Listrik & Air Toko'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Listrik & Air Toko'), findsOneWidget);
  });
}
