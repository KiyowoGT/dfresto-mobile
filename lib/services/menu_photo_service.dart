import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';

import 'local_db_service.dart';
import 'security_service.dart';

/// Simpan/baca foto menu sebagai FILE, bukan BLOB di database.
/// Database hanya menyimpan nama filenya, jadi transaksi harian tidak
/// menyeret ukuran foto.
class MenuPhotoService {
  MenuPhotoService._();

  static const String prefix = 'menu_photos/';

  static Future<Directory> _dir() async {
    final d = Directory('${SecurityService.resolveAppDirectory()}/menu_photos');
    if (!d.existsSync()) await d.create(recursive: true);
    return d;
  }

  static bool isRemote(String path) => path.startsWith('http');

  /// Folder penyimpanan (untuk backup zip).
  static Future<Directory> photosDir() => _dir();

  /// Ambil foto dari galeri, kecilkan ke 512px WebP, simpan lokal.
  /// Mengembalikan nama file (relatif) atau null bila batal.
  static Future<String?> pickAndStore(String menuId) async {
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1600,
      maxHeight: 1600,
      imageQuality: 92,
    );
    if (picked == null) return null;
    final bytes = await picked.readAsBytes();
    final name = await _compressAndSave(bytes, menuId);
    // Bila cloud disetel, simpan URL publik supaya kasir ikut melihat.
    if (await _uploadIfConfigured(name)) {
      return LocalDbService.instance.config
          .publicPhotoUrl(name.replaceFirst(prefix, ''));
    }
    return name;
  }

  static Future<String> _compressAndSave(List<int> bytes, String menuId) async {
    final decoded = img.decodeImage(Uint8List.fromList(bytes));
    if (decoded == null) throw Exception('Gambar tidak terbaca.');
    final resized = decoded.width >= decoded.height
        ? img.copyResize(decoded, width: 512)
        : img.copyResize(decoded, height: 512);
    final name = 'menu_photos/$menuId.jpg';
    final file = File('${(await _dir()).path}/$menuId.jpg');
    await file.writeAsBytes(
      img.encodeJpg(resized, quality: 78),
      flush: true,
    );
    return name;
  }

  /// Unggah ke storage cloud sesuai jenis, lalu pakai URL publik.
  static Future<bool> _uploadIfConfigured(String name) async {
    final cfg = LocalDbService.instance.config;
    if (!cfg.hasPhotoStorage) return false;
    try {
      final object = name.replaceFirst(prefix, '');
      final uri = Uri.parse(cfg.uploadUrl(object));
      final file = File('${(await _dir()).path}/${name.split('/').last}');
      final client = HttpClient();
      final req = await client.putUrl(uri);
      final key = cfg.photoStorageKey.trim();
      if (cfg.isSupabaseStorage) {
        req.headers.set('Authorization', 'Bearer $key');
        req.headers.set('apikey', key);
      } else {
        // S3/R2/custom: token/kunci akses dikirim apa adanya.
        req.headers.set('Authorization', key.startsWith('Bearer ') ? key : 'Bearer $key');
      }
      req.headers.contentType = ContentType('image', 'jpeg');
      req.contentLength = await file.length();
      await req.addStream(file.openRead());
      final res = await req.close();
      await res.drain<void>();
      client.close();
      return res.statusCode >= 200 && res.statusCode < 300;
    } catch (e) {
      debugPrint('Upload foto gagal: $e');
      return false;
    }
  }

  /// Hapus file lokal milik menu (cegah file yatim).
  static Future<void> delete(String menuId) async {
    try {
      final f = File('${(await _dir()).path}/$menuId.jpg');
      if (f.existsSync()) await f.delete();
    } catch (_) {}
  }

  /// Hapus file yang tidak lagi dirujuk menu mana pun.
  static Future<int> pruneOrphans() async {
    final used = LocalDbService.instance.menus
        .map((m) => m.photo.split('/').last)
        .where((n) => n.isNotEmpty)
        .toSet();
    var removed = 0;
    try {
      for (final e in (await _dir()).listSync()) {
        if (e is! File) continue;
        if (!used.contains(e.uri.pathSegments.last)) {
          await e.delete();
          removed++;
        }
      }
    } catch (_) {}
    return removed;
  }

  static Future<int> totalBytes() async {
    try {
      var total = 0;
      for (final e in (await _dir()).listSync()) {
        if (e is File) total += await e.length();
      }
      return total;
    } catch (_) {
      return 0;
    }
  }

  /// Widget-friendly: file lokal atau URL cloud.
  static ImageProvider? providerFor(String photo) {
    if (photo.isEmpty) return null;
    if (isRemote(photo)) return NetworkImage(photo);
    final f = File(photo);
    if (f.existsSync()) return FileImage(f);
    return null;
  }

  static String encodeMeta() => jsonEncode({'photos': prefix});
}
