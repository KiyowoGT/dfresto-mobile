import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';

import 'local_db_service.dart';
import 'security_service.dart';

/// Hasil pemilihan file dari explorer native OS.
class PickedBackupFile {
  final String name;
  final List<int> bytes;
  const PickedBackupFile(this.name, this.bytes);
}

/// Service murni Dart (zero-dependency) untuk membuat dan mengekstrak file ZIP
/// cadangan resmi POS dfresto (.zip / PKWARE standard).
class BackupZipService {
  static const MethodChannel _pickerChannel = MethodChannel(
    'dfresto/file_picker',
  );

  /// Buka file explorer bawaan OS:
  /// - Android/iOS: DocumentsUI (Intent ACTION_OPEN_DOCUMENT) via MethodChannel
  /// - Linux: kdialog / zenity
  /// Return null kalau user batal.
  static Future<PickedBackupFile?> pickFileViaExplorer({
    String filterName = 'Backup',
    String extensions = '*.zip',
  }) async {
    if (Platform.isAndroid || Platform.isIOS) {
      try {
        final res = await _pickerChannel.invokeMethod('pickFile');
        if (res == null) return null;
        final map = Map<dynamic, dynamic>.from(res as Map);
        return PickedBackupFile(
          map['name'] as String? ?? 'backup.zip',
          Uint8List.fromList(List<int>.from(map['bytes'] as List)),
        );
      } on PlatformException {
        return null;
      }
    }

    if (Platform.isLinux) {
      // kdialog (KDE) dulu, fallback zenity (GNOME)
      for (final tool in [
        ['kdialog', '--getopenfilename', Directory.current.path, extensions],
        [
          'zenity',
          '--file-selection',
          '--title=Pilih file',
          '--file-filter=$filterName|$extensions',
        ],
      ]) {
        try {
          final r = await Process.run(tool[0], tool.sublist(1));
          if (r.exitCode == 0) {
            final path = (r.stdout as String).trim();
            if (path.isNotEmpty) {
              final f = File(path);
              if (f.existsSync()) {
                return PickedBackupFile(
                  path.split('/').last,
                  await f.readAsBytes(),
                );
              }
            }
            return null;
          }
          if (r.exitCode == 1) return null; // user batal
        } catch (_) {
          continue; // tool tidak ada, coba berikutnya
        }
      }
      return null;
    }

    return null; // platform lain: pakai path manual
  }

  /// Buat byte file ZIP standar (metode Store / method 0, kompatibel dengan semua OS).
  static List<int> createZip(Map<String, List<int>> files) {
    final bytes = BytesBuilder();
    final centralDir = BytesBuilder();
    int offset = 0;

    for (final entry in files.entries) {
      final nameBytes = utf8.encode(entry.key);
      final fileData = entry.value;
      final crc = _crc32(fileData);

      // Local file header (30 bytes + filename)
      final localHeader = ByteData(30);
      localHeader.setUint32(0, 0x04034b50, Endian.little); // PK.. signature
      localHeader.setUint16(4, 20, Endian.little); // version needed
      localHeader.setUint16(6, 0, Endian.little); // flags
      localHeader.setUint16(8, 0, Endian.little); // method 0 (Store)
      localHeader.setUint16(10, 0, Endian.little); // mod time
      localHeader.setUint16(12, 0, Endian.little); // mod date
      localHeader.setUint32(14, crc, Endian.little); // crc32
      localHeader.setUint32(18, fileData.length, Endian.little); // comp size
      localHeader.setUint32(22, fileData.length, Endian.little); // uncomp size
      localHeader.setUint16(26, nameBytes.length, Endian.little);
      localHeader.setUint16(28, 0, Endian.little); // extra length

      bytes.add(localHeader.buffer.asUint8List());
      bytes.add(nameBytes);
      bytes.add(fileData);

      // Central directory header (46 bytes + filename)
      final cdHeader = ByteData(46);
      cdHeader.setUint32(0, 0x02014b50, Endian.little);
      cdHeader.setUint16(4, 20, Endian.little);
      cdHeader.setUint16(6, 20, Endian.little);
      cdHeader.setUint16(8, 0, Endian.little);
      cdHeader.setUint16(10, 0, Endian.little);
      cdHeader.setUint16(12, 0, Endian.little);
      cdHeader.setUint16(14, 0, Endian.little);
      cdHeader.setUint32(16, crc, Endian.little);
      cdHeader.setUint32(20, fileData.length, Endian.little);
      cdHeader.setUint32(24, fileData.length, Endian.little);
      cdHeader.setUint16(28, nameBytes.length, Endian.little);
      cdHeader.setUint16(30, 0, Endian.little);
      cdHeader.setUint16(32, 0, Endian.little);
      cdHeader.setUint16(34, 0, Endian.little);
      cdHeader.setUint16(36, 0, Endian.little);
      cdHeader.setUint32(38, 0, Endian.little);
      cdHeader.setUint32(42, offset, Endian.little);

      centralDir.add(cdHeader.buffer.asUint8List());
      centralDir.add(nameBytes);

      offset += 30 + nameBytes.length + fileData.length;
    }

    final cdBytes = centralDir.takeBytes();
    final cdOffset = offset;
    final cdSize = cdBytes.length;

    // End of central directory record (22 bytes)
    final eocd = ByteData(22);
    eocd.setUint32(0, 0x06054b50, Endian.little);
    eocd.setUint16(4, 0, Endian.little);
    eocd.setUint16(6, 0, Endian.little);
    eocd.setUint16(8, files.length, Endian.little);
    eocd.setUint16(10, files.length, Endian.little);
    eocd.setUint32(12, cdSize, Endian.little);
    eocd.setUint32(16, cdOffset, Endian.little);
    eocd.setUint16(20, 0, Endian.little);

    bytes.add(cdBytes);
    bytes.add(eocd.buffer.asUint8List());
    return bytes.takeBytes();
  }

