import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:dfresto_mobile/l10n/phrases.dart';

/// Penjaga cakupan terjemahan: setiap teks yang tampil di layar wajib punya
/// padanan Inggris, kecuali yang memang bukan bahasa (angka, placeholder,
/// contoh kredensial).
void main() {
  const allowed = <String>{
    '0', '1', '2', '3', '8', '03', '123456', '••••••••',
    'AIzaSy...', 'DFR-XXXX-XXXX-XXXX-XXXX', 'dfresto://invite?...',
    'owner', 'budi_kasir', 'project-id-anda', 'menu-photos', 'ekor, kg, liter',
    'English', 'Indonesia', 'VOID', 'QRIS / Nontunai',
  };

  test('semua teks Text() punya terjemahan Inggris', () {
    final missing = <String>[];
    final files = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .where((f) => !f.path.contains('l10n/'))
        .where((f) => !f.path.contains('shared/text.dart'));

    for (final f in files) {
      final src = f.readAsStringSync();
      for (final lit in _literals(src)) {
        if (allowed.contains(lit)) continue;
        final key = kIdToEn.containsKey(lit) ? lit : lit.trim();
        if (kIdToEn.containsKey(key)) continue;
        missing.add('${f.path}: $lit');
      }
    }

    expect(missing, isEmpty, reason: 'Teks belum diterjemahkan:\n${missing.join('\n')}');
  });
}

String _unescape(String raw) => raw
    .replaceAll(r"\'", "'")
    .replaceAll(r'\$', r'$')
    .replaceAll(r'\n', '\n')
    .replaceAll(r'\t', '\t')
    .replaceAll(r'\\', r'\');

/// Ambil literal string yang berada di dalam Text( ... ) dan AppText.tr/trf.
Iterable<String> _literals(String src) sync* {
  final patterns = <RegExp>[
    RegExp(r"\bText\(\s*'((?:[^'\\]|\\.)*)'"),
    RegExp(r"AppText\.tr\(\s*(?:context|ctx)\s*,\s*'((?:[^'\\]|\\.)*)'"),
    RegExp(r"AppText\.trf\(\s*(?:context|ctx)\s*,\s*'((?:[^'\\]|\\.)*)'"),
  ];
  for (final re in patterns) {
    for (final m in re.allMatches(src)) {
      final raw = m.group(1)!;
      yield _unescape(raw);
    }
  }
}
