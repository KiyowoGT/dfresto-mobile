import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/services.dart' show SystemChannels;
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dfresto_mobile/main.dart';
import 'package:dfresto_mobile/models/models.dart';
import 'package:dfresto_mobile/screens/analytics_screen.dart';
import 'package:dfresto_mobile/screens/inventory_screen.dart';
import 'package:dfresto_mobile/screens/login_screen.dart';
import 'package:dfresto_mobile/screens/pos_screen.dart';
import 'package:dfresto_mobile/screens/settings_screen.dart';
import 'package:dfresto_mobile/screens/users_screen.dart';
import 'package:dfresto_mobile/services/auth_service.dart';
import 'package:dfresto_mobile/services/business_preset_service.dart';
import 'package:dfresto_mobile/services/local_db_service.dart';
import 'package:dfresto_mobile/services/locale_service.dart';
import 'package:dfresto_mobile/services/theme_service.dart';
import 'package:dfresto_mobile/theme/app_theme.dart';

import 'test_storage_helper.dart';

/// Menghasilkan tangkapan layar untuk lampiran laporan.
/// Jalankan: flutter test --update-goldens test/screenshots_test.dart
void main() {
  final storage = TestStorage();
  setUp(() async {
    await storage.setUp();
    await ThemeService.setDark(false);
    await LocaleService.update('id');
  });
  tearDown(() => storage.tearDown());

  Future<void> loadFontFamily(String family, List<String> paths) async {
    final loader = FontLoader(family);
    for (final p in paths) {
      final f = File(p);
      if (f.existsSync()) {
        final bytes = f.readAsBytesSync();
        loader.addFont(Future<ByteData>.value(ByteData.view(bytes.buffer)));
      }
    }
    await loader.load();
  }

  Future<void> loadFonts() async {
    const noto = '/usr/share/fonts/noto';
    final notoWeights = [
      '$noto/NotoSans-Regular.ttf',
      '$noto/NotoSans-Medium.ttf',
      '$noto/NotoSans-Bold.ttf',
      '$noto/NotoSans-Black.ttf',
      '$noto/NotoSans-Italic.ttf',
      '$noto/NotoSans-BoldItalic.ttf',
    ];
    await loadFontFamily('Roboto', notoWeights);
    await loadFontFamily('sans-serif', notoWeights);
    await loadFontFamily('Ahem', [
      '$noto/NotoSans-Regular.ttf',
      '$noto/NotoSans-Bold.ttf',
    ]);
    await loadFontFamily('monospace', [
      '$noto/NotoSans-Regular.ttf',
      '$noto/NotoSans-Bold.ttf',
    ]);
    await loadFontFamily('MaterialIcons', [
      '/home/alstear/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    ]);
    await loadFontFamily('DejaVu', [
      '/usr/share/fonts/TTF/DejaVuSans.ttf',
      '/usr/share/fonts/TTF/DejaVuSans-Bold.ttf',
    ]);
  }

  Future<void> precacheLogo(WidgetTester tester) async {
    final ctx = tester.element(find.byType(MaterialApp));
    await tester.runAsync(() async {
      await precacheImage(const AssetImage('assets/logo.png'), ctx);
    });
    await tester.pumpAndSettle();
  }

  Future<void> seed(WidgetTester tester) async {
    await tester.runAsync(() async {
      await loadFonts();
      await BusinessPresetService.instance.applyBusinessType(BusinessType.fnb);
      final db = LocalDbService.instance;
      final user = db.authenticate('owner', 'owner')!;

      await db.updateOwnCredentialsAndUnlock(
        id: user.id,
        newUsername: 'owner_demo',
        newPassword: 'PasswordDemo123',
      );
      final owner = db.authenticate('owner_demo', 'PasswordDemo123')!;
      AuthService.instance.login(owner);

      await db.saveStockItem(StockItemModel(
        id: 'stk_ayam',
        name: 'Ayam Potong',
        category: 'Bahan Baku',
        unit: 'kg',
        minStock: 10,
        currentStock: 24,
        pricePerUnit: 36000,
        createdAt: DateTime.now().toIso8601String(),
      ));
      await db.saveStockItem(StockItemModel(
        id: 'stk_beras',
        name: 'Beras Premium',
        category: 'Bahan Baku',
        unit: 'kg',
        minStock: 15,
        currentStock: 8,
        pricePerUnit: 14000,
        createdAt: DateTime.now().toIso8601String(),
      ));
      for (final m in [
        ['menu_ayam', 'Ayam Geprek', 18000, 'stk_ayam'],
        ['menu_nasi', 'Nasi Putih', 5000, null],
        ['menu_es', 'Es Teh Manis', 6000, null],
        ['menu_paket', 'Paket Hemat Geprek', 25000, 'stk_ayam'],
      ]) {
        await db.saveMenu(MenuItemModel(
          id: m[0]! as String,
          name: m[1]! as String,
          price: m[2]! as int,
          category: 'Makanan',
          stockMode: m[3] == null ? StockMode.none : StockMode.direct,
          stockItemId: m[3] as String?,
          createdAt: DateTime.now().toIso8601String(),
        ));
      }
      await db.saveTransaction(
        cashier: owner,
        cart: [
          OrderItemModel(menuId: 'menu_ayam', name: 'Ayam Geprek', price: 18000, qty: 3),
          OrderItemModel(menuId: 'menu_es', name: 'Es Teh Manis', price: 6000, qty: 3),
        ],
        total: 72000,
        cashReceived: 100000,
        paymentMethod: 'Tunai / Cash',
        takeaway: false,
      );
      await db.saveExpense(ExpenseModel(
        id: '',
        name: 'Gas LPG 3kg',
        category: 'Operasional',
        date: DateTime.now().toIso8601String(),
        amount: 45000,
        description: 'Isi ulang tabung',
        createdAt: DateTime.now().toIso8601String(),
      ));
    });
  }

  ThemeData withTestRoboto(ThemeData t) {
    final patch = const TextStyle(
      fontFamily: 'Roboto',
      fontFamilyFallback: ['DejaVu'],
    );
    ButtonStyle? fixBtn(ButtonStyle? s) {
      if (s == null) return null;
      return s.copyWith(
        textStyle: WidgetStatePropertyAll(
          (s.textStyle?.resolve({}) ?? const TextStyle()).merge(patch),
        ),
      );
    }

    return t.copyWith(
      textTheme: t.textTheme.apply(
        fontFamily: 'Roboto',
        fontFamilyFallback: const ['DejaVu'],
      ),
      primaryTextTheme: t.primaryTextTheme.apply(
        fontFamily: 'Roboto',
        fontFamilyFallback: const ['DejaVu'],
      ),
      appBarTheme: t.appBarTheme.copyWith(
        titleTextStyle: t.appBarTheme.titleTextStyle?.merge(patch),
        toolbarTextStyle: t.appBarTheme.toolbarTextStyle?.merge(patch),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: fixBtn(t.elevatedButtonTheme.style),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: fixBtn(t.outlinedButtonTheme.style),
      ),
      textButtonTheme: TextButtonThemeData(
        style: fixBtn(t.textButtonTheme.style),
      ),
      chipTheme: t.chipTheme.copyWith(
        labelStyle: t.chipTheme.labelStyle?.merge(patch),
        secondaryLabelStyle: t.chipTheme.secondaryLabelStyle?.merge(patch),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: fixBtn(t.segmentedButtonTheme.style),
      ),
    );
  }

  Widget wrapApp(
    Widget home, {
    ThemeMode themeMode = ThemeMode.light,
    Locale locale = const Locale('id'),
  }) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: withTestRoboto(AppTheme.build()),
      darkTheme: withTestRoboto(AppTheme.buildDark()),
      themeMode: themeMode,
      locale: locale,
      supportedLocales: const [Locale('id'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: home,
    );
  }

  Future<void> shot(WidgetTester tester, String name) async {
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('../docs/img/$name.png'),
    );
  }

  testWidgets('01 login', (tester) async {
    tester.view.physicalSize = const Size(900, 1700);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.runAsync(loadFonts);
    await tester.pumpWidget(wrapApp(const LoginScreen()));
    await precacheLogo(tester);
    await shot(tester, '01_login');
  });

  testWidgets('02 beranda', (tester) async {
    tester.view.physicalSize = const Size(900, 1700);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await seed(tester);
    await tester.pumpWidget(wrapApp(const MainShell()));
    await shot(tester, '02_beranda');
  });

  testWidgets('03 kasir', (tester) async {
    tester.view.physicalSize = const Size(900, 1700);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await seed(tester);
    await tester.pumpWidget(wrapApp(const MainShell()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kasir').last);
    await shot(tester, '03_kasir');
  });

  testWidgets('04 stok bahan', (tester) async {
    tester.view.physicalSize = const Size(900, 1700);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await seed(tester);
    await tester.pumpWidget(wrapApp(const InventoryScreen(initialTab: 'stok')));
    await shot(tester, '04_stok_bahan');
  });

  testWidgets('05 master menu', (tester) async {
    tester.view.physicalSize = const Size(900, 1700);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await seed(tester);
    await tester.pumpWidget(wrapApp(const InventoryScreen(initialTab: 'menu')));
    await shot(tester, '05_master_menu');
  });

  testWidgets('06 laporan', (tester) async {
    tester.view.physicalSize = const Size(900, 1700);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await seed(tester);
    await tester.pumpWidget(wrapApp(const AnalyticsScreen()));
    await shot(tester, '06_laporan');
  });

  testWidgets('07 pengguna', (tester) async {
    tester.view.physicalSize = const Size(900, 1700);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await seed(tester);
    await tester.pumpWidget(wrapApp(const UsersScreen()));
    await shot(tester, '07_pengguna');
  });

  testWidgets('08 pengaturan', (tester) async {
    tester.view.physicalSize = const Size(900, 1700);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await seed(tester);
    // Mock package_info_plus channel so About App dialog works in test
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('dev.fluttercommunity.plus/package_info'),
      (_) async => {
        'appName': "D'Fresto POS",
        'packageName': 'com.dfresto.pos',
        'version': '1.4.1',
        'buildNumber': '23',
      },
    );
    await tester.pumpWidget(wrapApp(const SettingsScreen()));
    await shot(tester, '08_pengaturan');
  });

  testWidgets('09 mode gelap inggris', (tester) async {
    tester.view.physicalSize = const Size(900, 1700);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await seed(tester);
    await tester.runAsync(() async {
      await ThemeService.setDark(true);
      await LocaleService.update('en');
    });
    await tester.pumpWidget(wrapApp(
      const MainShell(),
      themeMode: ThemeMode.dark,
      locale: const Locale('en'),
    ));
    await shot(tester, '09_mode_gelap_inggris');
  });

  testWidgets('10 pos gelap', (tester) async {
    tester.view.physicalSize = const Size(900, 1700);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await seed(tester);
    await tester.runAsync(() async {
      await ThemeService.setDark(true);
      await LocaleService.update('id');
    });
    await tester.pumpWidget(wrapApp(
      const PosScreen(),
      themeMode: ThemeMode.dark,
    ));
    await shot(tester, '10_kasir_gelap');
  });
}
