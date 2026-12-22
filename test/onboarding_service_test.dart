import 'package:flutter_test/flutter_test.dart';

import 'package:dfresto_mobile/services/auth_service.dart';
import 'package:dfresto_mobile/services/local_db_service.dart';

import 'test_storage_helper.dart';

void main() {
  final storage = TestStorage();
  setUp(() => storage.setUp());
  tearDown(() => storage.tearDown());

  test('alur onboarding mengubah kredensial & mematikan flag wajib ganti',
      () async {
    final db = LocalDbService.instance;
    final owner = db.authenticate('owner', 'owner')!;
    AuthService.instance.login(owner);

    await db.updateOwnCredentialsAndUnlock(
      id: owner.id,
      newUsername: 'owner_baru',
      newPassword: 'PasswordBaru123',
    );
    final key = await db.setupSecurityRecovery(
      question1: 'Pertanyaan pertama?',
      answer1: 'Jawaban pertama',
      question2: 'Pertanyaan kedua?',
      answer2: 'Jawaban kedua',
    );
    expect(key, isNotEmpty);

    AuthService.instance.refreshCurrentUser();
    expect(AuthService.instance.mustChangeDefaultCredentials, isFalse);
    expect(db.authenticate('owner_baru', 'PasswordBaru123'), isNotNull);
  });
}
