import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dfresto_mobile/main.dart';
import 'package:dfresto_mobile/models/models.dart';
import 'package:dfresto_mobile/screens/dashboard_screen.dart';
import 'package:dfresto_mobile/screens/inventory_screen.dart';
import 'package:dfresto_mobile/services/auth_service.dart';
import 'package:dfresto_mobile/services/business_preset_service.dart';
import 'package:dfresto_mobile/services/local_db_service.dart';
import 'package:dfresto_mobile/services/security_service.dart';

/// Navigasi: tombol kembali dari Kasir harus benar-benar pindah ke Beranda,
/// dan pintasan dasbor harus sampai ke tab yang dituju.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('dfresto_nav_test_');
    LocalDbService.overrideBaseDir = tempDir.path;
    SecurityService.overrideDirectory = tempDir.path;
    await LocalDbService.instance.resetAllData();
    await LocalDbService.instance.initialize();

    final db = LocalDbService.instance;
    final owner = db.users.firstWhere((u) => u.id == 'user-owner-default');
    await db.updateUser(owner.copyWith(mustChangeCredentials: false));
    await BusinessPresetService.instance.applyBusinessType(BusinessType.fnb);
    AuthService.instance.login(db.users.firstWhere((u) => u.id == owner.id));
  });

  tearDown(() async {
    await Future<void>.delayed(const Duration(milliseconds: 80));
    LocalDbService.overrideBaseDir = null;
    SecurityService.overrideDirectory = null;
    AuthService.instance.logout();
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });

  testWidgets('T-N1: tombol kembali di Kasir membuka Beranda', (tester) async {
    await tester.pumpWidget(const DFrestoMobileApp());
    await tester.pump();

    // Masuk ke tab Kasir lewat bottom nav
    await tester.tap(find.text('Kasir').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // Mode kasir = layar penuh, tanpa same-origin nav bar
    expect(find.byType(NavigationBar), findsNothing);

    // Tekan panah kembali
    expect(find.byTooltip('Kembali ke Beranda'), findsOneWidget);
    await tester.tap(find.byTooltip('Kembali ke Beranda'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // Harus berada di Beranda: nav bar muncul lagi, judul AppBar Beranda
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(DashboardScreen), findsOneWidget);
  });

  testWidgets('T-N2: pintasan dasbor membuka tab inventaris', (tester) async {
    await tester.pumpWidget(const DFrestoMobileApp());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // Kartu "Stok Bahan" di dasbor memakai rute inventaris
    final stok = find.text('Stok Bahan');
    expect(stok, findsOneWidget);
    await tester.tap(stok);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(DashboardScreen), findsNothing);
    expect(find.byType(InventoryScreen), findsOneWidget);
  });
}
