import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dfresto_mobile/main.dart';
import 'package:dfresto_mobile/models/business_type.dart';
import 'package:dfresto_mobile/screens/business_type_picker_screen.dart';
import 'package:dfresto_mobile/services/auth_service.dart';
import 'package:dfresto_mobile/services/business_preset_service.dart';
import 'package:dfresto_mobile/services/local_db_service.dart';
import 'package:dfresto_mobile/services/security_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('dfresto_ui_test_');
    LocalDbService.overrideBaseDir = tempDir.path;
    SecurityService.overrideDirectory = tempDir.path;
    await LocalDbService.instance.resetAllData();
    await LocalDbService.instance.initialize();
  });

  tearDown(() async {
    // Beri waktu persist terakhir selesai sebelum direktori dihapus
    await Future<void>.delayed(const Duration(milliseconds: 100));
    LocalDbService.overrideBaseDir = null;
    SecurityService.overrideDirectory = null;
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  testWidgets('Flow Onboarding: Pilih Jenis Usaha Campuran -> Pilih Template -> Simpan', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: BusinessTypePickerScreen(),
      ),
    );
    await tester.pumpAndSettle();

    // 1. Verifikasi judul dan opsi awal
    expect(find.text('Pilih Jenis Usaha'), findsOneWidget);
    expect(find.text('Usaha Campuran (Resto + Toko)'), findsOneWidget);

    // 2. Pilih Usaha Campuran
    await tester.tap(find.byKey(const Key('type_campuran')));
    await tester.pumpAndSettle();

    // 3. Ketuk Lanjutkan ke Pilihan Template
    await tester.tap(find.text('Lanjutkan ke Pilihan Template'));
    await tester.pumpAndSettle();

    // 4. Verifikasi berada di MenuTemplatePickerScreen
    expect(find.text('Pilih Template Menu Awal'), findsOneWidget);
    expect(find.text('Sertakan Contoh Barang Retail Toko'), findsOneWidget);

    // 5. Pilih template Warung Nasi & Minuman
    await tester.tap(find.byKey(const Key('template_warungNasi')));
    await tester.pumpAndSettle();

    // 6. Ketuk Terapkan & Lanjutkan. Tap dijalankan dalam runAsync agar seluruh
    // rantai await (applyBusinessType + applyMenuTemplate: banyak persist file)
    // benar-benar tuntas, bukan menggantung di zona fake-async.
    final applyBtn = find.widgetWithText(ElevatedButton, 'Terapkan & Lanjutkan');
    await tester.ensureVisible(applyBtn);
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await tester.tap(applyBtn);
      // Tunggu SEEDING selesai (bukan cuma flag config): warungNasi + retail = 6 menu
      int count = 0;
      while (LocalDbService.instance.menus.length < 6 && count < 80) {
        await tester.pump(const Duration(milliseconds: 50));
        await Future.delayed(const Duration(milliseconds: 50));
        count++;
      }
    });
    // Tela kredensial punya animasi berulang -> jangan pumpAndSettle, pakai step pump
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // 7. Verifikasi State di BusinessPresetService
    expect(BusinessPresetService.instance.hasChosenBusinessType(), isTrue);
    expect(BusinessPresetService.instance.getBusinessType(), BusinessType.campuran);

    // Verifikasi menu dan stock item yang diseed
    final db = LocalDbService.instance;
    expect(db.menus.any((m) => m.name == 'Nasi Goreng Spesial'), isTrue);
    expect(db.menus.any((m) => m.name == 'Bensin 1 Liter'), isTrue);
    expect(db.stockItems.any((s) => s.name == 'Bensin 1 Liter'), isTrue);
  });

  testWidgets('Settings Mode: Ubah jenis usaha ke F&B tanpa retail', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: BusinessTypePickerScreen(isSettingsMode: true),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Ubah Jenis Usaha'), findsOneWidget);

    // Pilih FNB
    await tester.tap(find.text('Resto / Kafe / Warung Makan (F&B)'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Lanjutkan ke Pilihan Template'));
    await tester.pumpAndSettle();

    // Di FNB murni, checkbox retail tidak boleh muncul
    expect(find.text('Sertakan Contoh Barang Retail Toko'), findsNothing);

    // Pilih template Kosong
    await tester.tap(find.text('Mulai dari Nol (Kosong)'));
    await tester.pumpAndSettle();

    final saveBtn = find.text('Simpan Perubahan');
    await tester.ensureVisible(saveBtn);
    await tester.tap(saveBtn);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(BusinessPresetService.instance.getBusinessType(), BusinessType.fnb);
  });

  testWidgets('T14: existing install (businessType null) -> dialog muncul sekali, skip = FNB', (tester) async {
    final db = LocalDbService.instance;
    // Setup existing owner via o fluxo real: o owner default (mustChangeCredentials)
    // já existe após initialize; desbloquear credenciais o torna um "owner antigo".
    const ownerId = 'user-owner-default';
    await tester.runAsync(() async {
      await db.updateOwnCredentialsAndUnlock(
        id: ownerId,
        newUsername: 'bos_resto',
        newPassword: 'PasswordRahasia123',
      );
    });
    final owner = db.users.firstWhere((u) => u.id == ownerId);
    expect(owner.mustChangeCredentials, isFalse);
    AuthService.instance.login(owner);

    // Pastikan businessType belum pernah dipilih sebelumnya
    expect(BusinessPresetService.instance.hasChosenBusinessType(), isFalse);

    // Pompa seluruh aplikasi
    await tester.pumpWidget(const DFrestoMobileApp());
    await tester.pump();
    await tester.pumpAndSettle();

    // 1. Verifikasi dialog update muncul untuk existing owner
    expect(find.text('Update Baru: Jenis Usaha'), findsOneWidget);
    expect(find.text('Lewati (Tetap F&B)'), findsOneWidget);
    expect(find.text('Pilih Sekarang'), findsOneWidget);

    // 2. Tap Lewati (Tetap F&B) — jalankan di runAsync supaya handler await
    // (persist meta) benar-benar selesai, bukan menggantung di zona fake-async
    await tester.runAsync(() async {
      await tester.tap(find.text('Lewati (Tetap F&B)'));
      await tester.pump();
      await Future.delayed(const Duration(milliseconds: 200));
      await tester.pump();
    });

    // 3. Verifikasi default FNB tersimpan dan flag hasChosen bernilai true
    expect(BusinessPresetService.instance.getBusinessType(), BusinessType.fnb);
    expect(BusinessPresetService.instance.hasChosenBusinessType(), isTrue);

    // 4. Buka kembali / re-pump -> Dialog TIDAK BOLEH muncul lagi
    await tester.pumpWidget(const DFrestoMobileApp());
    await tester.pumpAndSettle();
    expect(find.text('Update Baru: Jenis Usaha'), findsNothing);
  });
}
