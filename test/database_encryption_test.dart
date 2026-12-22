import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:dfresto_mobile/services/local_db_service.dart';
import 'package:dfresto_mobile/services/security_service.dart';

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = Directory.systemTemp.createTempSync('dfresto_enc_test_');
    LocalDbService.overrideBaseDir = tempDir.path;
    SecurityService.overrideDirectory = tempDir.path;
    await LocalDbService.instance.resetAllData();
  });

  tearDown(() {
    LocalDbService.overrideBaseDir = null;
    SecurityService.overrideDirectory = null;
    if (tempDir.existsSync()) {
      try {
        tempDir.deleteSync(recursive: true);
      } catch (_) {}
    }
  });

  test('database di disk terenkripsi ChaCha20+HMAC at-rest setelah provisi',
      () async {
    final db = LocalDbService.instance;
    await db.initialize();

    // Ubah kredensial agar device terprovisi dan memiliki kunci enkripsi
    final owner = db.users.firstWhere((u) => u.role == 'owner');
    await db.updateOwnCredentialsAndUnlock(
      id: owner.id,
      newUsername: 'bos_aman',
      newPassword: 'PasswordKuat123',
    );

    final dbFile = File('${tempDir.path}/dfresto_mobile_db.json');
    expect(dbFile.existsSync(), isTrue);

    final rawDisk = await dbFile.readAsString();
    // Bukti 1: Isi file adalah envelope terenkripsi
    // DB kini di-gzip sebelum dienkripsi (format dfresto_gz_v1).
    expect(rawDisk.contains('"format":"dfresto_gz_v1"'), isTrue);
    expect(rawDisk.contains('"ciphertext"'), isTrue);
    expect(rawDisk.contains('"hmac"'), isTrue);

    // Bukti 2: Teks bisnis ("bos_aman", "PasswordKuat123", "users", "menus")
    // TIDAK BOLEH muncul sebagai plaintext di file disk!
    expect(rawDisk.contains('bos_aman'), isFalse);
    expect(rawDisk.contains('PasswordKuat123'), isFalse);
    expect(rawDisk.contains('menus'), isFalse);

    // Bukti 3: Reload db dari disk berhasil didekripsi dengan kunci perangkat
    await db.resetAllData();
    await db.initialize();
    expect(db.users.any((u) => u.username == 'bos_aman'), isTrue);
  });

  test('file database yang dimodifikasi tanpa izin ditolak oleh autentikasi HMAC',
      () async {
    final db = LocalDbService.instance;
    await db.initialize();
    final owner = db.users.firstWhere((u) => u.role == 'owner');
    await db.updateOwnCredentialsAndUnlock(
      id: owner.id,
      newUsername: 'bos_asli',
      newPassword: 'PasswordKuat123',
    );

    final dbFile = File('${tempDir.path}/dfresto_mobile_db.json');
    final rawJson =
        (jsonDecode(await dbFile.readAsString()) as Map)['env'] as Map;
    // Modifikasi 1 byte ciphertext
    final origCipher = rawJson['ciphertext'].toString();
    final tamperedCipher =
        'ff${origCipher.substring(2)}'; // ganti byte pertama
    rawJson['ciphertext'] = tamperedCipher;
    await dbFile.writeAsString(
        jsonEncode({'format': 'dfresto_gz_v1', 'env': rawJson}));

    // Reload harus menolak karena HMAC tidak cocok
    await db.resetAllData();
    await db.initialize();
    // Database tidak boleh memuat data corrupt yang sudah diutak-atik
    expect(db.users.any((u) => u.username == 'bos_asli'), isFalse);
    expect(db.isStorageLocked, isTrue);
  });

  test('backup terenkripsi v2 tidak bisa dibuka tanpa Kunci Darurat yang benar',
      () async {
    final db = LocalDbService.instance;
    await db.initialize();

    const masterKey = 'DFR-8K2M-9QX4-7BTW-3V5Z';

    // Ekspor terenkripsi dengan Kunci Darurat
    final encryptedBackup = db.exportBackupJson(recoveryKey: masterKey);
    expect(
        encryptedBackup.contains('"format":"dfresto_mobile_backup_v2"'), isTrue);
    expect(encryptedBackup.contains('"encrypted"'), isTrue);
    // Teks data bisnis tidak boleh telanjang di backup
    expect(encryptedBackup.contains('users'), isFalse);

    // Coba restore tanpa kunci -> gagal
    expect(
      () => db.importBackupJson(encryptedBackup),
      throwsException,
    );

    // Coba restore dengan kunci salah -> gagal
    expect(
      () => db.importBackupJson(encryptedBackup,
          recoveryKey: 'DFR-SALAH-SALAH-SALAH-0000'),
      throwsException,
    );

    // Restore dengan kunci benar -> sukses
    final result = await db.importBackupJson(encryptedBackup,
        recoveryKey: masterKey);
    expect(result['users_count'], greaterThan(0));
  });

  test('skenario penyerang Frankenstein (tukar ciphertext A ke envelope B) ditolak 100%',
      () async {
    final db = LocalDbService.instance;
    await db.initialize();

    const keyA = 'DFR-8K2M-9QX4-7BTW-3V5Z'; // Korban A
    const keyB = 'DFR-NNNN-PPPP-QQQQ-RRRR'; // Penyerang B

    final backupA = jsonDecode(db.exportBackupJson(recoveryKey: keyA)) as Map;
    final encA = Map<String, dynamic>.from(backupA['encrypted'] as Map);

    // Penyerang B bikin envelope sendiri pakai kunci B
    SecurityService.encryptPayload(
        '{"format":"palsu","payload":{}}',
        SecurityService.backupKeyFromRecoveryKey(keyB));

    // B coba trik Frankenstein: masukkan ciphertext A ke envelope miliknya B
    // Trik 1: pakai HMAC lama milik A
    final frankenstein1 = jsonEncode({
      'format': 'dfresto_mobile_backup_v2',
      'created_at': DateTime.now().toIso8601String(),
      'encrypted': {
        'format': 'dfresto_encrypted_v1',
        'nonce': encA['nonce'],
        'ciphertext': encA['ciphertext'], // DATA MILIK A
        'hmac': encA['hmac'],
      },
    });

    expect(
      () => db.importBackupJson(frankenstein1, recoveryKey: keyB),
      throwsException,
    );

    // Trik 2: B pintar, dia hitung ulang HMAC pakai kunci B miliknya
    final forgedHmac = Sha256.hmacHex(
      SecurityService.backupKeyFromRecoveryKey(keyB)
          .map((b) => b.toRadixString(16).padLeft(2, '0'))
          .join(),
      '${encA['nonce']}:${encA['ciphertext']}',
    );
    final frankenstein2 = jsonEncode({
      'format': 'dfresto_mobile_backup_v2',
      'created_at': DateTime.now().toIso8601String(),
      'encrypted': {
        'format': 'dfresto_encrypted_v1',
        'nonce': encA['nonce'],
        'ciphertext': encA['ciphertext'], // DATA A
        'hmac': forgedHmac,              // HMAC DIPALSALUKAN DENGAN KUNCI B
      },
    });

    // Dekripsi dengan kunci B menghasilkan karakter sampah yang gagal di-decode UTF-8 / JSON
    expect(
      () => db.importBackupJson(frankenstein2, recoveryKey: keyB),
      throwsA(predicate((e) =>
          e.toString().contains('bukan JSON yang valid') ||
          e.toString().contains('tidak valid'))),
    );
  });
}