  /// Ekstrak file ZIP menjadi Map <NamaFile, Bytes>.
  static Map<String, List<int>> extractZip(List<int> zipBytes) {
    if (zipBytes.length < 22) {
      throw const FormatException(
        'Ukuran file terlalu kecil untuk format ZIP.',
      );
    }
    final data = ByteData.sublistView(Uint8List.fromList(zipBytes));
    final files = <String, List<int>>{};

    // Scan mundur untuk menemukan EOCD
    int eocdOffset = -1;
    for (int i = data.lengthInBytes - 22; i >= 0; i--) {
      if (data.getUint32(i, Endian.little) == 0x06054b50) {
        eocdOffset = i;
        break;
      }
    }
    if (eocdOffset == -1) {
      throw const FormatException('Bukan file arsip ZIP cadangan yang valid.');
    }

    final totalEntries = data.getUint16(eocdOffset + 10, Endian.little);
    final cdOffset = data.getUint32(eocdOffset + 16, Endian.little);

    var cur = cdOffset;
    for (int i = 0; i < totalEntries; i++) {
      if (cur + 46 > data.lengthInBytes) break;
      if (data.getUint32(cur, Endian.little) != 0x02014b50) break;
      final method = data.getUint16(cur + 10, Endian.little);
      final compSize = data.getUint32(cur + 20, Endian.little);
      final nameLen = data.getUint16(cur + 28, Endian.little);
      final extraLen = data.getUint16(cur + 30, Endian.little);
      final commentLen = data.getUint16(cur + 32, Endian.little);
      final localOffset = data.getUint32(cur + 42, Endian.little);

      final name = utf8.decode(
        zipBytes.sublist(cur + 46, cur + 46 + nameLen),
        allowMalformed: true,
      );

      if (localOffset + 30 <= data.lengthInBytes) {
        final localNameLen = data.getUint16(localOffset + 26, Endian.little);
        final localExtraLen = data.getUint16(localOffset + 28, Endian.little);
        final dataStart = localOffset + 30 + localNameLen + localExtraLen;
        if (dataStart + compSize <= data.lengthInBytes) {
          final rawBytes = zipBytes.sublist(dataStart, dataStart + compSize);
          if (method == 0) {
            files[name] = rawBytes;
          } else if (method == 8) {
            try {
              files[name] = ZLibCodec(raw: true).decode(rawBytes);
            } catch (_) {
              files[name] = rawBytes;
            }
          }
        }
      }

      cur += 46 + nameLen + extraLen + commentLen;
    }
    return files;
  }

  /// Direktori publik tempat menyimpan/mencari file backup
  static Future<Directory> resolveBackupDirectory() async {
    if (Platform.isAndroid) {
      final candidates = [
        Directory('/storage/emulated/0/Download'),
        Directory('/storage/emulated/0/Documents'),
        Directory('/sdcard/Download'),
      ];
      for (final d in candidates) {
        try {
          if (d.existsSync()) return d;
          d.createSync(recursive: true);
          return d;
        } catch (_) {}
      }
      return Directory(SecurityService.resolveAppDirectory());
    }

    // Linux / Desktop
    final home = Platform.environment['HOME'];
    if (home != null && home.isNotEmpty) {
      final dl = Directory('$home/Downloads');
      try {
        if (!dl.existsSync()) dl.createSync(recursive: true);
        return dl;
      } catch (_) {}
    }
    return Directory(Directory.current.path);
  }

