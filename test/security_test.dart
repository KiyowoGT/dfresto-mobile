import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:dfresto_mobile/models/models.dart';
import 'package:dfresto_mobile/services/security_service.dart';

void main() {
  group('Sha256', () {
    test('known vectors FIPS 180-4', () {
      expect(
        Sha256.hashHex(''),
        'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855',
      );
      expect(
        Sha256.hashHex('abc'),
        'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
      );
      expect(
        Sha256.hashHex('abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq'),
        '248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1',
      );
    });
  });

  group('ChaCha20 RFC 8439', () {
    test('official test vector A.1 #1 cocok byte-per-byte', () {
      final key = List<int>.generate(32, (i) => i);
      final nonce = [
        0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x4a,
        0x00, 0x00, 0x00, 0x00,
      ];
      final plaintext = utf8.encode(
          "Ladies and Gentlemen of the class of '99: If I could offer you "
          "only one tip for the future, sunscreen would be it.");
      const expectedHex =
          '6e2e359a2568f98041ba0728dd0d6981'
          'e97e7aec1d4360c20a27afccfd9fae0b'
          'f91b65c5524733ab8f593dabcd62b357'
          '1639d624e65152ab8f530c359f0861d8'
          '07ca0dbf500d6a6156a38e088a22b65e'
          '52bc514d16ccf806818ce91ab7793736'
          '5af90bbf74a35be6b40b8eedf2785e42'
          '874d';

      final cipher = ChaCha20.process(key: key, nonce: nonce, data: plaintext);
      final hex = cipher
          .map((b) => b.toRadixString(16).padLeft(2, '0'))
          .join();
      expect(hex, expectedHex);

      // Dekripsi harus mengembalikan plaintext asli
      final back = ChaCha20.process(key: key, nonce: nonce, data: cipher);
      expect(utf8.decode(back), utf8.decode(plaintext));
    });
  });

  group('Password hashing', () {
    test('verify works for correct password', () {
      final hash = SecurityService.hashPassword('rahasia123');
      expect(hash.contains('\$'), isTrue);
      expect(SecurityService.verifyPassword('rahasia123', hash), isTrue);
    });

    test('wrong password rejected', () {
      final hash = SecurityService.hashPassword('rahasia123');
      expect(SecurityService.verifyPassword('salah', hash), isFalse);
    });

    test('same password produces different hashes (unique salt)', () {
      final h1 = SecurityService.hashPassword('sama');
      final h2 = SecurityService.hashPassword('sama');
      expect(h1, isNot(equals(h2)));
      expect(SecurityService.verifyPassword('sama', h1), isTrue);
      expect(SecurityService.verifyPassword('sama', h2), isTrue);
    });

    test('default credential detection', () {
      expect(SecurityService.isDefaultCredential('owner', 'owner'), isTrue);
      expect(SecurityService.isDefaultCredential('Owner ', 'owner'), isTrue);
      expect(SecurityService.isDefaultCredential('budi', 'owner'), isFalse);
      expect(SecurityService.isDefaultCredential('owner', 'bukanowner'), isFalse);
    });
  });

  group('Backup integrity', () {
    test('sign then verify roundtrip', () {
      final payload = {
        'users': [
          {'id': 'u1', 'username': 'owner', 'password': 'salt\$abc'}
        ],
        'menus': <dynamic>[],
      };
      final signed = SecurityService.signBackup(payload);
      final restored = SecurityService.verifyAndUnwrapBackup(signed);
      expect(restored['users'], isA<List>());
      expect((restored['users'] as List).first['id'], 'u1');
    });

    test('tampered backup rejected', () {
      final payload = {'menus': <dynamic>[]};
      final signed = SecurityService.signBackup(payload);
      final decoded = jsonDecode(signed) as Map<String, dynamic>;
      // Ubah payload tanpa menghitung ulang checksum
      (decoded['payload'] as Map<String, dynamic>)['menus'] = [
        {'id': 'menu-hack', 'price': 999999999}
      ];
      final tampered = jsonEncode(decoded);
      expect(
        () => SecurityService.verifyAndUnwrapBackup(tampered),
        throwsException,
      );
    });

    test('unknown format rejected', () {
      expect(
        () => SecurityService.verifyAndUnwrapBackup('{"format":"lainnya"}'),
        throwsException,
      );
    });
  });

  group('Device provisioning', () {
    late Directory tempDir;
    late File cookieFile;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('dfresto_sec_test_');
      SecurityService.overrideDirectory = tempDir.path;
      cookieFile = File(SecurityService.deviceCookiePath);
    });

    tearDown(() {
      SecurityService.overrideDirectory = null;
      if (tempDir.existsSync()) {
        try {
          tempDir.deleteSync(recursive: true);
        } catch (_) {}
      }
    });

    test('fresh device is not provisioned', () {
      expect(SecurityService.isDeviceProvisioned(), isFalse);
    });

    test('provisionDevice creates verifiable cookie', () async {
      await SecurityService.provisionDevice();
      expect(SecurityService.isDeviceProvisioned(), isTrue);

      final cookie = SecurityService.readDeviceCookie();
      expect(cookie, isNotNull);
      expect(cookie!['device_id'], startsWith('dev_'));
      expect(cookie['provisioned'], isTrue);
    });

    test('tampered cookie is rejected', () async {
      await SecurityService.provisionDevice();
      final raw = jsonDecode(cookieFile.readAsStringSync())
          as Map<String, dynamic>;
      raw['provisioned'] = true; // tetap true, tapi ubah device_id
      raw['device_id'] = 'dev_palsu';
      cookieFile.writeAsStringSync(jsonEncode(raw));
      expect(SecurityService.isDeviceProvisioned(), isFalse);
    });
  });

  group('AppUser model', () {
    test('owner preset has all permissions', () {
      final u = AppUser(
        id: 'u1',
        username: 'owner',
        password: 'x',
        name: 'Owner',
        role: 'owner',
        permissions: AppPermission.all,
        createdAt: '2026-01-01T00:00:00.000',
      );
      for (final p in AppPermission.all) {
        expect(u.hasPermission(p), isTrue);
      }
    });

    test('kasir preset limited to POS', () {
      final u = AppUser(
        id: 'u2',
        username: 'kasir1',
        password: 'x',
        name: 'Kasir',
        role: 'kasir',
        permissions: AppPermission.presetForRole('kasir'),
        createdAt: '2026-01-01T00:00:00.000',
      );
      expect(u.hasPermission(AppPermission.pos), isTrue);
      expect(u.hasPermission(AppPermission.users), isFalse);
      expect(u.hasPermission(AppPermission.laporan), isFalse);
    });
  });
}
