import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dfresto_mobile/core/theme/app_theme_extension.dart';
import 'package:dfresto_mobile/main.dart';
import 'package:dfresto_mobile/screens/settings_screen.dart';
import 'package:dfresto_mobile/services/accessibility_service.dart';
import 'package:dfresto_mobile/services/auth_service.dart';
import 'package:dfresto_mobile/services/business_preset_service.dart';
import 'package:dfresto_mobile/services/local_db_service.dart';
import 'package:dfresto_mobile/services/theme_service.dart';
import 'package:dfresto_mobile/models/business_type.dart';
import 'package:dfresto_mobile/widgets/accessibility_floating_tab.dart';
import 'package:dfresto_mobile/widgets/accessibility_panel_sheet.dart';

import 'test_storage_helper.dart';

void main() {
  final storage = TestStorage();
  final ttsCalls = <MethodCall>[];

  setUp(() async {
    AuthService.instance.logout();
    await storage.setUp();
    await ThemeService.setDark(false);
    await AccessibilityService.instance.resetAll();
    await AccessibilityService.instance.setTabTopFraction(0.34);
    ttsCalls.clear();

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('dfresto/accessibility_tts'),
      (call) async {
        ttsCalls.add(call);
        if (call.method == 'speak' || call.method == 'stop' || call.method == 'isAvailable') {
          return true;
        }
        return null;
      },
    );
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('dfresto/accessibility_tts'),
      null,
    );
    storage.tearDown();
  });

  test('AccessibilityService menyimpan dan memuat preferensi ke LocalDbService', () async {
    final svc = AccessibilityService.instance;
    await svc.setTextScale(1.4);
    await svc.setHighContrast(true);
    await svc.setBoldText(true);
    await svc.setMonochrome(true);
    await svc.setReduceMotion(true);
    await svc.setLargeTouchTargets(true);
    await svc.setVoiceReader(true);
    await svc.setTabTopFraction(0.95); // clamped to 0.78

    expect(svc.state.activeCount, 7);
    expect(svc.state.tabTopFraction, 0.78);

    // Reload from persisted metadata
    await svc.load();
    expect(svc.state.textScale, 1.4);
    expect(svc.state.highContrast, isTrue);
    expect(svc.state.boldText, isTrue);
    expect(svc.state.monochrome, isTrue);
    expect(svc.state.reduceMotion, isTrue);
    expect(svc.state.largeTouchTargets, isTrue);
    expect(svc.state.voiceReader, isTrue);

    await svc.resetAll();
    expect(svc.state.activeCount, 0);
    expect(svc.state.tabTopFraction, 0.78);
  });

  testWidgets('Tombol DISABILITAS tampil di tepi kanan, bisa digeser, dan seluruh kontrol panel berfungsi', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.runAsync(() async {
      await BusinessPresetService.instance.applyBusinessType(BusinessType.fnb);
      final db = LocalDbService.instance;
      final owner = db.authenticate('owner', 'owner')!;
      await db.updateOwnCredentialsAndUnlock(
        id: owner.id,
        newUsername: 'owner_test',
        newPassword: 'PasswordAman123',
      );
      AuthService.instance.login(db.authenticate('owner_test', 'PasswordAman123')!);
    });

    await tester.pumpWidget(const DFrestoMobileApp());
    await tester.pumpAndSettle();

    final tabFinder = find.byKey(const Key('accessibility_floating_tab'));
    expect(tabFinder, findsOneWidget);
    expect(find.text('DISABILITAS'), findsOneWidget);

    // Geser tombol secara vertikal di tepi kanan
    final beforePos = tester.getTopLeft(tabFinder);
    await tester.drag(tabFinder, const Offset(0, 120));
    await tester.pumpAndSettle();
    final afterPos = tester.getTopLeft(tabFinder);
    expect(afterPos.dy, greaterThan(beforePos.dy));

    // Ketuk tombol DISABILITAS untuk membuka bottom sheet
    await tester.tap(tabFinder);
    await tester.pumpAndSettle();
    expect(find.byType(AccessibilityPanelSheet), findsOneWidget);
    expect(find.text('Menu Aksesibilitas'), findsOneWidget);

    // 1. Perbesar Teks 140%
    await tester.tap(find.text('Ekstra'));
    await tester.pumpAndSettle();
    expect(AccessibilityService.instance.state.textScale, 1.4);

    // Verifikasi MediaQuery textScaler di pohon widget utama
    final shellCtx = tester.element(find.byType(MainShell));
    expect(MediaQuery.textScalerOf(shellCtx).scale(10), closeTo(14.0, 0.01));

    // 2. Aktifkan Pembaca Suara & Bacakan Layar Ini
    await tester.tap(find.text('Pembaca Suara (TTS)'));
    await tester.pumpAndSettle();
    expect(AccessibilityService.instance.state.voiceReader, isTrue);

    await tester.tap(find.text('Bacakan Layar Ini'));
    await tester.pumpAndSettle();
    expect(ttsCalls.any((c) => c.method == 'speak'), isTrue);

    await tester.tap(find.text('Hentikan'));
    await tester.pumpAndSettle();
    expect(ttsCalls.any((c) => c.method == 'stop'), isTrue);

    // 3. Kontras Tinggi
    await tester.ensureVisible(find.text('Kontras Tinggi'));
    await tester.tap(find.text('Kontras Tinggi'));
    await tester.pumpAndSettle();
    expect(AccessibilityService.instance.state.highContrast, isTrue);
    expect(Theme.of(tester.element(find.byType(MainShell))).extension<AppThemeTokens>()!.textDark, Colors.black);

    // 4. Teks Tebal, Monokrom, Target Sentuh Besar, Kurangi Animasi
    for (final label in [
      'Teks Tebal',
      'Mode Monokrom (Buta Warna)',
      'Target Sentuh Besar',
      'Kurangi Animasi',
    ]) {
      await tester.ensureVisible(find.text(label));
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }

    final s = AccessibilityService.instance.state;
    expect(s.boldText, isTrue);
    expect(s.monochrome, isTrue);
    expect(s.largeTouchTargets, isTrue);
    expect(s.reduceMotion, isTrue);
    expect(s.activeCount, 7);

    final updatedCtx = tester.element(find.byType(MainShell));
    expect(MediaQuery.boldTextOf(updatedCtx), isTrue);
    expect(MediaQuery.disableAnimationsOf(updatedCtx), isTrue);
    expect(find.byType(ColorFiltered), findsWidgets);

    // 5. Reset mengembalikan ke 0 fitur aktif
    await tester.ensureVisible(find.text('Reset'));
    await tester.tap(find.text('Reset'));
    await tester.pumpAndSettle();
    expect(AccessibilityService.instance.state.activeCount, 0);

    // 6. Tutup panel
    await tester.tap(find.byTooltip('Tutup'));
    await tester.pumpAndSettle();
    expect(find.byType(AccessibilityPanelSheet), findsNothing);
    expect(find.byType(AccessibilityFloatingTab), findsOneWidget);
  });

  testWidgets('Mode Gelap + Kontras Tinggi + Teks 140% dan akses dari SettingsScreen berjalan tanpa overflow', (tester) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.runAsync(() async {
      await ThemeService.setDark(true);
      await AccessibilityService.instance.setTextScale(1.4);
      await AccessibilityService.instance.setHighContrast(true);
      await BusinessPresetService.instance.applyBusinessType(BusinessType.fnb);
      final db = LocalDbService.instance;
      final owner = db.authenticate('owner', 'owner')!;
      await db.updateOwnCredentialsAndUnlock(
        id: owner.id,
        newUsername: 'owner_hc',
        newPassword: 'PasswordAman123',
      );
      AuthService.instance.login(db.authenticate('owner_hc', 'PasswordAman123')!);
    });

    await tester.pumpWidget(const DFrestoMobileApp());
    await tester.pumpAndSettle();

    final shellCtx = tester.element(find.byType(MainShell));
    final tokens = Theme.of(shellCtx).extension<AppThemeTokens>()!;
    expect(tokens.isDark, isTrue);
    expect(tokens.background, Colors.black);
    expect(tokens.textDark, Colors.white);

    // Buka Pengaturan dan masuk ke Aksesibilitas Disabilitas
    await tester.tap(find.text('Pengaturan').last);
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsOneWidget);

    final settingsScroll = find.descendant(
      of: find.byType(SettingsScreen),
      matching: find.byType(Scrollable),
    );
    for (var i = 0; i < 6 && find.text('Aksesibilitas Disabilitas').evaluate().isEmpty; i++) {
      await tester.drag(settingsScroll, const Offset(0, -400));
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.ensureVisible(find.text('Aksesibilitas Disabilitas'));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.text('Aksesibilitas Disabilitas'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(AccessibilityPanelSheet), findsOneWidget);
  });
}
