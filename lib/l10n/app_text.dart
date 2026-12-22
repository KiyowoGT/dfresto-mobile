import 'package:flutter/material.dart';

import '../services/locale_service.dart';
import 'phrases.dart';

/// Penterjemah teks antarmuka.
///
/// `AppText.tr(context, 'Teks Indonesia')` mengembalikan versi Inggris bila
/// bahasa aktif `en`, atau teks aslinya bila `id`. Kunci adalah literal
/// Indonesia sehingga pemakaian di widget tetap terbaca.
class AppText {
  static bool get _isEn => LocaleService.locale.value.languageCode == 'en';

  static String tr(BuildContext context, String indonesian) {
    if (!_isEn) return indonesian;
    final exact = kIdToEn[indonesian];
    if (exact != null) return exact;
    // Toleransi spasi/newline di ujung teks agar layout tidak berubah.
    final trimmed = indonesian.trim();
    final hit = kIdToEn[trimmed];
    if (hit == null) return indonesian;
    final start = indonesian.indexOf(trimmed);
    return indonesian.substring(0, start) +
        hit +
        indonesian.substring(start + trimmed.length);
  }

  /// Terjemahan dengan argumen posisional: `trf(ctx, 'Sisa {0} porsi', [qty])`.
  static String trf(
    BuildContext context,
    String indonesian,
    List<Object?> args,
  ) {
    var out = tr(context, indonesian);
    for (var i = 0; i < args.length; i++) {
      out = out.replaceAll('{$i}', '${args[i]}');
    }
    return out;
  }

  /// Terjemahan tanpa context (dipakai di service/formatter).
  static String trCode(String languageCode, String indonesian) {
    if (languageCode != 'en') return indonesian;
    return kIdToEn[indonesian] ?? indonesian;
  }
}
