import 'package:flutter/material.dart';
import 'local_db_service.dart';

/// Menyimpan preferensi tema terang/gelap di penyimpanan lokal (`LocalDbService`)
/// agar pilihan tetap bertahan setelah logout/login.
class ThemeService {
  static const _key = 'dfresto_dark_theme';
  static final mode = ValueNotifier<ThemeMode>(ThemeMode.light);

  static bool get isDark => mode.value == ThemeMode.dark;

  static Future<void> load() async {
    final raw = LocalDbService.instance.readMeta(_key);
    mode.value = (raw == 'true') ? ThemeMode.dark : ThemeMode.light;
  }

  static Future<void> setDark(bool value) async {
    mode.value = value ? ThemeMode.dark : ThemeMode.light;
    await LocalDbService.instance.writeMeta(_key, value ? 'true' : 'false');
  }
}
