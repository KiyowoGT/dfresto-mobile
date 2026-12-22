import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'package:dfresto_mobile/l10n/app_text.dart';
import 'package:dfresto_mobile/services/analytics_service.dart';
import 'package:dfresto_mobile/services/auth_service.dart';
import 'package:dfresto_mobile/services/local_db_service.dart';
import 'package:dfresto_mobile/services/locale_service.dart';
import 'package:dfresto_mobile/services/theme_service.dart';

import 'test_storage_helper.dart';

void main() {
  final storage = TestStorage();
  setUp(() => storage.setUp());
  tearDown(() => storage.tearDown());

  test('ThemeService menyimpan preferensi tema dan bertahan setelah logout', () async {
    await ThemeService.setDark(true);
    expect(ThemeService.mode.value, ThemeMode.dark);

    // Simulasi logout lalu load ulang dari storage
    AuthService.instance.logout();
    ThemeService.mode.value = ThemeMode.light;
    await ThemeService.load();
    expect(ThemeService.mode.value, ThemeMode.dark);
  });

  test('LocaleService menyimpan bahasa id/en dan persisten', () async {
    await LocaleService.update('en');
    expect(LocaleService.locale.value, const Locale('en'));

    LocaleService.locale.value = const Locale('id');
    await LocaleService.load();
    expect(LocaleService.locale.value, const Locale('en'));
  });

  test('AnalyticsService.initializeSafe tidak crash tanpa google-services.json', () async {
    await AnalyticsService.initializeSafe();
    await AnalyticsService.logScreenView('test_screen');
    expect(AnalyticsService.isEnabled, isA<bool>());
  });

  testWidgets('AppText merespons perubahan LocaleService ke EN dan ID', (tester) async {
    await tester.runAsync(() => LocaleService.update('id'));
    await tester.pumpWidget(
      ValueListenableBuilder<Locale>(
        valueListenable: LocaleService.locale,
        builder: (context, loc, _) => MaterialApp(
          locale: loc,
          supportedLocales: const [Locale('id'), Locale('en')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: Builder(
            builder: (ctx) => Text(AppText.tr(ctx, 'Mode Gelap')),
          ),
        ),
      ),
    );
    expect(find.text('Mode Gelap'), findsOneWidget);

    await tester.runAsync(() => LocaleService.update('en'));
    await tester.pumpAndSettle();
    expect(find.text('Dark Mode'), findsOneWidget);
  });

  test('LocalDbService.deleteUser menolak hapus owner terakhir', () async {
    final db = LocalDbService.instance;
    final owner = db.users.firstWhere((u) => u.role == 'owner');
    expect(
      () => db.deleteUser(owner.id),
      throwsA(isA<Exception>()),
    );
  });
}
