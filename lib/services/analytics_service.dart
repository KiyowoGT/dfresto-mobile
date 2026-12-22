import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

/// Wrapper aman untuk Firebase Analytics (Modul 11).
/// Jika `google-services.json` / `firebase_options.dart` belum dipasang,
/// inisialisasi gagal dengan aman tanpa membuat aplikasi crash.
class AnalyticsService {
  static FirebaseAnalytics? _instance;
  static bool _initialized = false;

  static bool get isEnabled => _initialized && _instance != null;

  static Future<void> initializeSafe() async {
    if (_initialized) return;
    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp();
      }
      _instance = FirebaseAnalytics.instance;
      await _instance?.setAnalyticsCollectionEnabled(true);
      _initialized = true;
    } catch (e) {
      // Aman diabaikan saat google-services.json belum tersedia atau di test environment.
      if (kDebugMode) {
        debugPrint('Firebase Analytics skipped (safe fallback): $e');
      }
      _instance = null;
      _initialized = false;
    }
  }

  static Future<void> logScreenView(String screenName) async {
    if (!isEnabled) return;
    try {
      await _instance?.logScreenView(screenName: screenName);
    } catch (_) {}
  }

  static Future<void> logEvent(
    String name, {
    Map<String, Object>? parameters,
  }) async {
    if (!isEnabled) return;
    try {
      await _instance?.logEvent(name: name, parameters: parameters);
    } catch (_) {}
  }
}
