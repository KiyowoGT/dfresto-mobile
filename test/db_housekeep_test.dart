import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:dfresto_mobile/services/local_db_service.dart';
import 'package:dfresto_mobile/models/models.dart';
import 'package:dfresto_mobile/services/security_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('dfresto_housekeep_test_');
    LocalDbService.overrideBaseDir = dir.path;
    SecurityService.overrideDirectory = dir.path;
    await LocalDbService.instance.resetAllData();
  });

  tearDown(() async {
    LocalDbService.overrideBaseDir = null;
    SecurityService.overrideDirectory = null;
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  test('transaksi bulan lama diarsipkan ke file terpisah', () async {
    final db = LocalDbService.instance;
    await db.initialize();
    final old = DateTime(2025, 1, 15).toIso8601String();
    for (var i = 0; i < 3; i++) {
      await db.saveTransactionDirect(TransactionModel(id: 't$i', invoice: 'INV$i', userId: 'u', cashierName: 'k', date: old, total: 1000, cashReceived: 1000, changeAmount: 0, paymentMethod: 'Tunai', takeaway: false, items: const []));
    }
    await db.resetAllData();
    await db.initialize();
    expect(db.transactions.where((t) => t.date.startsWith('2025')).length, 0);
    expect(db.allTransactions().where((t) => t.date.startsWith('2025')).length,
        3);
  });

  test('backup ikut membawa transaksi yang sudah diarsipkan', () async {
    final db = LocalDbService.instance;
    await db.initialize();
    final old = DateTime(2025, 3, 4).toIso8601String();
    await db.saveTransactionDirect(TransactionModel(
      id: 'old1',
      invoice: 'INV-OLD',
      userId: 'u',
      cashierName: 'k',
      date: old,
      total: 1000,
      cashReceived: 1000,
      changeAmount: 0,
      paymentMethod: 'Tunai',
      takeaway: false,
      items: const [],
    ));
    await db.resetAllData();
    await db.initialize();
    final json = db.exportBackupJson();
    expect(json.contains('INV-OLD'), isTrue);
    // Pulihkan: arsip tidak boleh dobel, transaksi tetap utuh.
    await db.importBackupJson(json);
    expect(db.transactions.where((t) => t.id == 'old1').length, 1);
  });
}
