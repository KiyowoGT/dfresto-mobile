import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart' hide Text;

import '../l10n/app_text.dart';
import '../shared/text.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:http/http.dart' as http;
import 'package:open_filex/open_filex.dart';
import 'package:permission_handler/permission_handler.dart';
import 'local_db_service.dart';

/// Service in-app update notifier untuk D'Fresto POS.
///
/// Menggunakan dua saluran update:
/// 1. Online  : Cek endpoint Firebase / URL publik yang berisi versi terbaru.
/// 2. Offline : Owner membagikan file APK via folder khusus, atau P2P QR/Link.
///
/// Semua pembaruan disimpan di metadata config sebagai [updateManifest].
class AppUpdateService {
  AppUpdateService._();
  static final AppUpdateService instance = AppUpdateService._();

  static const String defaultManifestUrl = 'https://dfresto-pos.vercel.app/manifest.json';

  /// Key metadata di local DB untuk manifest update
  static const String manifestKey = 'update_manifest';

  String? _cachedLatestVersion;
  String? _cachedDownloadUrl;
  String? _cachedChangelog;

  String? get latestVersion => _cachedLatestVersion;
  String? get downloadUrl => _cachedDownloadUrl;
  String? get changelog => _cachedChangelog;

  /// Versi aplikasi yang terpasang saat ini.
  Future<String> currentVersion() async {
    final info = await PackageInfo.fromPlatform();
    return info.version;
  }

  /// Membaca manifest yang tersimpan offline (dari P2P atau pull sebelumnya).
  Map<String, dynamic>? readOfflineManifest() {
    final raw = LocalDbService.instance.readMeta(manifestKey);
    if (raw == null) return null;
    try {
      return jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  /// Simpan manifest offline (dipanggil saat menerima share dari Owner/P2P).
  Future<void> saveOfflineManifest(Map<String, dynamic> manifest) async {
    await LocalDbService.instance.writeMeta(manifestKey, jsonEncode(manifest));
  }

  /// Cek update dari endpoint online (jika tersedia).
  ///
  /// Mengembalikan `true` bila ada versi lebih baru, `false` bila tidak, dan
  /// `null` bila gagal mencapai endpoint.
  Future<bool?> checkOnlineUpdate({String? customUrl}) async {
    final url = customUrl ?? defaultManifestUrl;
    if (url.isEmpty) return null; // belum dikonfigurasi saat build
    try {
      final res = await http
          .get(Uri.parse(url))
          .timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) return null;
      final manifest = jsonDecode(res.body) as Map<String, dynamic>;
      unawaited(saveOfflineManifest(manifest)); // simpan juga utk offline
      return await _evaluateManifest(manifest);
    } catch (_) {
      return null;
    }
  }

  /// Evaluasi manifest (dipakai juga untuk offline share / P2P).
  Future<bool> _evaluateManifest(Map<String, dynamic> manifest) async {
    final latest = (manifest['latest_version'] ?? '').toString();
    final url = (manifest['download_url'] ?? '').toString();
    final notes = (manifest['changelog'] ?? '').toString();

    if (latest.isEmpty) return false;

    _cachedLatestVersion = latest;
    _cachedDownloadUrl = url;
    _cachedChangelog = notes;

    final current = await currentVersion();
    return _isNewerVersion(latest, current);
  }

  /// Evaluasi manifest yang disimpan offline (dipanggil saat startup tanpa internet).
  Future<bool> checkOfflineUpdate() async {
    final manifest = readOfflineManifest();
    if (manifest == null) return false;
    return _evaluateManifest(manifest);
  }

  /// Bandingkan versi semantik (1.2.3 > 1.2.2).
  bool _isNewerVersion(String latest, String current) {
    List<int> parse(String v) =>
        v.split('.').map((s) => int.tryParse(s) ?? 0).toList();
    final a = parse(latest);
    final b = parse(current);
    for (var i = 0; i < 3; i++) {
      final av = i < a.length ? a[i] : 0;
      final bv = i < b.length ? b[i] : 0;
      if (av > bv) return true;
      if (av < bv) return false;
    }
    return false;
  }

  /// Unduh APK terbaru lalu buka installer Android.
  Future<bool> downloadAndInstall({
    void Function(int received, int total)? onProgress,
  }) async {
    final url = _cachedDownloadUrl;
    if (url == null || url.isEmpty) return false;

    // Android perlu izin install unknown apps
    if (Platform.isAndroid) {
      final status = await Permission.requestInstallPackages.status;
      if (!status.isGranted) {
        await Permission.requestInstallPackages.request();
      }
    }

    try {
      final req = http.Request('GET', Uri.parse(url));
      final res = await http.Client().send(req);
      final total = res.contentLength ?? 0;
      final dir = await Directory.systemTemp.createTemp('dfresto_update');
      final file = File('${dir.path}/dfresto_update.apk');

      var received = 0;
      final sink = file.openWrite();
      await for (final chunk in res.stream) {
        received += chunk.length;
        sink.add(chunk);
        onProgress?.call(received, total);
      }
      await sink.close();

      final result = await OpenFilex.open(file.path);
      return result.type == ResultType.done;
    } catch (_) {
      return false;
    }
  }

  /// Gabungkan manifest yang dikirim owner via P2P / share file.
  Future<bool> mergeRemoteManifest(String base64Manifest) async {
    try {
      final decoded = utf8.decode(base64Decode(base64Manifest));
      final manifest = jsonDecode(decoded) as Map<String, dynamic>;
      final existing = readOfflineManifest();
      final remoteLatest = (manifest['latest_version'] ?? '').toString();

      // Simpan yang terbaru saja
      if (existing == null ||
          _isNewerVersion(
            remoteLatest,
            (existing['latest_version'] ?? '0.0.0').toString(),
          )) {
        await saveOfflineManifest(manifest);
      }
      return await checkOfflineUpdate();
    } catch (_) {
      return false;
    }
  }
}

/// Widget banner notifikasi update yang bisa dipasang di scaffold utama.
class UpdateBanner extends StatelessWidget {
  final VoidCallback onInstall;
  final String latestVersion;
  final String? changelog;

  const UpdateBanner({
    super.key,
    required this.onInstall,
    required this.latestVersion,
    this.changelog,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFD62828), Color(0xFFE63946)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFD62828).withValues(alpha: 0.3),
            blurRadius: 12,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.system_update_alt_rounded,
              color: Colors.white,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Update Tersedia!',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  AppText.trf(
                    context,
                    'Versi {0} siap dipasang{1}',
                    [
                      latestVersion,
                      changelog != null && changelog!.isNotEmpty
                          ? ' • $changelog'
                          : '',
                    ],
                  ),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11.5,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            onPressed: onInstall,
            style: TextButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: const Color(0xFFD62828),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: const Text(
              'Pasang',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5),
            ),
          ),
        ],
      ),
    );
  }
}
