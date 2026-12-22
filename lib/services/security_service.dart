import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

/// Pure Dart SHA-256 (FIPS 180-4). No external crypto dependency.
class Sha256 {
  static final List<int> _k = const [
    0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1,
    0x923f82a4, 0xab1c5ed5, 0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3,
    0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174, 0xe49b69c1, 0xefbe4786,
    0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
    0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147,
    0x06ca6351, 0x14292967, 0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13,
    0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85, 0xa2bfe8a1, 0xa81a664b,
    0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
    0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a,
    0x5b9cca4f, 0x682e6ff3, 0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208,
    0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
  ];

  static List<int> hash(List<int> message) {
    final h = <int>[
      0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c,
      0x1f83d9ab, 0x5be0cd19,
    ];
    final bitLen = message.length * 8;
    message = List<int>.from(message)..add(0x80);
    while (message.length % 64 != 56) {
      message.add(0);
    }
    for (int i = 7; i >= 0; i--) {
      message.add((bitLen >> (i * 8)) & 0xff);
    }

    final w = List<int>.filled(64, 0);
    for (int i = 0; i < message.length; i += 64) {
      for (int t = 0; t < 16; t++) {
        w[t] = (message[i + t * 4] << 24) |
            (message[i + t * 4 + 1] << 16) |
            (message[i + t * 4 + 2] << 8) |
            message[i + t * 4 + 3];
      }
      for (int t = 16; t < 64; t++) {
        final s0 = _rotr(w[t - 15], 7) ^ _rotr(w[t - 15], 18) ^ (w[t - 15] >> 3);
        final s1 = _rotr(w[t - 2], 17) ^ _rotr(w[t - 2], 19) ^ (w[t - 2] >> 10);
        w[t] = (w[t - 16] + s0 + w[t - 7] + s1) & 0xffffffff;
      }

      int a = h[0], b = h[1], c = h[2], d = h[3];
      int e = h[4], f = h[5], g = h[6], hh = h[7];

      for (int t = 0; t < 64; t++) {
        final s1 = _rotr(e, 6) ^ _rotr(e, 11) ^ _rotr(e, 25);
        final ch = (e & f) ^ ((~e & 0xffffffff) & g);
        final temp1 = (hh + s1 + ch + _k[t] + w[t]) & 0xffffffff;
        final s0 = _rotr(a, 2) ^ _rotr(a, 13) ^ _rotr(a, 22);
        final maj = (a & b) ^ (a & c) ^ (b & c);
        final temp2 = (s0 + maj) & 0xffffffff;

        hh = g;
        g = f;
        f = e;
        e = (d + temp1) & 0xffffffff;
        d = c;
        c = b;
        b = a;
        a = (temp1 + temp2) & 0xffffffff;
      }

      h[0] = (h[0] + a) & 0xffffffff;
      h[1] = (h[1] + b) & 0xffffffff;
      h[2] = (h[2] + c) & 0xffffffff;
      h[3] = (h[3] + d) & 0xffffffff;
      h[4] = (h[4] + e) & 0xffffffff;
      h[5] = (h[5] + f) & 0xffffffff;
      h[6] = (h[6] + g) & 0xffffffff;
      h[7] = (h[7] + hh) & 0xffffffff;
    }

    final out = <int>[];
    for (final x in h) {
      out.add((x >> 24) & 0xff);
      out.add((x >> 16) & 0xff);
      out.add((x >> 8) & 0xff);
      out.add(x & 0xff);
    }
    return out;
  }

  static int _rotr(int x, int n) => ((x >> n) | (x << (32 - n))) & 0xffffffff;

  static String hashHex(String input) => hash(utf8.encode(input))
      .map((b) => b.toRadixString(16).padLeft(2, '0'))
      .join();

