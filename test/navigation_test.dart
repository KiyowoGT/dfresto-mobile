import 'test_storage_helper.dart';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dfresto_mobile/main.dart';
import 'package:dfresto_mobile/models/business_type.dart';
import 'package:dfresto_mobile/services/auth_service.dart';
import 'package:dfresto_mobile/services/business_preset_service.dart';
import 'package:dfresto_mobile/services/local_db_service.dart';

void main() {
  final storage = TestStorage();
  setUp(() => storage.setUp());
  tearDown(() => storage.tearDown());

    
  
  
  Future<void> login(WidgetTester tester, {bool provisioned = true}) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    // Tandai jenis usaha sudah dipilih agar dialog "Update Baru" tidak
    // menutupi UI yang sedang diuji.
    await tester.runAsync(
        () => BusinessPresetService.instance.applyBusinessType(BusinessType.fnb));
    await tester.pumpWidget(const DFrestoMobileApp());
    await tester.pumpAndSettle();

    final db = LocalDbService.instance;
    var user = db.authenticate('owner', 'owner')!;
    if (provisioned) {
      await tester.runAsync(() async {
        await db.updateOwnCredentialsAndUnlock(
          id: user.id,
          newUsername: 'owner_resmi',
          newPassword: 'PasswordResmi123',
        );
      });
      user = db.authenticate('owner_resmi', 'PasswordResmi123')!;
    }
    AuthService.instance.login(user);
    await tester.pumpAndSettle();
  }

  testWidgets('login screen hanya menampilkan tombol Import Backup',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(const DFrestoMobileApp());
    await tester.pumpAndSettle();

    expect(find.text('Pulihkan Data'), findsOneWidget);
    expect(find.text('Lupa Username / Password? Bantuan Akses'), findsOneWidget);
    expect(find.text('DB Lokal'), findsNothing);
    expect(find.text('Cloud Firebase'), findsNothing);
  });

  testWidgets('beranda memuat menu pintas cepat dan role badge',
      (tester) async {
    await login(tester);

    expect(find.text('Beranda'), findsWidgets);
    expect(find.text('Menu Pintas Cepat'), findsOneWidget);
    expect(find.text('Kasir (POS)'), findsWidgets);
    expect(find.text('Pengaturan'), findsWidgets);
  });

  testWidgets('owner default langsung dikunci di OnboardingCredentialsScreen',
      (tester) async {
    await login(tester, provisioned: false);

    expect(find.text('Amankan Akun Owner Resto'), findsOneWidget);
    expect(find.text('1. Buat Username & Password Baru'), findsOneWidget);
    expect(find.text('Beranda'), findsNothing);
  });

  testWidgets('halaman Pengaturan memuat backup, database, dan logout',
      (tester) async {
    await login(tester);

    await tester.tap(find.text('Pengaturan').last);
    await tester.pumpAndSettle();

    expect(find.text('Ganti Password Akun Saya'), findsOneWidget);
    expect(find.text('Atur Database & Endpoint Firebase'), findsOneWidget);

    // Daftar Pengaturan panjang; gulir untuk menjangkau bagian bawah.
    final scrollable = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(
      find.text('Cadangkan Data Toko (Backup .zip)'),
      300,
      scrollable: scrollable,
    );
    expect(find.text('Cadangkan Data Toko (Backup .zip)'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Keluar dari Akun (Logout)'),
      300,
      scrollable: scrollable,
    );
    expect(find.text('Keluar dari Akun (Logout)'), findsOneWidget);
  });

  testWidgets(
      'buka Kasir via shortcut atau navbar selalu layar penuh tanpa header ganda',
      (tester) async {
    await login(tester);

    // 1. Lewat shortcut dashboard
    await tester.tap(find.text('Kasir (POS)'));
    await tester.pumpAndSettle();

    // Bottom navbar dan AppBar Scaffold utama harus lenyap
    expect(find.byType(NavigationBar), findsNothing);
    // Header POS tunggal aktif (di layar mobile berupa icon button bertooltip)
    expect(find.byTooltip('Kembali ke Beranda'), findsOneWidget);

    // Klik Kembali ke Beranda
    await tester.tap(find.byTooltip('Kembali ke Beranda'));
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsOneWidget);

    // 2. Lewat tab Kasir di Bottom Nav
    await tester.tap(find.text('Kasir'));
    await tester.pumpAndSettle();

    // Tetap layar penuh konsisten!
    expect(find.byType(NavigationBar), findsNothing);
    expect(find.byTooltip('Kembali ke Beranda'), findsOneWidget);
  });
}