  /// Bangun byte ZIP cadangan lengkap (database + cookie + manifest + checksum).
  static ({List<int> bytes, String suggestedName}) buildBackupZipBytes({
    String? recoveryKey,
  }) {
    final db = LocalDbService.instance;
    final dbJson = db.exportBackupJson(recoveryKey: recoveryKey);
    final isEnc = recoveryKey != null && recoveryKey.trim().isNotEmpty;

    final cookieFile = File(SecurityService.deviceCookiePath);
    String cookieJson = '{}';
    if (cookieFile.existsSync()) {
      try {
        cookieJson = cookieFile.readAsStringSync();
      } catch (_) {}
    }

    final now = DateTime.now();
    final stamp =
        '${now.year.toString().padLeft(4, '0')}'
        '${now.month.toString().padLeft(2, '0')}'
        '${now.day.toString().padLeft(2, '0')}_'
        '${now.hour.toString().padLeft(2, '0')}'
        '${now.minute.toString().padLeft(2, '0')}'
        '${now.second.toString().padLeft(2, '0')}';

    final manifest = {
      'app': 'dfresto_mobile',
      'format': 'dfresto_backup_zip_v1',
      'created_at': now.toIso8601String(),
      'app_version': '1.3.5+15', // ponytail: hardcode; ganti ke PackageInfo bila sering lupa bump.
      'is_encrypted': isEnc,
      'summary': {
        'users_count': db.users.length,
        'menus_count': db.menus.length,
        'stock_items_count': db.stockItems.length,
        'transactions_count': db.transactions.length,
        'expenses_count': db.expenses.length,
      },
    };

    final checksum = {
      'database_sha256': Sha256.hashHex(dbJson),
      'cookie_sha256': Sha256.hashHex(cookieJson),
    };

    // Sertakan foto menu supaya pindah perangkat lewat file tetap lengkap.
    final photos = <String, List<int>>{};
    try {
      final dir = Directory(
        '${SecurityService.resolveAppDirectory()}/menu_photos',
      );
      if (dir.existsSync()) {
        for (final f in dir.listSync().whereType<File>()) {
          final name = f.uri.pathSegments.last;
          if (name.isEmpty) continue;
          photos['menu_photos/$name'] = f.readAsBytesSync();
        }
      }
    } catch (_) {}
    manifest['photos_count'] = photos.length;

    final zipBytes = createZip({
      'manifest.json': utf8.encode(jsonEncode(manifest)),
      'database.json': utf8.encode(dbJson),
      'device_cookie.json': utf8.encode(cookieJson),
      'checksum.json': utf8.encode(jsonEncode(checksum)),
      ...photos,
    });

    return (bytes: zipBytes, suggestedName: 'dfresto_backup_$stamp.zip');
  }

  /// Buat file arsip backup (.zip) utuh dari seluruh data perangkat.
  static Future<File> createBackupArchive({String? recoveryKey}) async {
    final built = buildBackupZipBytes(recoveryKey: recoveryKey);

    final targetDir = await resolveBackupDirectory();
    final outPath = '${targetDir.path}/${built.suggestedName}';
    final outFile = File(outPath);
    await outFile.writeAsBytes(built.bytes, flush: true);
    return outFile;
  }

  /// Tulis berkas bantuan (mis. template import) ke folder unduhan.
  /// Return path lengkap berkas yang tertulis.
  static Future<String> saveHelperFile(String name, List<int> bytes) async {
    final dir = await resolveBackupDirectory();
    final file = File('${dir.path}/$name');
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  }