  /// HMAC-SHA256 (RFC 2104). Otentikasi kriptografis berstandar industri.
  static List<int> hmac(List<int> key, List<int> message) {
    var k = List<int>.from(key);
    if (k.length > 64) {
      k = hash(k);
    }
    while (k.length < 64) {
      k.add(0);
    }
    final oKeyPad = List<int>.generate(64, (i) => k[i] ^ 0x5c);
    final iKeyPad = List<int>.generate(64, (i) => k[i] ^ 0x36);

    final inner = hash([...iKeyPad, ...message]);
    return hash([...oKeyPad, ...inner]);
  }

  static String hmacHex(String key, String message) =>
      hmac(utf8.encode(key), utf8.encode(message))
          .map((b) => b.toRadixString(16).padLeft(2, '0'))
          .join();
}


/// Pure Dart ChaCha20 stream cipher (RFC 8439).
/// Bebas dependensi eksternal, kebal cache-timing attack (tanpa S-box lookup).
class ChaCha20 {
  static List<int> process({
    required List<int> key,
    required List<int> nonce,
    required List<int> data,
    int initialCounter = 1,
  }) {
    if (key.length != 32) throw ArgumentError('Key harus 32 byte');
    if (nonce.length != 12) throw ArgumentError('Nonce harus 12 byte');

    final out = Uint8List(data.length);
    final keyBytes = Uint8List.fromList(key);
    final nonceBytes = Uint8List.fromList(nonce);

    final keyWords = Uint32List.view(keyBytes.buffer);
    final nonceWords = Uint32List.view(nonceBytes.buffer);

    var counter = initialCounter;
    final block = Uint8List(64);
    final blockWords = Uint32List.view(block.buffer);

    for (int offset = 0; offset < data.length; offset += 64) {
      blockWords[0] = 0x61707865;
      blockWords[1] = 0x3320646e;
      blockWords[2] = 0x79622d32;
      blockWords[3] = 0x6b206574;
      for (int i = 0; i < 8; i++) {
        blockWords[4 + i] = keyWords[i];
      }
      blockWords[12] = counter;
      for (int i = 0; i < 3; i++) {
        blockWords[13 + i] = nonceWords[i];
      }

      final working = Uint32List.fromList(blockWords);

      for (int i = 0; i < 10; i++) {
        _quarterRound(working, 0, 4, 8, 12);
        _quarterRound(working, 1, 5, 9, 13);
        _quarterRound(working, 2, 6, 10, 14);
        _quarterRound(working, 3, 7, 11, 15);
        _quarterRound(working, 0, 5, 10, 15);
        _quarterRound(working, 1, 6, 11, 12);
        _quarterRound(working, 2, 7, 8, 13);
        _quarterRound(working, 3, 4, 9, 14);
      }

      for (int i = 0; i < 16; i++) {
        working[i] = (working[i] + blockWords[i]) & 0xffffffff;
      }

      final keyStream = Uint8List.view(working.buffer);
      final blockSize =
          (data.length - offset < 64) ? (data.length - offset) : 64;
      for (int i = 0; i < blockSize; i++) {
        out[offset + i] = data[offset + i] ^ keyStream[i];
      }
      counter = (counter + 1) & 0xffffffff;
    }
    return out;
  }

  static void _quarterRound(Uint32List s, int a, int b, int c, int d) {
    s[a] = (s[a] + s[b]) & 0xffffffff;
    s[d] = _rotl32(s[d] ^ s[a], 16);
    s[c] = (s[c] + s[d]) & 0xffffffff;
    s[b] = _rotl32(s[b] ^ s[c], 12);
    s[a] = (s[a] + s[b]) & 0xffffffff;
    s[d] = _rotl32(s[d] ^ s[a], 8);
    s[c] = (s[c] + s[d]) & 0xffffffff;
    s[b] = _rotl32(s[b] ^ s[c], 7);
  }

  static int _rotl32(int v, int n) =>
      ((v << n) | (v >> (32 - n))) & 0xffffffff;
}

class SecurityService {
  static const String defaultUsername = 'owner';
  static const String defaultPassword = 'owner';

