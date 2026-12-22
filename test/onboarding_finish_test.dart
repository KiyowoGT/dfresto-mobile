import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dfresto_mobile/main.dart';
import 'package:dfresto_mobile/models/business_type.dart';
import 'package:dfresto_mobile/screens/business_type_picker_screen.dart';
import 'package:dfresto_mobile/screens/login_screen.dart';
import 'package:dfresto_mobile/screens/menu_template_picker_screen.dart';
import 'package:dfresto_mobile/screens/onboarding_credentials_screen.dart';
import 'package:dfresto_mobile/services/auth_service.dart';
import 'package:dfresto_mobile/services/business_preset_service.dart';
import 'package:dfresto_mobile/services/local_db_service.dart';

import 'test_storage_helper.dart';

void main() {
  final storage = TestStorage();
  setUp(() async {
    AuthService.instance.logout();
    await storage.setUp();
  });
  tearDown(() => storage.tearDown());

  /// Cpu-heavy + file I/O di dalam callback tombol butuh event loop nyata,
  /// jadi beri kesempatan I/O selesai lalu pompa frame berkali-kali.
  Future<void> settleWithIo(
    WidgetTester tester, {
    int rounds = 90,
    bool Function()? until,
  }) async {
    for (var i = 0; i < rounds; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump(const Duration(milliseconds: 100));
      if (until != null && until()) break;
    }
    await tester.pumpAndSettle();
  }

  testWidgets('selesai onboarding langsung membuka toko', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.runAsync(
      () => BusinessPresetService.instance.applyBusinessType(BusinessType.fnb),
    );
    AuthService.instance
        .login(LocalDbService.instance.authenticate('owner', 'owner')!);
    await tester.pumpWidget(const DFrestoMobileApp());
    await tester.pumpAndSettle();

    expect(find.byType(OnboardingCredentialsScreen), findsOneWidget);
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'owner_baru');
    await tester.enterText(fields.at(1), 'PasswordBaru123');
    await tester.enterText(fields.at(2), 'PasswordBaru123');
    await tester.tap(find.text('Lanjut →'));
    await tester.pumpAndSettle();

    final answers = find.byType(TextField);
    await tester.enterText(answers.at(0), 'jawaban pertama');
    await tester.enterText(answers.at(1), 'jawaban kedua');
    await tester.ensureVisible(find.text('Lanjut Buat Kunci Darurat'));
    await tester.tap(find.text('Lanjut Buat Kunci Darurat'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Terbitkan Kunci Darurat'));
    await tester.tap(find.text('Terbitkan Kunci Darurat'));
    await settleWithIo(tester);

    expect(find.text('Selesai & Buka Aplikasi Toko ✓'), findsOneWidget);
    await tester.ensureVisible(find.byType(CheckboxListTile));
    await tester.tap(find.byType(CheckboxListTile));
    await tester.pump();
    await tester.ensureVisible(find.text('Selesai & Buka Aplikasi Toko ✓'));
    await tester.tap(find.text('Selesai & Buka Aplikasi Toko ✓'));
    await settleWithIo(tester);

    expect(find.byType(MainShell), findsOneWidget);
  });

  testWidgets('alur penuh dari login owner hingga selesai onboarding membuka toko',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const DFrestoMobileApp());
    await tester.pumpAndSettle();

    expect(find.byType(LoginScreen), findsOneWidget);
    await tester.tap(find.text('Isi Otomatis'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Masuk ke Kasir'));
    await settleWithIo(tester);

    expect(find.byType(BusinessTypePickerScreen), findsOneWidget);
    await tester.ensureVisible(find.text('Lanjutkan ke Pilihan Template'));
    await tester.tap(find.text('Lanjutkan ke Pilihan Template'));
    await tester.pumpAndSettle();

    expect(find.byType(MenuTemplatePickerScreen), findsOneWidget);
    await tester.ensureVisible(find.text('Terapkan & Lanjutkan'));
    await tester.tap(find.text('Terapkan & Lanjutkan'));
    await settleWithIo(
      tester,
      until: () =>
          find.byType(OnboardingCredentialsScreen).evaluate().isNotEmpty &&
          find.byType(CircularProgressIndicator).evaluate().isEmpty,
    );

    expect(find.byType(MenuTemplatePickerScreen), findsNothing);
    expect(find.byType(OnboardingCredentialsScreen), findsOneWidget);
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'owner_pekojan');
    await tester.enterText(fields.at(1), 'PasswordAman123');
    await tester.enterText(fields.at(2), 'PasswordAman123');
    await tester.tap(find.text('Lanjut →'));
    await tester.pumpAndSettle();

    final answers = find.byType(TextField);
    await tester.enterText(answers.at(0), 'jawaban pertama');
    await tester.enterText(answers.at(1), 'jawaban kedua');
    await tester.ensureVisible(find.text('Lanjut Buat Kunci Darurat'));
    await tester.tap(find.text('Lanjut Buat Kunci Darurat'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Terbitkan Kunci Darurat'));
    await tester.tap(find.text('Terbitkan Kunci Darurat'));
    await settleWithIo(tester);

    expect(find.text('Selesai & Buka Aplikasi Toko ✓'), findsOneWidget);
    await tester.ensureVisible(find.byType(CheckboxListTile));
    await tester.tap(find.byType(CheckboxListTile));
    await tester.pump();
    await tester.ensureVisible(find.text('Selesai & Buka Aplikasi Toko ✓'));
    await tester.tap(find.text('Selesai & Buka Aplikasi Toko ✓'));
    await settleWithIo(tester);

    expect(find.byType(OnboardingCredentialsScreen), findsNothing);
    expect(find.byType(MainShell), findsOneWidget);
  });
}