  /// Simpan cadangan lewat dialog "Simpan Sebagai" bawaan OS (SAF di Android,
  /// kdialog/zenity di Linux). Return nama file yang tersimpan, null jika batal.
  static Future<String?> saveBackupViaExplorer({String? recoveryKey}) async {
    final built = buildBackupZipBytes(recoveryKey: recoveryKey);

    if (Platform.isAndroid || Platform.isIOS) {
      final saved = await _pickerChannel.invokeMethod('saveFile', {
        'name': built.suggestedName,
        'bytes': Uint8List.fromList(built.bytes),
      });
      return saved as String?;
    }

    if (Platform.isLinux) {
      for (final tool in [
        [
          'kdialog',
          '--getsavefilename',
          '${Directory.current.path}/${built.suggestedName}',
          '*.zip',
        ],
        [
          'zenity',
          '--file-selection',
          '--save',
          '--title=Simpan Backup Sebagai',
          '--filename=${Directory.current.path}/${built.suggestedName}',
          '--confirm-overwrite',
        ],
      ]) {
        try {
          final r = await Process.run(tool[0], tool.sublist(1));
          if (r.exitCode == 0) {
            final path = (r.stdout as String).trim();
            if (path.isNotEmpty) {
              final f = File(path.endsWith('.zip') ? path : '$path.zip');
              await f.writeAsBytes(built.bytes, flush: true);
              return f.path.split('/').last;
            }
            return null;
          }
          if (r.exitCode == 1) return null; // batal
        } catch (_) {
          continue;
        }
      }
      return null;
    }

    // Fallback: tulis langsung ke folder backup
    final f = await createBackupArchive(recoveryKey: recoveryKey);
    return f.path.split('/').last;
  }

  /// Pindai folder download / dokumen untuk mencari file backup .zip yang tersedia
  static Future<List<File>> listAvailableBackups() async {
    final list = <File>[];
    final seen = <String>{};

    final dirs = <Directory>[];
    try {
      dirs.add(await resolveBackupDirectory());
    } catch (_) {}
    try {
      dirs.add(Directory(SecurityService.resolveAppDirectory()));
    } catch (_) {}

    for (final d in dirs) {
      if (!d.existsSync()) continue;
      try {
        final entries = d.listSync();
        for (final e in entries) {
          if (e is File &&
              (e.path.endsWith('.zip') || e.path.endsWith('.dfresto'))) {
            if (seen.add(e.path)) {
              list.add(e);
            }
          }
        }
      } catch (_) {}
    }

    list.sort((a, b) {
      try {
        return b.lastModifiedSync().compareTo(a.lastModifiedSync());
      } catch (_) {
        return 0;
      }
    });

    return list;
  }

  /// Pulihkan data dari bytes ZIP langsung (dari file explorer native)
  static Future<Map<String, dynamic>> restoreFromZipBytes(
    List<int> bytes, {
    String? recoveryKey,
  }) async {
    final files = extractZip(bytes);

    if (!files.containsKey('database.json')) {
      throw const FormatException(
        'Arsip backup tidak memiliki database.json yang valid.',
      );
    }

    final dbJsonStr = utf8.decode(files['database.json']!);

    final isEncrypted = SecurityService.backupIsEncrypted(dbJsonStr);
    if (isEncrypted && (recoveryKey == null || recoveryKey.trim().isEmpty)) {
      throw const FormatException('NEED_RECOVERY_KEY');
    }

    // Kembalikan foto menu (kalau arsip membawanya).
    try {
      final dir = Directory(
        '${SecurityService.resolveAppDirectory()}/menu_photos',
      );
      if (!dir.existsSync()) dir.createSync(recursive: true);
      for (final entry in files.entries) {
        if (!entry.key.startsWith('menu_photos/')) continue;
        File('${dir.path}/${entry.key.split('/').last}')
            .writeAsBytesSync(entry.value);
      }
    } catch (_) {}

    if (files.containsKey('device_cookie.json')) {
      try {
        final cookieMap = Map<String, dynamic>.from(
          jsonDecode(utf8.decode(files['device_cookie.json']!)) as Map,
        );
        if (cookieMap.isNotEmpty) {
          await SecurityService.restoreDeviceCookie(cookieMap);
        }
      } catch (_) {}
    }

    final summary = await LocalDbService.instance.importBackupJson(
      dbJsonStr,
      recoveryKey: recoveryKey,
    );
    return summary;
  }

  /// Pulihkan data dari file ZIP backup.
  static Future<Map<String, dynamic>> restoreFromZip(
    File zipFile, {
    String? recoveryKey,
  }) async {
    if (!zipFile.existsSync()) {
      throw Exception('File backup tidak ditemukan: ${zipFile.path}');
    }

    final bytes = await zipFile.readAsBytes();
    return restoreFromZipBytes(bytes, recoveryKey: recoveryKey);
  }

  static int _crc32(List<int> bytes) {
    int crc = 0xffffffff;
    for (final b in bytes) {
      crc ^= b;
      for (int i = 0; i < 8; i++) {
        crc = (crc & 1 != 0) ? (0xedb88320 ^ (crc >>> 1)) : (crc >>> 1);
      }
    }
    return (crc ^ 0xffffffff) & 0xffffffff;
  }
}
