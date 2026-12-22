import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:dfresto_mobile/core/theme/app_theme_extension.dart';
import 'package:dfresto_mobile/models/models.dart';
import 'package:dfresto_mobile/services/local_db_service.dart';
import 'package:dfresto_mobile/services/security_service.dart';
import 'package:dfresto_mobile/theme/app_theme.dart';

double _lum(int c) {
  final r = ((c >> 16) & 0xFF) / 255;
  final g = ((c >> 8) & 0xFF) / 255;
  final b = (c & 0xFF) / 255;
  double f(double v) =>
      v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * f(r) + 0.7152 * f(g) + 0.0722 * f(b);
}

double contrast(int a, int b) {
  final la = _lum(a), lb = _lum(b);
  final hi = la > lb ? la : lb;
  final lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('dfresto_contrast_');
    LocalDbService.overrideBaseDir = dir.path;
    SecurityService.overrideDirectory = dir.path;
    await LocalDbService.instance.resetAllData();
    await LocalDbService.instance.initialize();
    await LocalDbService.instance.updateOwnCredentialsAndUnlock(
      id: LocalDbService.instance.users.first.id,
      newUsername: 'boskue',
      newPassword: 'Password123',
    );
  });

  tearDown(() async {
    LocalDbService.overrideBaseDir = null;
    SecurityService.overrideDirectory = null;
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  test('chip terpilih: teks putih di atas merah lolos AA (>= 4.5)', () {
    final t = AppTheme.build();
    final label = t.chipTheme.secondaryLabelStyle!.color!;
    expect(contrast(label.value, AppColors.primary.value),
        greaterThanOrEqualTo(4.5));
  });

  test('teks di atas latar merah muda lolos AA', () {
    expect(contrast(AppColors.primaryText.value, AppColors.primaryLight.value),
        greaterThanOrEqualTo(4.5));
  });

  test('tema gelap: seluruh token kontras lolos AA (>= 4.5)', () {
    final dark = AppTheme.buildDark();
    final tokens = dark.extension<AppThemeTokens>()!;
    expect(tokens.isDark, isTrue);
    expect(contrast(tokens.textDark.value, tokens.surface.value),
        greaterThanOrEqualTo(4.5));
    expect(contrast(tokens.textMuted.value, tokens.surface.value),
        greaterThanOrEqualTo(4.5));
    expect(contrast(tokens.primaryText.value, tokens.primaryLight.value),
        greaterThanOrEqualTo(4.5));
    expect(contrast(tokens.warningText.value, tokens.warningSoft.value),
        greaterThanOrEqualTo(4.5));
    expect(contrast(tokens.dangerText.value, tokens.dangerSoft.value),
        greaterThanOrEqualTo(4.5));
    expect(contrast(tokens.successText.value, tokens.successSoft.value),
        greaterThanOrEqualTo(4.5));
    expect(contrast(tokens.infoText.value, tokens.infoSoft.value),
        greaterThanOrEqualTo(4.5));
  });

  test('URL foto mengikuti jenis storage', () {
    const supa = FirebaseEndpointConfig(
      photoStorageUrl: 'https://x.supabase.co',
      photoStorageKey: 'k',
      photoStorageBucket: 'photos',
    );
    expect(supa.publicPhotoUrl('a.jpg'),
        'https://x.supabase.co/storage/v1/object/public/photos/a.jpg');

    const s3 = FirebaseEndpointConfig(
      photoStorageUrl: 'https://cdn.test/',
      photoStorageKey: 'Bearer k',
      photoStorageBucket: 'menu',
      photoStorageKind: 's3',
    );
    expect(s3.publicPhotoUrl('a.jpg'), 'https://cdn.test/menu/a.jpg');
    expect(s3.uploadUrl('a.jpg'), 'https://cdn.test/menu/a.jpg');
  });

  test('owner kedua ditolak', () async {
    // sudah ada 1 owner hasil onboarding di setUp
    expect(
      () => LocalDbService.instance.createUser(
        username: 'owner2',
        password: 'Password123',
        name: 'Owner 2',
        role: 'owner',
        permissions: AppPermission.all,
      ),
      throwsA(isA<Exception>()),
    );
  });

  test('kasir boleh tanpa password asal punya PIN', () async {
    final u = await LocalDbService.instance.createUser(
      username: 'kasir1',
      password: '',
      name: 'Kasir 1',
      role: 'kasir',
      permissions: const [AppPermission.pos],
      pin: '123456',
    );
    expect(LocalDbService.instance.authenticateByPin('123456')?.id, u.id);
    expect(
      () => LocalDbService.instance.authenticate('kasir1', 'apa'),
      throwsA(isA<Exception>()),
    );
  });
}
