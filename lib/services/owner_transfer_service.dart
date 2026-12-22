import 'dart:convert';
import 'dart:io' show ZLibCodec;
import 'dart:math';
import 'dart:typed_data';

import 'local_db_service.dart';
import 'security_service.dart';

/// Pindah perangkat Owner via QR dinamis (banyak frame bergulir).
///
/// Satu screenshot tidak pernah cukup: butuh seluruh frame, dan nyala QR
/// hanya sebentar. Isi paket dienkripsi dengan kunci turunan Kunci Darurat,
/// jadi perekaman layar pun tidak membocorkan data.
class OwnerTransferService {
  static const String prefix = 'DFRX1';
  static const int chunkSize = 420;
  static final Random _rng = Random.secure();

  static String _sid() => List.generate(
    4,
    (_) => _rng.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();

  /// Susun seluruh frame QR dari data perangkat saat ini.
  static List<String> buildFrames({required String recoveryKey}) {
    final json = LocalDbService.instance.exportBackupJson();
    final comp = ZLibCodec().encode(utf8.encode(json));
    final key = SecurityService.backupKeyFromRecoveryKey(recoveryKey);
    final nonce = List<int>.generate(12, (_) => _rng.nextInt(256));
    final cipher = ChaCha20.process(key: key, nonce: nonce, data: comp);
    final blob = Uint8List.fromList([...nonce, ...cipher]);
    final full = base64Url
        .encode([...blob, ...Sha256.hmac(key, blob)])
        .replaceAll('=', '');

    final sid = _sid();
    final chunks = <String>[];
    for (var i = 0; i < full.length; i += chunkSize) {
      chunks.add(full.substring(i, min(i + chunkSize, full.length)));
    }
    return [
      for (var i = 0; i < chunks.length; i++)
        '$prefix|$sid|$i|${chunks.length}|${chunks[i]}',
    ];
  }

  /// Ambil sid + nomor frame dari satu QR, atau null jika bukan paket kita.
  static ({String sid, int index, int total})? parseFrame(String raw) {
    final p = raw.split('|');
    if (p.length != 5 || p[0] != prefix) return null;
    final i = int.tryParse(p[2]);
    final n = int.tryParse(p[3]);
    if (i == null || n == null || n <= 0 || i < 0 || i >= n) return null;
    return (sid: p[1], index: i, total: n);
  }

  static String frameChunk(String raw) => raw.split('|').last;

  /// Gabungkan frame lalu buka datanya dengan Kunci Darurat.
  static ({String json, Map<String, dynamic> summary}) decode(
    List<String> chunks,
    String recoveryKey,
  ) {
    final bytes = base64Url.decode(base64Url.normalize(chunks.join()));
    if (bytes.length <= 44) {
      throw const FormatException('Paket QR tidak lengkap.');
    }
    final body = bytes.sublist(0, bytes.length - 32);
    final mac = bytes.sublist(bytes.length - 32);
    final key = SecurityService.backupKeyFromRecoveryKey(recoveryKey);
    final expect = Sha256.hmac(key, body);
    var same = mac.length == expect.length;
    for (var i = 0; same && i < mac.length; i++) {
      if (mac[i] != expect[i]) same = false;
    }
    if (!same) {
      throw const FormatException('Kunci Darurat salah atau data rusak.');
    }
    final plain = ChaCha20.process(
      key: key,
      nonce: body.sublist(0, 12),
      data: body.sublist(12),
    );
    final json = utf8.decode(ZLibCodec().decode(plain));
    final decoded = jsonDecode(json) as Map<String, dynamic>;
    return (json: json, summary: decoded);
  }
}