  static final Random _rng = Random.secure();

  static String generateSalt([int length = 16]) {
    final bytes = List<int>.generate(length, (_) => _rng.nextInt(256));
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  // ---------------- Emergency Recovery Kit ----------------

  /// Kunci darurat 20 digit acak: DFR-XXXX-XXXX-XXXX-XXXX (alfabet tanpa
  /// huruf/angka rancu: tanpa 0/O, 1/I/L).
  static String generateRecoveryKey() {
    const alphabet = '23456789ABCDEFGHJKMNPQRSTUVWXYZ';
    final chars = List<String>.generate(
        20, (_) => alphabet[_rng.nextInt(alphabet.length)]);
    final groups = <String>[];
    for (var i = 0; i < 20; i += 4) {
      groups.add(chars.sublist(i, i + 4).join());
    }
    return 'DFR-${groups.join('-')}';
  }

  static String normalizeRecoveryKey(String raw) =>
      raw.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');

  static String hashRecoveryKey(String key, {String? salt}) {
    final s = salt ?? generateSalt();
    const iterations = 3000;
    String current = s + normalizeRecoveryKey(key);
    for (int i = 0; i < iterations; i++) {
      current = Sha256.hashHex(current);
    }
    return '$s\$$current';
  }

  static bool verifyRecoveryKey(String key, String storedHash) {
    if (storedHash.isEmpty) return false;
    final parts = storedHash.split('\$');
    if (parts.length != 2) return false;
    final computed = hashRecoveryKey(key, salt: parts[0]).split('\$')[1];
    return _constantTimeEquals(parts[1], computed);
  }

  /// Jawaban pertanyaan keamanan: trim, rapikan spasi ganda, lowercase.
  static String normalizeAnswer(String raw) =>
      raw.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

  /// Pepper per-perangkat dari `installation_secret` cookie.
  /// Tanpa pepper ini, hash jawaban tidak bisa diserang kamus meski file
  /// database bocor — karena pepper tidak ikut tersimpan di database.
  static String devicePepper() {
    final secret = readDeviceCookie()?['installation_secret']?.toString() ?? '';
    if (secret.isEmpty) return '';
    return Sha256.hashHex('dfresto-answer-pepper:$secret');
  }

  static String pepperId(String pepper) =>
      pepper.isEmpty ? '' : Sha256.hashHex('id:$pepper').substring(0, 12);

  /// 20.000 putaran + salt + pepper perangkat (jalur pemulihan jarang dipakai,
  /// jadi biaya tinggi tidak mengganggu kasir).
  static String hashAnswer(String answer, String pepper) {
    final s = generateSalt();
    const iterations = 20000;
    String current = s + normalizeAnswer(answer) + pepper;
    for (int i = 0; i < iterations; i++) {
      current = Sha256.hashHex(current);
    }
    return 'v2\$$s\$$current';
  }

  static bool verifyAnswer(String answer, String storedHash, String pepper) {
    if (storedHash.isEmpty) return false;
    final parts = storedHash.split('\$');
    if (parts.length != 3 || parts[0] != 'v2') return false;
    String current = parts[1] + normalizeAnswer(answer) + pepper;
    for (int i = 0; i < 20000; i++) {
      current = Sha256.hashHex(current);
    }
    return _constantTimeEquals(parts[2], current);
  }

  /// Format v3: `v3$salt$hash`. 20.000 iterasi SHA-256 + salt + pepper perangkat.
  /// Penyerang yang hanya mencuri file database tidak bisa brute-force password
  /// karena pepper tersimpan di file cookie perangkat terpisah.
  static String hashPassword(String password, {String? salt, String? pepper}) {
    final s = salt ?? generateSalt();
    final p = pepper ?? devicePepper();
    const iterations = 20000;
    String current = s + password + p;
    for (int i = 0; i < iterations; i++) {
      current = Sha256.hashHex(current);
    }
    return 'v3\$$s\$$current';
  }

  static bool verifyPassword(String password, String storedHash, {String? pepper}) {
    if (storedHash.isEmpty) return false;
    final parts = storedHash.split('\$');

    // v3p: hash transfer lintas perangkat. Pepper perangkat asal ikut
    // tersimpan di dalam string hash, jadi tetap bisa diverifikasi di
    // perangkat lain (akun staf hasil undangan QR/tautan).
    if (parts.length == 4 && parts[0] == 'v3p') {
      String current = parts[1] + password + parts[2];
      for (int i = 0; i < 20000; i++) {
        current = Sha256.hashHex(current);
      }
      return _constantTimeEquals(parts[3], current);
    }

    if (parts.length == 3 && parts[0] == 'v3') {
      final p = pepper ?? devicePepper();
      String current = parts[1] + password + p;
      for (int i = 0; i < 20000; i++) {
        current = Sha256.hashHex(current);
      }
      return _constantTimeEquals(parts[2], current);
    }
    if (parts.length == 3 && parts[0] == 'v2') {
      // Legacy v2: 10.000 putaran tanpa pepper
      String current = parts[1] + password;
      for (int i = 0; i < 10000; i++) {
        current = Sha256.hashHex(current);
      }
      return _constantTimeEquals(parts[2], current);
    }
    if (parts.length == 2) {
      // Legacy v1: 5.000 putaran tanpa versi
      String current = parts[0] + password;
      for (int i = 0; i < 5000; i++) {
        current = Sha256.hashHex(current);
      }
      return _constantTimeEquals(parts[1], current);
    }
    return false;
  }

  static bool _constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    int diff = 0;
    for (int i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }

  static bool isDefaultCredential(String username, String password) {
    return username.trim().toLowerCase() == defaultUsername &&
        password == defaultPassword;
  }

  // ---------------- Device Cookie / Provisioning ----------------
  static String? overrideDirectory;

  /// Direktori penyimpanan privat aplikasi (Android, iOS, desktop).
  /// Di Android/iOS, diturunkan dari systemTemp (/data/user/0/<pkg>/cache -> parent -> /files).
  static String resolveAppDirectory() {
    if (overrideDirectory != null) return overrideDirectory!;
    if (Platform.environment.containsKey('FLUTTER_TEST')) {
      return Directory.systemTemp.path;
    }
    if (Platform.isAndroid || Platform.isIOS) {
      try {
        final parent = Directory.systemTemp.parent;
        // Di Android, parent adalah /data/user/0/<package> milik aplikasi sendiri
        if (parent.path.length > 1 && !parent.path.endsWith('/tmp')) {
          final files = Directory('${parent.path}/files');
          if (!files.existsSync()) files.createSync(recursive: true);
          return files.path;
        }
      } catch (_) {}
      return Directory.systemTemp.path;
    }
    return Directory.current.path;
  }

  static String get deviceCookiePath =>
      '${resolveAppDirectory()}/dfresto_device_cookie.json';

  static bool isDeviceProvisioned() {
    final f = File(deviceCookiePath);
    if (!f.existsSync()) return false;
    try {
      final data =
          Map<String, dynamic>.from(jsonDecode(f.readAsStringSync()) as Map);
      return data['provisioned'] == true && _verifyCookieSignature(data);
    } catch (_) {
      return false;
    }
  }

  /// Idempoten: cookie yang masih sah tidak diganti, supaya pepper password
  /// dan kunci enkripsi database tidak berubah.
  static Future<void> provisionDevice({bool force = false}) async {
    if (!force && isDeviceProvisioned()) return;
    final deviceId = 'dev_${generateSalt(16)}';
    final installationSecret = generateSalt(32);
    final provisionedAt = DateTime.now().toIso8601String();
    final signature =
        Sha256.hmacHex(installationSecret, '$deviceId:$provisionedAt');

    final cookie = {
      'device_id': deviceId,
      'installation_secret': installationSecret,
      'provisioned_at': provisionedAt,
      'provisioned': true,
      'cookie_signature': signature,
    };

    final f = File(deviceCookiePath);
    await f.parent.create(recursive: true);
    await f.writeAsString(jsonEncode(cookie), flush: true);
  }

  /// Tulis ulang cookie dari backup (migrasi perangkat), tapi hanya kalau
  /// tanda tangan HMAC-nya sah.
  static Future<bool> restoreDeviceCookie(Map<String, dynamic> cookie) async {
    if (!_verifyCookieSignature(cookie)) return false;
    final f = File(deviceCookiePath);
    await f.parent.create(recursive: true);
    await f.writeAsString(jsonEncode(cookie), flush: true);
    _chmodPrivate(f);
    return true;
  }

  /// Batasi izin file hanya untuk pemilik (best effort di desktop).
  static void _chmodPrivate(File f) {
    if (Platform.isAndroid || Platform.isIOS) return;
    try {
      Process.runSync('chmod', ['600', f.path]);
    } catch (_) {}
  }

  static bool _verifyCookieSignature(Map<String, dynamic> data) {
    final deviceId = data['device_id']?.toString() ?? '';
    final secret = data['installation_secret']?.toString() ?? '';
    final at = data['provisioned_at']?.toString() ?? '';
    final expected = Sha256.hmacHex(secret, '$deviceId:$at');
    return _constantTimeEquals(
        expected, data['cookie_signature']?.toString() ?? '');
  }

  static Map<String, dynamic>? readDeviceCookie() {
    final f = File(deviceCookiePath);
    if (!f.existsSync()) return null;
    try {
      final data =
          Map<String, dynamic>.from(jsonDecode(f.readAsStringSync()) as Map);
      if (_verifyCookieSignature(data)) return data;
      return null;
    } catch (_) {
      return null;
    }
  }


  // ---------------- Database Encryption at Rest (ChaCha20 + HMAC) ----------------

  /// Kunci enkripsi 256-bit diturunkan dari installation_secret cookie perangkat.
  static List<int>? getDatabaseKey() {
    final secret = readDeviceCookie()?['installation_secret']?.toString() ?? '';
    if (secret.isEmpty) return null;
    return Sha256.hash(utf8.encode('dfresto-db-key-v1:$secret'));
  }

  /// Enkripsi data JSON menjadi envelope terautentikasi (ChaCha20-HMAC).
  static Map<String, dynamic> encryptPayload(String plaintext, List<int> key) {
    if (key.length != 32) throw ArgumentError('Key harus 32 byte');
    final nonce = List<int>.generate(12, (_) => _rng.nextInt(256));
    final plainBytes = utf8.encode(plaintext);
    final ciphertext = ChaCha20.process(key: key, nonce: nonce, data: plainBytes);

    final nonceHex = _bytesToHex(nonce);
    final cipherHex = _bytesToHex(ciphertext);
    final hmac = Sha256.hmacHex(_bytesToHex(key), '$nonceHex:$cipherHex');

    return {
      'format': 'dfresto_encrypted_v1',
      'nonce': nonceHex,
      'ciphertext': cipherHex,
      'hmac': hmac,
    };
  }

  /// Dekripsi envelope terautentikasi; tolak jika HMAC tidak cocok.
  static String decryptPayload(Map<String, dynamic> envelope, List<int> key) {
    if (envelope['format'] != 'dfresto_encrypted_v1') {
      throw Exception('Format enkripsi tidak dikenali.');
    }
    final nonceHex = envelope['nonce']?.toString() ?? '';
    final cipherHex = envelope['ciphertext']?.toString() ?? '';
    final receivedHmac = envelope['hmac']?.toString() ?? '';

    final expectedHmac = Sha256.hmacHex(_bytesToHex(key), '$nonceHex:$cipherHex');
    if (!_constantTimeEquals(expectedHmac, receivedHmac)) {
      throw Exception('Autentikasi database gagal. Data rusak atau dimodifikasi.');
    }

    final nonce = _hexToBytes(nonceHex);
    final cipherBytes = _hexToBytes(cipherHex);
    final plainBytes = ChaCha20.process(key: key, nonce: nonce, data: cipherBytes);
    return utf8.decode(plainBytes);
  }

  static String _bytesToHex(List<int> bytes) =>
      bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

  static List<int> _hexToBytes(String hex) {
    final result = <int>[];
    for (int i = 0; i < hex.length; i += 2) {
      result.add(int.parse(hex.substring(i, i + 2), radix: 16));
    }
    return result;
  }

  // ---------------- Backup Integrity ----------------
  static String computeBackupChecksum(String jsonContent) =>
      Sha256.hashHex(jsonContent);

  static bool verifyBackupChecksum(String jsonContent, String checksum) =>
      _constantTimeEquals(computeBackupChecksum(jsonContent), checksum);

  /// Kunci enkripsi backup diturunkan dari Master Recovery Key milik owner.
  /// Backup jadi aman dibagikan lewat WhatsApp/USB: tanpa kunci itu isinya
  /// tidak terbaca AI maupun manusia.
  static List<int> backupKeyFromRecoveryKey(String recoveryKey) => Sha256.hash(
      utf8.encode('dfresto-backup-key-v1:${normalizeRecoveryKey(recoveryKey)}'));

  static String signBackup(Map<String, dynamic> payload, {String? recoveryKey}) {
    final checksum = computeBackupChecksum(jsonEncode(payload));
    final envelope = {
      'format': 'dfresto_mobile_backup_v1',
      'checksum': checksum,
      'created_at': DateTime.now().toIso8601String(),
      'payload': payload,
    };

    if (recoveryKey == null || recoveryKey.trim().isEmpty) {
      return const JsonEncoder.withIndent('  ').convert(envelope);
    }

    // v2: seluruh envelope dienkripsi ChaCha20 + HMAC
    final key = backupKeyFromRecoveryKey(recoveryKey);
    return jsonEncode({
      'format': 'dfresto_mobile_backup_v2',
      'created_at': DateTime.now().toIso8601String(),
      'encrypted': encryptPayload(jsonEncode(envelope), key),
    });
  }

  static bool backupIsEncrypted(String rawJson) {
    try {
      final parsed = jsonDecode(rawJson);
      return parsed is Map && parsed['format'] == 'dfresto_mobile_backup_v2';
    } catch (_) {
      return false;
    }
  }

  static Map<String, dynamic> verifyAndUnwrapBackup(String rawJson,
      {String? recoveryKey}) {
    try {
      final parsed = jsonDecode(rawJson) as Map<String, dynamic>;

      Map<String, dynamic> envelope;
      if (parsed['format'] == 'dfresto_mobile_backup_v2') {
        if (recoveryKey == null || recoveryKey.trim().isEmpty) {
          throw Exception('Backup ini terenkripsi. Masukkan Kunci Darurat.');
        }
        final key = backupKeyFromRecoveryKey(recoveryKey);
        final inner = decryptPayload(
            Map<String, dynamic>.from(parsed['encrypted'] as Map), key);
        envelope = Map<String, dynamic>.from(jsonDecode(inner) as Map);
      } else if (parsed['format'] == 'dfresto_mobile_backup_v1') {
        envelope = parsed;
      } else {
        throw Exception('Format backup tidak dikenali.');
      }

      final payload = envelope['payload'] as Map<String, dynamic>?;
      final checksum = envelope['checksum']?.toString() ?? '';
      if (payload == null) throw Exception('Isi backup kosong.');
      if (!verifyBackupChecksum(jsonEncode(payload), checksum)) {
        throw Exception(
            'Checksum backup tidak cocok. File rusak atau sudah dimodifikasi.');
      }
      return payload;
    } on FormatException {
      throw Exception('File backup bukan JSON yang valid.');
    }
  }
}
