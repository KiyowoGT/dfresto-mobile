import 'package:flutter/material.dart' as fm;

import '../l10n/app_text.dart';

/// `Text` yang otomatis diterjemahkan (ID → EN) sesuai bahasa aktif.
///
/// Dipakai lewat `import 'package:flutter/material.dart' hide Text;` lalu
/// `import '../shared/text.dart';` sehingga semua `Text('...')` yang sudah ada
/// ikut diterjemahkan tanpa mengubah tiap pemanggilan.
class Text extends fm.StatelessWidget {
  final String data;
  final fm.TextStyle? style;
  final fm.TextAlign? textAlign;
  final fm.TextDirection? textDirection;
  final fm.Locale? locale;
  final bool? softWrap;
  final fm.TextOverflow? overflow;
  final double? textScaleFactor;
  final fm.TextScaler? textScaler;
  final int? maxLines;
  final String? semanticsLabel;
  final fm.TextWidthBasis? textWidthBasis;
  final fm.TextHeightBehavior? textHeightBehavior;

  const Text(
    this.data, {
    super.key,
    this.style,
    this.textAlign,
    this.textDirection,
    this.locale,
    this.softWrap,
    this.overflow,
    this.textScaleFactor,
    this.textScaler,
    this.maxLines,
    this.semanticsLabel,
    this.textWidthBasis,
    this.textHeightBehavior,
  });

  @override
  fm.Widget build(fm.BuildContext context) {
    return fm.Text(
      AppText.tr(context, data),
      style: style,
      textAlign: textAlign,
      textDirection: textDirection,
      locale: locale,
      softWrap: softWrap,
      overflow: overflow,
      textScaleFactor: textScaleFactor,
      textScaler: textScaler,
      maxLines: maxLines,
      semanticsLabel: semanticsLabel == null
          ? null
          : AppText.tr(context, semanticsLabel!),
      textWidthBasis: textWidthBasis,
      textHeightBehavior: textHeightBehavior,
    );
  }
}
