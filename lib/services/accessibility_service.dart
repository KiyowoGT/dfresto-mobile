import 'dart:convert';

import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'local_db_service.dart';
import 'locale_service.dart';

@immutable
class AccessibilityState {
  final double textScale;
  final bool highContrast;
  final bool boldText;
  final bool monochrome;
  final bool reduceMotion;
  final bool largeTouchTargets;
  final bool voiceReader;
  final double tabTopFraction;

  const AccessibilityState({
    this.textScale = 1.0,
    this.highContrast = false,
    this.boldText = false,
    this.monochrome = false,
    this.reduceMotion = false,
    this.largeTouchTargets = false,
    this.voiceReader = false,
    this.tabTopFraction = 0.34,
  });

  int get activeCount {
    var count = 0;
    if ((textScale - 1.0).abs() > 0.01) count++;
    if (highContrast) count++;
    if (boldText) count++;
    if (monochrome) count++;
    if (reduceMotion) count++;
    if (largeTouchTargets) count++;
    if (voiceReader) count++;
    return count;
  }

  bool get hasAnyActive => activeCount > 0;

  AccessibilityState copyWith({
    double? textScale,
    bool? highContrast,
    bool? boldText,
    bool? monochrome,
    bool? reduceMotion,
    bool? largeTouchTargets,
    bool? voiceReader,
    double? tabTopFraction,
  }) {
    return AccessibilityState(
      textScale: textScale ?? this.textScale,
      highContrast: highContrast ?? this.highContrast,
      boldText: boldText ?? this.boldText,
      monochrome: monochrome ?? this.monochrome,
      reduceMotion: reduceMotion ?? this.reduceMotion,
      largeTouchTargets: largeTouchTargets ?? this.largeTouchTargets,
      voiceReader: voiceReader ?? this.voiceReader,
      tabTopFraction: tabTopFraction ?? this.tabTopFraction,
    );
  }

  Map<String, dynamic> toMap() => {
        'textScale': textScale,
        'highContrast': highContrast,
        'boldText': boldText,
        'monochrome': monochrome,
        'reduceMotion': reduceMotion,
        'largeTouchTargets': largeTouchTargets,
        'voiceReader': voiceReader,
        'tabTopFraction': tabTopFraction,
      };

  factory AccessibilityState.fromMap(Map<String, dynamic> m) {
    final scale = (m['textScale'] as num?)?.toDouble() ?? 1.0;
    final frac = (m['tabTopFraction'] as num?)?.toDouble() ?? 0.34;
    return AccessibilityState(
      textScale: scale.clamp(1.0, 1.4),
      highContrast: m['highContrast'] == true,
      boldText: m['boldText'] == true,
      monochrome: m['monochrome'] == true,
      reduceMotion: m['reduceMotion'] == true,
      largeTouchTargets: m['largeTouchTargets'] == true,
      voiceReader: m['voiceReader'] == true,
      tabTopFraction: frac.clamp(0.14, 0.78),
    );
  }
}

/// Mengelola preferensi aksesibilitas disabilitas dan TTS native Android.
class AccessibilityService extends ChangeNotifier {
  static final AccessibilityService instance = AccessibilityService._();
  AccessibilityService._();

  static const _metaKey = 'a11y_settings';
  static const _ttsChannel = MethodChannel('dfresto/accessibility_tts');

  AccessibilityState _state = const AccessibilityState();
  AccessibilityState get state => _state;

  Future<void> load() async {
    try {
      final raw = LocalDbService.instance.readMeta(_metaKey);
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        _state = AccessibilityState.fromMap(decoded);
        notifyListeners();
      }
    } catch (_) {
      // Abaikan metadata rusak dan pertahankan nilai default.
    }
  }

  Future<void> _update(AccessibilityState next) async {
    _state = next;
    notifyListeners();
    try {
      await LocalDbService.instance.writeMeta(_metaKey, jsonEncode(next.toMap()));
    } catch (_) {
      // Abaikan bila DB lokal belum diinisialisasi pada skenario tes terisolasi.
    }
  }

  Future<void> setTextScale(double scale) =>
      _update(_state.copyWith(textScale: scale.clamp(1.0, 1.4)));

  Future<void> setHighContrast(bool value) =>
      _update(_state.copyWith(highContrast: value));

  Future<void> setBoldText(bool value) =>
      _update(_state.copyWith(boldText: value));

  Future<void> setMonochrome(bool value) =>
      _update(_state.copyWith(monochrome: value));

  Future<void> setReduceMotion(bool value) =>
      _update(_state.copyWith(reduceMotion: value));

  Future<void> setLargeTouchTargets(bool value) =>
      _update(_state.copyWith(largeTouchTargets: value));

  Future<void> setVoiceReader(bool value) =>
      _update(_state.copyWith(voiceReader: value));

  Future<void> setTabTopFraction(double fraction) =>
      _update(_state.copyWith(tabTopFraction: fraction.clamp(0.14, 0.78)));

  Future<void> resetAll() async {
    await stopSpeaking();
    await _update(AccessibilityState(tabTopFraction: _state.tabTopFraction));
  }

  /// Membacakan teks lewat Android TextToSpeech dan mengumumkan ke TalkBack.
  Future<bool> speak(String text, {BuildContext? context}) async {
    final clean = text.trim();
    if (clean.isEmpty) return false;
    if (context != null) {
      try {
        SemanticsService.sendAnnouncement(
          View.of(context),
          clean,
          TextDirection.ltr,
        );
      } catch (_) {}
    }
    try {
      final lang = LocaleService.locale.value.languageCode;
      final ok = await _ttsChannel.invokeMethod<bool>('speak', {
        'text': clean,
        'locale': lang,
      });
      return ok ?? false;
    } on MissingPluginException {
      return false;
    } catch (_) {
      return false;
    }
  }

  Future<void> announceIfEnabled(String text, {BuildContext? context}) async {
    if (!_state.voiceReader) return;
    await speak(text, context: context);
  }

  Future<void> stopSpeaking() async {
    try {
      await _ttsChannel.invokeMethod<bool>('stop');
    } catch (_) {}
  }

  /// Mengumpulkan teks terbaca dari layar aktif di bawah sheet agar bisa dibacakan TTS.
  static String collectScreenSummary(BuildContext? rootContext) {
    if (rootContext == null) return '';
    final seen = <String>{};
    final parts = <String>[];

    void visit(Element el) {
      if (parts.length >= 25) return;
      final w = el.widget;
      String? candidate;
      if (w is Text && w.data != null) {
        candidate = w.data!.trim();
      } else if (w is Semantics && w.properties.label != null) {
        candidate = w.properties.label!.trim();
      }
      if (candidate != null &&
          candidate.length > 1 &&
          candidate != 'DISABILITAS' &&
          !seen.contains(candidate)) {
        seen.add(candidate);
        parts.add(candidate);
      }
      el.visitChildren(visit);
    }

    rootContext.visitChildElements(visit);
    return parts.join('. ');
  }
}
