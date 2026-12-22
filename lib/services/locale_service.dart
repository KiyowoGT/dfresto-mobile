import 'package:flutter/material.dart';
import 'local_db_service.dart';

/// Menyimpan preferensi bahasa (`id` / `en`) di penyimpanan lokal (`LocalDbService`)
/// dan mengumumkan perubahan secara reaktif ke `MaterialApp.locale`.
class LocaleService {
  static const _key = 'dfresto_language';
  static final locale = ValueNotifier<Locale>(const Locale('id'));

  static String get currentCode => locale.value.languageCode;

  static Future<void> load() async {
    final saved = LocalDbService.instance.readMeta(_key);
    final code = (saved == 'en') ? 'en' : 'id';
    locale.value = Locale(code);
  }

  static Future<void> update(String code) async {
    final normalized = (code == 'en') ? 'en' : 'id';
    locale.value = Locale(normalized);
    await LocalDbService.instance.writeMeta(_key, normalized);
  }
}
