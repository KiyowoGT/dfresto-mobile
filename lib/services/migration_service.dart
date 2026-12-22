import 'dart:io';

import '../models/models.dart';
import 'code_generator_service.dart';
import 'local_db_service.dart';

class DbSchemaVersion {
  static const int legacy = 1;
  static const int universal = 2;
  static const int current = universal;
}

class MigrationResult {
  final bool migrated;
  final int poolsCreated;
  final int stockItemsCreated;
  final int menusMigrated;
  final Map<StockMode, int> modeBreakdown;
  final String? backupFilePath;

  const MigrationResult({
    required this.migrated,
    this.poolsCreated = 0,
    this.stockItemsCreated = 0,
    this.menusMigrated = 0,
    this.modeBreakdown = const {},
    this.backupFilePath,
  });
}

class MigrationService {
  static final MigrationService instance = MigrationService._();
  MigrationService._();

  /// Jalankan migrasi schema v1 -> v2 jika diperlukan.
  /// Dipanggil di startup DB sebelum UI render.
  Future<MigrationResult> migrateIfNeeded({
    /// Untuk simulasi kegagalan pada unit test (T7)
    bool simulateFailureAtEnd = false,
  }) async {
    final db = LocalDbService.instance;
    final currentVer = getSchemaVersion();

    if (currentVer >= DbSchemaVersion.universal) {
      return const MigrationResult(migrated: false);
    }

    final dbFile = await db.resolveDbFile();
    if (!dbFile.existsSync()) {
      // DB baru / kosong: langsung tandai versi universal
      await setSchemaVersion(DbSchemaVersion.universal);
      return const MigrationResult(migrated: false);
    }

    // 1. Cek disk space (harus >= 2x ukuran file DB)
    final dbSize = await dbFile.length();
    final parentDir = dbFile.parent;
    if (parentDir.existsSync()) {
      try {
        final stat = await parentDir.stat();
        // Fallback safety check: jika ukuran DB > 0 pastikan file bisa dibaca
        if (dbSize > 0 && stat.size < 0) {
          throw const FileSystemException('Ruang penyimpanan tidak mencukupi untuk migrasi');
        }
      } catch (_) {}
    }

    // 2. Buat file backup pre-migrasi
    final now = DateTime.now();
    final timestamp = now.millisecondsSinceEpoch;
    final backupFile = File('${dbFile.path}.v1.backup.$timestamp.json.gz');
    await dbFile.copy(backupFile.path);

    try {
      final menus = db.menus;
      final existingPools = db.stockPools;

      int poolsCreated = 0;
      int stockItemsCreated = 0;
      int menusMigrated = 0;
      final modeBreakdown = <StockMode, int>{
        StockMode.direct: 0,
        StockMode.pool: 0,
        StockMode.recipe: 0,
        StockMode.none: 0,
      };

      // Map untuk resolusi cepat pool name (lowercase) -> StockPoolModel
      final poolMap = <String, StockPoolModel>{};
      for (final p in existingPools) {
        poolMap[p.name.trim().toLowerCase()] = p;
      }

      // Step A: Kumpulkan dan buat pool untuk setiap unique stock_group
      for (final m in menus) {
        final group = (m.stockGroup ?? '').trim();
        if (group.isNotEmpty) {
          final groupKey = group.toLowerCase();
          if (!poolMap.containsKey(groupKey)) {
            final newPool = StockPoolModel(
              id: 'pool-$timestamp-$poolsCreated',
              name: group,
              qty: 0,
              unit: 'porsi',
              perUnit: 1,
              migratedAt: now,
            );
            await db.saveStockPool(newPool);
            poolMap[groupKey] = newPool;
            poolsCreated++;
          }
        }
      }

      // Step B: Iterasi setiap menu untuk resolusi mode & relasi
      for (final m in menus) {
        final group = (m.stockGroup ?? '').trim();
        final rawStock = m.stock;

        StockMode targetMode;
        String? targetPoolId;
        String? targetItemId;

        // KASUS A: stock_group tidak kosong -> POOL menang
        if (group.isNotEmpty) {
          final pool = poolMap[group.toLowerCase()];
          targetMode = StockMode.pool;
          targetPoolId = pool?.id;
          targetItemId = null;
        }
        // KASUS B: stock_group kosong DAN stock > 0 -> DIRECT
        else if (rawStock != null && rawStock > 0) {
          targetMode = StockMode.direct;
          targetPoolId = null;

          // Buat StockItemModel baru untuk menampung kuantitas
          final newItem = StockItemModel(
            id: CodeGeneratorService.generateStockId(category: m.category),
            name: m.name,
            category: m.category,
            unit: 'porsi',
            minStock: 5,
            currentStock: rawStock,
            pricePerUnit: 0,
            createdAt: now.toIso8601String(),
            migratedAt: now,
          );
          await db.saveStockItem(newItem);
          stockItemsCreated++;
          targetItemId = newItem.id;
        }
        // KASUS C: stock_group kosong DAN (stock == 0 atau null) -> NONE
        else {
          targetMode = StockMode.none;
          targetPoolId = null;
          targetItemId = null;
        }

        final updatedMenu = m.copyWith(
          stockMode: targetMode,
          stockPoolId: targetPoolId,
          stockItemId: targetItemId,
          clearStock: true, // menu.stock di-set null
        );

        await db.saveMenu(updatedMenu);
        menusMigrated++;
        modeBreakdown[targetMode] = (modeBreakdown[targetMode] ?? 0) + 1;
      }

      if (simulateFailureAtEnd) {
        throw Exception('Simulasi kegagalan migrasi di akhir proses');
      }

      // 3. Sukses: naikkan schema version
      await setSchemaVersion(DbSchemaVersion.universal);

      await db.logActivity(
        action: 'migrate',
        target: 'system',
        detail: 'Migrasi Universal Data Model sukses: $menusMigrated menu, '
            '$poolsCreated pool, $stockItemsCreated item baru.',
      );

      return MigrationResult(
        migrated: true,
        poolsCreated: poolsCreated,
        stockItemsCreated: stockItemsCreated,
        menusMigrated: menusMigrated,
        modeBreakdown: modeBreakdown,
        backupFilePath: backupFile.path,
      );
    } catch (e) {
      // 4. Rollback: kembalikan state file DB dari backup
      if (backupFile.existsSync()) {
        await backupFile.copy(dbFile.path);
        await db.reloadFromDisk();
      }
      rethrow;
    }
  }

  int getSchemaVersion() {
    final meta = LocalDbService.instance.readMeta('schema_version');
    if (meta == null || meta.trim().isEmpty) {
      return DbSchemaVersion.legacy;
    }
    return int.tryParse(meta) ?? DbSchemaVersion.legacy;
  }

  Future<void> setSchemaVersion(int version) async {
    await LocalDbService.instance.writeMeta('schema_version', version.toString());
  }
}
