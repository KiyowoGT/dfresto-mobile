import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dfresto_mobile/main.dart';
import 'package:dfresto_mobile/models/business_type.dart';
import 'package:dfresto_mobile/services/auth_service.dart';
import 'package:dfresto_mobile/services/business_preset_service.dart';
import 'package:dfresto_mobile/services/local_db_service.dart';
import 'package:dfresto_mobile/services/security_service.dart';

import 'test_storage_helper.dart';

void main() {
  final storage = TestStorage();
  setUp(() => storage.setUp());
  tearDown(() => storage.tearDown());

  testWidgets(
      'owner default langsung dikunci total di OnboardingCredentialsScreen tanpa navbar',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final db = LocalDbService.instance;
    final user = db.authenticate('owner', 'owner')!;
    AuthService.instance.login(user);
    await tester.runAsync(
        () => BusinessPresetService.instance.applyBusinessType(BusinessType.fnb));

    expect(AuthService.instance.mustChangeDefaultCredentials, isTrue);

    await tester.pumpWidget(const DFrestoMobileApp());
    await tester.pumpAndSettle();

    // Layar onboarding tampil
    expect(find.text('Amankan Akun Owner Resto'), findsOneWidget);
    expect(find.text('1. Buat Username & Password Baru'), findsOneWidget);

    // Navbar TIDAK BOLEH ADA (terkunci total)
    expect(find.byType(NavigationBar), findsNothing);
    expect(find.text('Beranda'), findsNothing);
    expect(find.text('Laporan'), findsNothing);
  });

  test('setup 2 pertanyaan keamanan kustom & hash kunci darurat', () async {
    final db = LocalDbService.instance;
    await SecurityService.provisionDevice();

    // Menolak pertanyaan yang sama
    expect(
      () => db.setupSecurityRecovery(
        question1: 'Siapa nama kucing?',
        answer1: 'Mimi',
        question2: 'Siapa nama kucing?',
        answer2: 'Momo',
      ),
      throwsA(predicate((e) => e.toString().contains('tidak boleh sama'))),
    );

    // Sukses setup
    final plainKey = await db.setupSecurityRecovery(
      question1: 'Siapa nama dokter hewan pertama kamu?',
      answer1: 'Dr. Budi Santoso',
      question2: 'Apa makanan kesukaan nenek di kampung?',
      answer2: 'Rendang Padang',
    );

    expect(plainKey.startsWith('DFR-'), isTrue);
    expect(db.hasSecurityRecovery, isTrue);

    final rec = db.securityRecovery!;
    // Kunci dan jawaban tersimpan sebagai hash
    expect(rec.masterKeyHash, isNot(equals(plainKey)));
    expect(rec.answer1Hash.contains(r'$'), isTrue);
    expect(rec.answer2Hash.contains(r'$'), isTrue);
  });

  test('jalur 1: pemulihan dengan Master Recovery Key merotasi kunci baru',
      () async {
    final db = LocalDbService.instance;
    final owner = db.users.firstWhere((u) => u.role == 'owner');

    await db.updateOwnCredentialsAndUnlock(
      id: owner.id,
      newUsername: 'bos_resto',
      newPassword: 'PasswordLama123',
    );

    final plainKey = await db.setupSecurityRecovery(
      question1: 'Apa nama SD pertama kamu?',
      answer1: 'SDN 01 Merdeka',
      question2: 'Siapa sahabat masa kecil?',
      answer2: 'Anto Wijaya',
    );

    // Verifikasi kunci
    final username = await db.verifyRecoveryKeyOnly(plainKey);
    expect(username, 'bos_resto');

    // Kunci lama hangus setelah dirotasi
    final newKey = await db.rotateRecoveryKey();
    expect(newKey, isNot(equals(plainKey)));

    // Coba pakai kunci lama lagi -> harus gagal
    expect(
      () => db.verifyRecoveryKeyOnly(plainKey),
      throwsA(predicate((e) => e.toString().contains('Kunci Darurat salah'))),
    );

    // Reset password baru
    await db.resetOwnerPasswordAfterRecovery('PasswordBaruOwner456');
    final authCheck = db.authenticate('bos_resto', 'PasswordBaruOwner456');
    expect(authCheck, isNotNull);
  });

  test('jalur 2: pemulihan dengan 2 pertanyaan kustom', () async {
    final db = LocalDbService.instance;
    final owner = db.users.firstWhere((u) => u.role == 'owner');

    await db.updateOwnCredentialsAndUnlock(
      id: owner.id,
      newUsername: 'ratu_resto',
      newPassword: 'PasswordAwal123',
    );

    await db.setupSecurityRecovery(
      question1: 'Kota tempat kamu pertama kali naik pesawat?',
      answer1: 'Surabaya',
      question2: 'Nama jalan rumah pertama orang tua?',
      answer2: 'Jalan Melati No 5',
    );

    // Salah 1 jawaban salah -> tolak
    expect(
      () => db.verifyRecoveryAnswers('Surabaya', 'Jalan Mawar'),
      throwsA(predicate((e) => e.toString().contains('Jawaban pertanyaan keamanan salah'))),
    );

    // Keduanya benar (case-insensitive & trim) -> berhasil
    final username = await db.verifyRecoveryAnswers(
      '  suRaBaya  ',
      'jalan melati no 5',
    );
    expect(username, 'ratu_resto');
  });

  test('rate-limiting anti-brute force memicu lockout setelah salah 3x',
      () async {
    final db = LocalDbService.instance;
    await SecurityService.provisionDevice();
    await db.setupSecurityRecovery(
      question1: 'Pertanyaan satu panjang?',
      answer1: 'jawaban1',
      question2: 'Pertanyaan dua panjang?',
      answer2: 'jawaban2',
    );

    // Masukkan kunci salah 3 kali
    for (var i = 0; i < 3; i++) {
      try {
        await db.verifyRecoveryKeyOnly('DFR-SALAH-SALAH-SALAH-SALAH');
      } catch (_) {}
    }

    final rec = db.securityRecovery!;
    expect(rec.failedAttempts, 3);
    expect(rec.isLockedOut, isTrue);

    // Percobaan berikutnya ditolak karena lockout
    expect(
      () => db.verifyRecoveryKeyOnly('DFR-SALAH-SALAH-SALAH-SALAH'),
      throwsA(predicate((e) => e.toString().contains('Terkunci'))),
    );
  });
}
