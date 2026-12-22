import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dfresto_mobile/main.dart';
import 'package:dfresto_mobile/models/business_type.dart';
import 'package:dfresto_mobile/services/auth_service.dart';
import 'package:dfresto_mobile/services/business_preset_service.dart';
import 'package:dfresto_mobile/services/local_db_service.dart';
import 'package:dfresto_mobile/services/security_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('dfresto_questions_test_');
    LocalDbService.overrideBaseDir = tempDir.path;
    SecurityService.overrideDirectory = tempDir.path;
    LocalDbService.instance.resetAllData();
    await LocalDbService.instance.initialize();
  });

  tearDown(() {
    try {
      tempDir.deleteSync(recursive: true);
    } catch (_) {}
    LocalDbService.overrideBaseDir = null;
    SecurityService.overrideDirectory = null;
  });

  testWidgets('OnboardingCredentialsScreen mendukung dropdown pertanyaan dan kustom',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final db = LocalDbService.instance;
    final user = db.authenticate('owner', 'owner')!;
    AuthService.instance.login(user);
    await tester.runAsync(
        () => BusinessPresetService.instance.applyBusinessType(BusinessType.fnb));

    await tester.pumpWidget(const DFrestoMobileApp());
    await tester.pumpAndSettle();

    // Step 1: Isi kredensial baru
    await tester.enterText(
        find.widgetWithText(TextField, 'Username Owner Baru'), 'owner_hebat');
    await tester.enterText(
        find.widgetWithText(TextField, 'Password Baru (min 8 karakter)'),
        'Password12345');
    await tester.enterText(
        find.widgetWithText(TextField, 'Ulangi Password Baru'),
        'Password12345');
    await tester.pumpAndSettle();

    await tester.tap(find.text('Lanjut →'));
    await tester.pumpAndSettle();

    // Step 2: Tampil dropdown pertanyaan
    expect(find.text('Pertanyaan Rahasia 1'), findsOneWidget);
    expect(find.text('Pertanyaan Rahasia 2'), findsOneWidget);
    expect(find.byType(DropdownButtonFormField<String>), findsNWidgets(2));

    // Isi jawaban pertanyaan 1 (dari dropdown bawaan)
    await tester.enterText(
        find.widgetWithText(TextField, 'Jawaban Pertanyaan 1 (Rahasia)'),
        'Jakarta');

    // Buka dropdown pertanyaan 2, pilih "+ Buat Pertanyaan Baru (Kustom)..."
    await tester.tap(find.byType(DropdownButtonFormField<String>).last);
    await tester.pumpAndSettle();

    await tester.tap(find.text('+ Buat Pertanyaan Baru (Kustom)...').last);
    await tester.pumpAndSettle();

    // Muncul field tulis pertanyaan kustom
    expect(find.text('Tulis Pertanyaan Baru 2'), findsOneWidget);
    await tester.enterText(
        find.widgetWithText(TextField, 'Tulis Pertanyaan Baru 2'),
        'Apa warna mobil favorit kakek?');
    await tester.enterText(
        find.widgetWithText(TextField, 'Jawaban Pertanyaan 2 (Rahasia)'),
        'Biru Metalik');
    await tester.pumpAndSettle();

    // Lanjut ke Step 3 (Master Recovery Key)
    await tester.tap(find.text('Lanjut Buat Kunci Darurat'));
    await tester.pumpAndSettle();

    expect(find.text('3. Master Recovery Key (Kunci Darurat)'), findsOneWidget);
  });
}
