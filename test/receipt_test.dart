import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dfresto_mobile/models/models.dart';
import 'package:dfresto_mobile/screens/receipt_modal.dart';
import 'package:dfresto_mobile/screens/settings_screen.dart';
import 'package:dfresto_mobile/services/auth_service.dart';
import 'package:dfresto_mobile/services/local_db_service.dart';
import 'package:dfresto_mobile/services/receipt_service.dart';
import 'package:dfresto_mobile/services/theme_service.dart';
import 'package:dfresto_mobile/theme/app_theme.dart';
import 'package:dfresto_mobile/widgets/thermal_receipt_card.dart';

import 'test_storage_helper.dart';

void main() {
  final storage = TestStorage();
  final receiptCalls = <MethodCall>[];
  String? copiedText;

  TransactionModel sampleTx({bool voided = false}) => TransactionModel(
        id: 'trx_1',
        invoice: 'INV-20261222-0001',
        userId: 'u_owner',
        cashierName: 'Owner',
        date: '2026-12-22T01:15:00.000Z',
        total: 43000,
        discount: 5000,
        cashReceived: 50000,
        changeAmount: 7000,
        paymentMethod: 'Tunai / Cash',
        takeaway: true,
        items: const [
          OrderItemModel(
            menuId: 'm1',
            name: 'Ayam Geprek',
            price: 18000,
            qty: 2,
            note: 'Pedas sedang',
          ),
          OrderItemModel(
            menuId: 'm2',
            name: 'Es Teh Manis',
            price: 6000,
            qty: 2,
          ),
        ],
        voided: voided,
        voidReason: voided ? 'Salah input' : '',
        voidedBy: voided ? 'Owner' : '',
        voidedAt: voided ? '2026-12-22T01:20:00.000Z' : '',
      );

  setUp(() async {
    AuthService.instance.logout();
    await storage.setUp();
    await ThemeService.setDark(false);
    await ReceiptService.instance.resetConfig();
    receiptCalls.clear();
    copiedText = null;

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('dfresto/receipt'),
      (call) async {
        receiptCalls.add(call);
        if (call.method == 'saveReceiptPdf') {
          return 'struk_INV-20261222-0001.pdf';
        }
        return true;
      },
    );

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          final args = call.arguments as Map<Object?, Object?>?;
          copiedText = args?['text']?.toString();
        }
        return null;
      },
    );
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('dfresto/receipt'), null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
    storage.tearDown();
  });

  test('ReceiptConfig default kosong/umum dan tersimpan ke LocalDbService', () async {
    final svc = ReceiptService.instance;
    expect(svc.config.storeName, "D'Fresto POS");
    expect(svc.config.address, isEmpty);
    expect(svc.config.phone, isEmpty);
    expect(svc.config.footer, 'Terima kasih atas kunjungan Anda.');

    await svc.saveConfig(const ReceiptConfig(
      storeName: 'Warung Uji',
      address: 'Jl. Merdeka No. 10',
      phone: '08123456789',
      footer: 'Sampai jumpa lagi',
    ));
    await svc.load();
    expect(svc.config.storeName, 'Warung Uji');
    expect(svc.config.address, 'Jl. Merdeka No. 10');
    expect(svc.config.phone, '08123456789');
    expect(svc.config.footer, 'Sampai jumpa lagi');
  });

  test('formatPlainText menyusun struk 32 kolom lengkap termasuk diskon, catatan, dan void', () {
    final normalText = ReceiptService.formatPlainText(
      sampleTx(),
      const ReceiptConfig(),
    );
    expect(normalText, contains("D'Fresto POS"));
    expect(normalText, contains('INV-20261222-0001'));
    expect(normalText, contains('Ayam Geprek'));
    expect(normalText, contains('Pedas sedang'));
    expect(normalText, contains('Diskon'));
    expect(normalText, contains('TOTAL'));
    expect(normalText, contains('Rp 43.000'));
    expect(normalText, contains('Rp 7.000'));
    expect(normalText, contains('Dibungkus'));
    expect(
      normalText.replaceAll(RegExp(r'\s+'), ' '),
      contains('Terima kasih atas kunjungan Anda.'),
    );
    expect(normalText, isNot(contains('TRANSAKSI DIBATALKAN')));

    final voidText = ReceiptService.formatPlainText(
      sampleTx(voided: true),
      const ReceiptConfig(
        storeName: 'Gerai A',
        address: 'Jl. Sudirman 5',
        phone: '08120000111',
      ),
    );
    expect(voidText, contains('Gerai A'));
    expect(voidText, contains('Jl. Sudirman 5'));
    expect(voidText, contains('08120000111'));
    expect(voidText, contains('TRANSAKSI DIBATALKAN'));
    expect(voidText, contains('Salah input'));
  });

  testWidgets('ReceiptModal menampilkan struk thermal dan semua tombol cetak/simpan/bagikan bekerja', (tester) async {
    tester.view.physicalSize = const Size(900, 1700);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(),
        home: Scaffold(body: ReceiptModal(transaction: sampleTx())),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(ThermalReceiptCard), findsOneWidget);
    expect(find.text("D'Fresto POS"), findsOneWidget);
    expect(find.text('Ayam Geprek'), findsOneWidget);
    expect(find.text('Rp 43.000'), findsOneWidget);

    await tester.tap(find.text('Cetak / PDF'));
    await tester.pumpAndSettle();
    expect(receiptCalls.any((c) => c.method == 'printReceipt'), isTrue);

    await tester.tap(find.text('Simpan PDF'));
    await tester.pumpAndSettle();
    expect(receiptCalls.any((c) => c.method == 'saveReceiptPdf'), isTrue);
    expect(find.textContaining('Struk PDF disimpan:'), findsOneWidget);

    await tester.tap(find.text('Bagikan Struk'));
    await tester.pumpAndSettle();
    expect(find.text('Bagikan Gambar Struk (PNG)'), findsOneWidget);
    expect(find.text('Bagikan Teks Struk'), findsOneWidget);
    expect(find.text('Salin Teks Struk'), findsOneWidget);

    await tester.tap(find.text('Bagikan Teks Struk'));
    await tester.pumpAndSettle();
    expect(receiptCalls.any((c) => c.method == 'shareText'), isTrue);

    await tester.tap(find.text('Bagikan Struk'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Salin Teks Struk'));
    await tester.pumpAndSettle();
    expect(copiedText, contains('INV-20261222-0001'));
  });

  testWidgets('ReceiptModal tetap rapi di mode gelap dan teks 140% untuk transaksi void', (tester) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.buildDark(),
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(400, 700),
            textScaler: TextScaler.linear(1.4),
          ),
          child: Scaffold(
            body: ReceiptModal(
              transaction: sampleTx(voided: true),
              fromHistory: true,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Struk Dibatalkan'), findsOneWidget);
    expect(find.text('TRANSAKSI DIBATALKAN'), findsOneWidget);
    expect(find.text('Tutup'), findsOneWidget);
  });

  testWidgets('SettingsScreen dapat mengubah dan menyimpan Identitas Struk', (tester) async {
    tester.view.physicalSize = const Size(900, 1700);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.runAsync(() async {
      final db = LocalDbService.instance;
      final owner = db.authenticate('owner', 'owner')!;
      await db.updateOwnCredentialsAndUnlock(
        id: owner.id,
        newUsername: 'owner_rcpt',
        newPassword: 'PasswordAman123',
      );
      AuthService.instance.login(db.authenticate('owner_rcpt', 'PasswordAman123')!);
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(),
        home: const SettingsScreen(),
      ),
    );
    await tester.pumpAndSettle();

    final settingsScroll = find.byType(Scrollable).first;
    for (var i = 0; i < 8 && find.text('Identitas Struk').evaluate().isEmpty; i++) {
      await tester.drag(settingsScroll, const Offset(0, -350));
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.ensureVisible(find.text('Identitas Struk'));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.text('Identitas Struk'));
    await tester.pumpAndSettle();

    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'DFresto Pekojan');
    await tester.enterText(fields.at(1), 'Jl. Pekojan III No. 9');
    await tester.enterText(fields.at(2), '081299998888');
    await tester.enterText(fields.at(3), 'Selamat menikmati');
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();

    expect(ReceiptService.instance.config.storeName, 'DFresto Pekojan');
    expect(ReceiptService.instance.config.address, 'Jl. Pekojan III No. 9');
    expect(ReceiptService.instance.config.phone, '081299998888');
    expect(ReceiptService.instance.config.footer, 'Selamat menikmati');
  });
}
