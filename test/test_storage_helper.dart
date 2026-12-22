import 'dart:io';
import 'package:dfresto_mobile/services/local_db_service.dart';
import 'package:dfresto_mobile/services/security_service.dart';

class TestStorage {
  late Directory tempDir;

  Future<void> setUp() async {
    tempDir = Directory.systemTemp.createTempSync('dfresto_test_');
    LocalDbService.overrideBaseDir = tempDir.path;
    SecurityService.overrideDirectory = tempDir.path;
    await LocalDbService.instance.resetAllData();
  }

  void tearDown() {
    LocalDbService.instance.resetAllData();
    LocalDbService.overrideBaseDir = null;
    SecurityService.overrideDirectory = null;
    try {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    } catch (_) {}
  }
}
