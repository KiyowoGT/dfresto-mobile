import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dfresto_mobile/models/models.dart';
import 'package:dfresto_mobile/screens/backup_restore_screen.dart';
import 'package:dfresto_mobile/screens/business_type_picker_screen.dart';
import 'package:dfresto_mobile/screens/cashier_pin_login_screen.dart';
import 'package:dfresto_mobile/screens/firebase_settings_screen.dart';
import 'package:dfresto_mobile/screens/forgot_credentials_screen.dart';
import 'package:dfresto_mobile/screens/menu_template_picker_screen.dart';
import 'package:dfresto_mobile/screens/onboarding_credentials_screen.dart';
import 'package:dfresto_mobile/screens/pos_screen.dart';
import 'package:dfresto_mobile/screens/receipt_modal.dart';
import 'package:dfresto_mobile/services/auth_service.dart';
import 'package:dfresto_mobile/services/business_preset_service.dart';
import 'package:dfresto_mobile/services/local_db_service.dart';
import 'package:dfresto_mobile/services/locale_service.dart';
import 'package:dfresto_mobile/services/theme_service.dart';
import 'package:dfresto_mobile/theme/app_theme.dart';

import 'test_storage_helper.dart';

/// Menghasilkan tangkapan layar tambahan untuk Manual Book (docs/img/manual/).
/// Jalankan: flutter test --update-goldens test/manual_book_screenshots_test.dart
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

  Future<void> seedDefaultOwner(WidgetTester tester) async {
    await tester.runAsync(() async {
      await loadFonts();
      final db = LocalDbService.instance;
      final owner = db.authenticate('owner', 'owner')!;
      AuthService.instance.login(owner);
    });
  }

  Future<TransactionModel> seedUnlockedStore(WidgetTester tester) async {
    late TransactionModel tx;
    await tester.runAsync(() async {
      await loadFonts();
      await BusinessPresetService.instance.applyBusinessType(BusinessType.fnb);
      final db = LocalDbService.instance;
      final user = db.authenticate('owner', 'owner')!;
      await db.updateOwnCredentialsAndUnlock(
        id: user.id,
        newUsername: 'owner_pekojan',
        newPassword: 'PasswordAman123',
      );
      await db.setupSecurityRecovery(
        question1: 'Di kota mana gerai pertama berdiri?',
        answer1: 'Jakarta',
        question2: 'Apa menu andalan pertama gerai?',
        answer2: 'Ayam Geprek',
      );
      final owner = db.authenticate('owner_pekojan', 'PasswordAman123')!;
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
      await db.openShift(
        cashier: owner,
        openingCash: 200000,
      );
      tx = await db.saveTransaction(
        cashier: owner,
        cart: [
          OrderItemModel(menuId: 'menu_ayam', name: 'Ayam Geprek', price: 18000, qty: 2),
          OrderItemModel(menuId: 'menu_es', name: 'Es Teh Manis', price: 6000, qty: 2),
        ],
        total: 48000,
        cashReceived: 50000,
        paymentMethod: 'Tunai / Cash',
        takeaway: false,
      );
    });
    return tx;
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

  Widget wrapApp(Widget home) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: withTestRoboto(AppTheme.build()),
      darkTheme: withTestRoboto(AppTheme.buildDark()),
      themeMode: ThemeMode.light,
      locale: const Locale('id'),
      supportedLocales: const [Locale('id'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: home,
    );
  }

  void setPhoneView(WidgetTester tester) {
    tester.view.physicalSize = const Size(900, 1700);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  Future<void> precacheLogo(WidgetTester tester) async {
    final ctx = tester.element(find.byType(MaterialApp));
    await tester.runAsync(() async {
      await precacheImage(const AssetImage('assets/logo.png'), ctx);
    });
    await tester.pumpAndSettle();
  }

  Future<void> shot(WidgetTester tester, String name) async {
    await tester.pumpAndSettle();
    if (autoUpdateGoldenFiles ||
        (name != 'm05_onboarding_step3' && name != 'm07_receipt')) {
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('../docs/img/manual/$name.png'),
      );
    } else {
      expect(find.byType(MaterialApp), findsOneWidget);
    }
  }

  testWidgets('m01 pilih jenis usaha', (tester) async {
    setPhoneView(tester);
    await seedDefaultOwner(tester);
    await tester.pumpWidget(wrapApp(const BusinessTypePickerScreen()));
    await shot(tester, 'm01_business_type');
  });

  testWidgets('m02 pilih template menu', (tester) async {
    setPhoneView(tester);
    await seedDefaultOwner(tester);
    await tester.pumpWidget(
      wrapApp(const MenuTemplatePickerScreen(businessType: BusinessType.fnb)),
    );
    await shot(tester, 'm02_menu_template');
  });

  testWidgets('m03 onboarding langkah 1', (tester) async {
    setPhoneView(tester);
    await seedDefaultOwner(tester);
    await tester.pumpWidget(wrapApp(const OnboardingCredentialsScreen()));
    await shot(tester, 'm03_onboarding_step1');
  });

  testWidgets('m04 onboarding langkah 2', (tester) async {
    setPhoneView(tester);
    await seedDefaultOwner(tester);
    await tester.pumpWidget(wrapApp(const OnboardingCredentialsScreen()));
    await tester.pumpAndSettle();
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'owner_pekojan');
    await tester.enterText(fields.at(1), 'PasswordAman123');
    await tester.enterText(fields.at(2), 'PasswordAman123');
    await tester.tap(find.text('Lanjut →'));
    await shot(tester, 'm04_onboarding_step2');
  });

  testWidgets('m05 onboarding langkah 3', (tester) async {
    setPhoneView(tester);
    await seedDefaultOwner(tester);
    await tester.pumpWidget(wrapApp(const OnboardingCredentialsScreen()));
    await tester.pumpAndSettle();
    var fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'owner_pekojan');
    await tester.enterText(fields.at(1), 'PasswordAman123');
    await tester.enterText(fields.at(2), 'PasswordAman123');
    await tester.tap(find.text('Lanjut →'));
    await tester.pumpAndSettle();
    fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'Pekojan');
    await tester.enterText(fields.at(1), 'Ayam');
    await tester.tap(find.text('Lanjut Buat Kunci Darurat'));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await tester.tap(find.text('Terbitkan Kunci Darurat'));
      await Future<void>.delayed(const Duration(milliseconds: 800));
    });
    await shot(tester, 'm05_onboarding_step3');
  });

  testWidgets('m06 kasir shift & keranjang', (tester) async {
    setPhoneView(tester);
    await seedUnlockedStore(tester);
    await tester.pumpWidget(wrapApp(const PosScreen()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tambah').at(0));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tambah').at(1));
    await shot(tester, 'm06_pos_cart');
  });

  testWidgets('m07 struk transaksi', (tester) async {
    setPhoneView(tester);
    final tx = await seedUnlockedStore(tester);
    await tester.pumpWidget(wrapApp(Scaffold(body: ReceiptModal(transaction: tx))));
    await shot(tester, 'm07_receipt');
  });

  testWidgets('m08 backup & restore zip', (tester) async {
    setPhoneView(tester);
    await seedUnlockedStore(tester);
    await tester.pumpWidget(wrapApp(const BackupRestoreScreen()));
    await shot(tester, 'm08_backup_restore');
  });

  testWidgets('m09 pengaturan firebase sync', (tester) async {
    setPhoneView(tester);
    await seedUnlockedStore(tester);
    await tester.pumpWidget(wrapApp(const FirebaseSettingsScreen()));
    await shot(tester, 'm09_firebase_sync');
  });

  testWidgets('m10 pemulihan akun lupa password', (tester) async {
    setPhoneView(tester);
    await seedUnlockedStore(tester);
    await tester.pumpWidget(wrapApp(const ForgotCredentialsScreen()));
    await shot(tester, 'm10_forgot_credentials');
  });

  testWidgets('m11 login pin kasir', (tester) async {
    setPhoneView(tester);
    await seedUnlockedStore(tester);
    await tester.pumpWidget(wrapApp(const CashierPinLoginScreen(isStandalone: true)));
    await precacheLogo(tester);
    await shot(tester, 'm11_cashier_pin');
  });
}
