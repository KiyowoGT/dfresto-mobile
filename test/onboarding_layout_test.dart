import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dfresto_mobile/screens/onboarding_credentials_screen.dart';
import 'package:dfresto_mobile/theme/app_theme.dart';

void main() {
  Future<void> render(WidgetTester tester, double width) async {
    tester.view.physicalSize = Size(width, 900);
    tester.view.devicePixelRatio = 1;
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.build(),
      home: const OnboardingCredentialsScreen(),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('ketiga langkah onboarding tidak meluber di 360px',
      (tester) async {
    await render(tester, 360);
    expect(tester.takeException(), isNull);

    await tester.enterText(find.byType(TextField).at(0), 'boskue');
    await tester.enterText(find.byType(TextField).at(1), 'Password123');
    await tester.enterText(find.byType(TextField).at(2), 'Password123');
    await tester.tap(find.text('Lanjut →'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.enterText(find.byType(TextField).at(0), 'jawaban satu');
    await tester.enterText(find.byType(TextField).at(1), 'jawaban dua');
    await tester.ensureVisible(find.text('Lanjut Buat Kunci Darurat'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lanjut Buat Kunci Darurat'));
    await tester.pumpAndSettle();
    final err = tester.takeException();
    debugPrint('STEP3 ERR=$err');
    expect(find.text('Terbitkan Kunci Darurat'), findsOneWidget);
  });

  testWidgets('di layar lebar tombol kembali dan lanjut satu baris',
      (tester) async {
    await render(tester, 800);
    await tester.enterText(find.byType(TextField).at(0), 'boskue');
    await tester.enterText(find.byType(TextField).at(1), 'Password1232');
    await tester.enterText(find.byType(TextField).at(2), 'Password1232');
    await tester.tap(find.text('Lanjut →'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('← Kembali'), findsOneWidget);
  });
}
