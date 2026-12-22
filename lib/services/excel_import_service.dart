import 'dart:convert';

import '../models/models.dart';
import 'backup_zip_service.dart';
import 'code_generator_service.dart';

class ExcelImportResult<T> {
  final List<T> successItems;
  final List<String> errors;

  const ExcelImportResult({required this.successItems, required this.errors});

  bool get hasErrors => errors.isNotEmpty;
  int get successCount => successItems.length;
}

/// Layanan pembaca & import file spreadsheet (.xlsx dan .csv)
/// Menggunakan pure Dart (ZLibCodec + regex XML parser) tanpa dependensi library eksternal.
class ExcelImportService {
  ExcelImportService._();

  /// Parse file byte baik .xlsx maupun .csv menjadi baris-baris data (tabel String).
  static List<List<String>> parseSpreadsheetBytes(
    List<int> bytes,
    String fileName,
  ) {
    final lower = fileName.toLowerCase();
    if (lower.endsWith('.csv') || lower.endsWith('.txt')) {
      return _parseCsv(utf8.decode(bytes, allowMalformed: true));
    }
    // Default anggap format .xlsx (ZIP PK0304)
    return _parseXlsx(bytes);
  }

  /// Parse CSV sederhana (mendukung koma, titik koma, dan kutip).
  static List<List<String>> _parseCsv(String content) {
    final lines = LineSplitter.split(content).toList();
    final rows = <List<String>>[];

    // Deteksi separator baris pertama: titik koma (sering dipakai Excel regional Indonesia) vs koma
    String separator = ',';
    if (lines.isNotEmpty &&
        lines.first.contains(';') &&
        !lines.first.contains(',')) {
      separator = ';';
    }

    for (final rawLine in lines) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;

      final row = <String>[];
      final sb = StringBuffer();
      bool inQuote = false;

      for (int i = 0; i < line.length; i++) {
        final char = line[i];
        if (char == '"') {
          inQuote = !inQuote;
        } else if (char == separator && !inQuote) {
          row.add(sb.toString().trim().replaceAll('""', '"'));
          sb.clear();
        } else {
          sb.write(char);
        }
      }
      row.add(sb.toString().trim().replaceAll('""', '"'));
      if (row.any((cell) => cell.isNotEmpty)) {
        rows.add(row);
      }
    }
    return rows;
  }

  /// Parse XLSX (OpenXML Spreadsheet)
  static List<List<String>> _parseXlsx(List<int> bytes) {
    final files = BackupZipService.extractZip(bytes);

    // 1. Ambil tabel shared strings jika ada
    final sharedStrings = <String>[];
    for (final entry in files.entries) {
      if (entry.key.toLowerCase().endsWith('sharedstrings.xml')) {
        final xml = utf8.decode(entry.value, allowMalformed: true);
        sharedStrings.addAll(_parseSharedStrings(xml));
        break;
      }
    }

    // 2. Ambil worksheet pertama (biasanya xl/worksheets/sheet1.xml)
    String? sheetXml;
    for (final entry in files.entries) {
      final k = entry.key.toLowerCase();
      if (k.contains('worksheets/sheet1.xml') ||
          (k.contains('worksheets/') && k.endsWith('.xml'))) {
        sheetXml = utf8.decode(entry.value, allowMalformed: true);
        break;
      }
    }

    if (sheetXml == null) {
      throw const FormatException(
        'Lembar kerja (worksheet) tidak ditemukan di file Excel.',
      );
    }

    return _parseSheetXml(sheetXml, sharedStrings);
  }

  static List<String> _parseSharedStrings(String xml) {
    final strings = <String>[];
    final siRegExp = RegExp(r'<si\b[^>]*>(.*?)</si>', dotAll: true);
    final tRegExp = RegExp(r'<t\b[^>]*>(.*?)</t>', dotAll: true);

    for (final siMatch in siRegExp.allMatches(xml)) {
      final siContent = siMatch.group(1) ?? '';
      final sb = StringBuffer();
      for (final tMatch in tRegExp.allMatches(siContent)) {
        sb.write(_decodeXmlEntities(tMatch.group(1) ?? ''));
      }
      strings.add(sb.toString());
    }
    return strings;
  }

  static int _colIndex(String colStr) {
    int result = 0;
    for (int i = 0; i < colStr.length; i++) {
      final code = colStr.codeUnitAt(i);
      if (code >= 65 && code <= 90) {
        result = result * 26 + (code - 64);
      }
    }
    return result > 0 ? result - 1 : 0; // 0-based
  }

  static List<List<String>> _parseSheetXml(
    String xml,
    List<String> sharedStrings,
  ) {
    final rows = <List<String>>[];
    final rowRegExp = RegExp(r'<row\b[^>]*>(.*?)</row>', dotAll: true);
    final cellRegExp = RegExp(r'<c\b([^>]*)>(.*?)</c>', dotAll: true);
    final rAttrRegExp = RegExp(r'\br="([A-Z]+)[0-9]+"');
    final tAttrRegExp = RegExp(r'\bt="([^"]+)"');

    for (final rowMatch in rowRegExp.allMatches(xml)) {
      final rowContent = rowMatch.group(1) ?? '';
      final rowCells = <int, String>{};
      int maxCol = -1;

      for (final cellMatch in cellRegExp.allMatches(rowContent)) {
        final cAttrs = cellMatch.group(1) ?? '';
        final cContent = cellMatch.group(2) ?? '';

        final rMatch = rAttrRegExp.firstMatch(cAttrs);
        if (rMatch == null) continue;
        final colName = rMatch.group(1)!;
        final colIdx = _colIndex(colName);
        if (colIdx > maxCol) maxCol = colIdx;

        final tMatch = tAttrRegExp.firstMatch(cAttrs);
        final cellType = tMatch?.group(1);

        String val = '';
        if (cellType == 's') {
          final vMatch = RegExp(r'<v>(.*?)</v>').firstMatch(cContent);
          if (vMatch != null) {
            final sIdx = int.tryParse(vMatch.group(1) ?? '');
            if (sIdx != null && sIdx >= 0 && sIdx < sharedStrings.length) {
              val = sharedStrings[sIdx];
            }
          }
        } else if (cellType == 'inlineStr') {
          final tMatch = RegExp(
            r'<t\b[^>]*>(.*?)</t>',
            dotAll: true,
          ).firstMatch(cContent);
          if (tMatch != null) {
            val = _decodeXmlEntities(tMatch.group(1) ?? '');
          }
        } else {
          final vMatch = RegExp(r'<v>(.*?)</v>').firstMatch(cContent);
          if (vMatch != null) {
            val = _decodeXmlEntities(vMatch.group(1) ?? '');
          }
        }
        rowCells[colIdx] = val.trim();
      }

      if (maxCol >= 0) {
        final rowList = List<String>.generate(
          maxCol + 1,
          (i) => rowCells[i] ?? '',
        );
        if (rowList.any((s) => s.isNotEmpty)) {
          rows.add(rowList);
        }
      }
    }
    return rows;
  }

  static String _decodeXmlEntities(String text) {
    return text
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&apos;', "'");
  }

  // ---------------- IMPORT LOGIC: MENU ----------------

  /// Header kolom menu yang didukung:
  /// Kolom: Nama Menu | Kategori | Harga | Mode Stok | Bahan/Grup | Stok Awal
  ///
  /// Kolom "Mode Stok" berisi: tanpa | bahan | grup. Baris tanpa mode dianggap
  /// "bahan" bila ada isi Bahan/Grup, selain itu "tanpa".
  /// File lama tanpa kolom mode tetap terbaca sebagai mode bahan.
  static ExcelImportResult<MenuItemModel> parseMenuItems(
    List<List<String>> table,
  ) {
    if (table.isEmpty) {
      return const ExcelImportResult(
        successItems: [],
        errors: ['File spreadsheet kosong tanpa data.'],
      );
    }

    final header = table.first.map((c) => c.toLowerCase().trim()).toList();
    int nameCol = header.indexWhere(
      (h) => h.contains('nama') || h.contains('menu'),
    );
    int catCol = header.indexWhere(
      (h) => h.contains('kategori') || h.contains('cat'),
    );
    int priceCol = header.indexWhere(
      (h) => h.contains('harga') || h.contains('price'),
    );
    int modeCol = header.indexWhere((h) => h.contains('mode'));
    int refCol = header.indexWhere(
      (h) => h.contains('bahan') || h.contains('grup') || h.contains('pool'),
    );
    // "Stok Awal" didahulukan supaya kolom "Mode Stok" tidak ikut tertangkap.
    var stockCol = header.indexWhere((h) => h.contains('awal'));
    if (stockCol == -1) {
      stockCol = header.indexWhere(
        (h) =>
            (h.contains('stok') ||
                h.contains('stock') ||
                h.contains('porsi')) &&
            !h.contains('mode'),
      );
    }

    final hasModeCol = modeCol != -1;

    // Tanpa header bernama: pakai urutan default
    // 0: Nama, 1: Kategori, 2: Harga, 3: Mode, 4: Bahan/Grup, 5: Stok Awal
    int startRow = 1;
    if (nameCol == -1 && priceCol == -1) {
      startRow = 0;
      nameCol = 0;
      catCol = 1;
      priceCol = 2;
      modeCol = 3;
      refCol = 4;
      stockCol = 5;
    } else {
      if (nameCol == -1) nameCol = 0;
      if (catCol == -1) catCol = 1;
      if (priceCol == -1) priceCol = 2;
    }

    final success = <MenuItemModel>[];
    final errors = <String>[];
    final now = DateTime.now().toIso8601String();

    for (int i = startRow; i < table.length; i++) {
      final row = table[i];
      final lineNo = i + 1;

      final name = (nameCol < row.length ? row[nameCol] : '').trim();
      if (name.isEmpty) continue; // baris kosong lewati

      final category = (catCol < row.length && row[catCol].isNotEmpty)
          ? row[catCol].trim()
          : 'Makanan';

      final priceStr = (priceCol < row.length ? row[priceCol] : '').replaceAll(
        RegExp(r'[^0-9]'),
        '',
      );
      final price = int.tryParse(priceStr) ?? 0;
      if (price <= 0) {
        errors.add('Baris $lineNo ($name): Harga tidak valid.');
        continue;
      }

      final ref = (refCol != -1 && refCol < row.length)
          ? row[refCol].trim()
          : '';
      final modeRaw = (modeCol != -1 && modeCol < row.length)
          ? row[modeCol].trim()
          : '';
      final mode = _modeFromCell(modeRaw, ref, hasModeCol);

      final stockStr = (stockCol != -1 && stockCol < row.length)
          ? row[stockCol].replaceAll(RegExp(r'[^0-9]'), '')
          : '';
      final qty = int.tryParse(stockStr) ?? 0;

      success.add(
        MenuItemModel(
          id: CodeGeneratorService.generateMenuId(category: category),
          name: name,
          price: price,
          category: category,
          // `stock` cuma membawa qty awal untuk pemanggil; menu universal
          // tetap menyimpan null. Referensi entitas diisi lewat stockGroup.
          stockMode: mode,
          stock: mode == StockMode.none ? null : qty,
          stockGroup: mode == StockMode.none
              ? null
              : (ref.isEmpty ? name : ref),
          createdAt: now,
        ),
      );
    }

    return ExcelImportResult(successItems: success, errors: errors);
  }

  static StockMode _modeFromCell(String raw, String ref, bool hasModeCol) {
    final v = raw.toLowerCase();
    if (v.contains('tanpa') || v.contains('none') || v.contains('jasa')) {
      return StockMode.none;
    }
    if (v.contains('grup') || v.contains('pool') || v.contains('bersama')) {
      return StockMode.pool;
    }
    if (v.contains('bahan') || v.contains('direct') || v.contains('sendiri')) {
      return StockMode.direct;
    }
    if (!hasModeCol && ref.isEmpty) return StockMode.direct;
    return ref.isEmpty ? StockMode.none : StockMode.direct;
  }

  // ---------------- IMPORT LOGIC: STOK BAHAN ----------------

  /// Header kolom stok bahan baku yang didukung:
  /// Kolom: Nama Bahan | Kategori | Satuan | Stok Awal | Batas Minimum | Harga Satuan
  static ExcelImportResult<StockItemModel> parseStockItems(
    List<List<String>> table,
  ) {
    if (table.isEmpty) {
      return const ExcelImportResult(
        successItems: [],
        errors: ['File spreadsheet kosong tanpa data.'],
      );
    }

    final header = table.first.map((c) => c.toLowerCase().trim()).toList();
    int nameCol = header.indexWhere(
      (h) => h.contains('nama') || h.contains('bahan'),
    );
    int catCol = header.indexWhere((h) => h.contains('kategori'));
    int unitCol = header.indexWhere(
      (h) => h.contains('satuan') || h.contains('unit'),
    );
    int stockCol = header.indexWhere(
      (h) => h.contains('awal') || h.contains('stok') || h.contains('jumlah'),
    );
    int minCol = header.indexWhere(
      (h) => h.contains('min') || h.contains('batas'),
    );
    int priceCol = header.indexWhere(
      (h) => h.contains('harga') || h.contains('biaya'),
    );

    int startRow = 1;
    if (nameCol == -1 && (stockCol == -1 || unitCol == -1)) {
      startRow = 0;
      nameCol = 0;
      catCol = 1;
      unitCol = 2;
      stockCol = 3;
      minCol = 4;
      priceCol = 5;
    } else {
      if (nameCol == -1) nameCol = 0;
      if (catCol == -1) catCol = 1;
      if (unitCol == -1) unitCol = 2;
      if (stockCol == -1) stockCol = 3;
      if (minCol == -1) minCol = 4;
      if (priceCol == -1) priceCol = 5;
    }

    final success = <StockItemModel>[];
    final errors = <String>[];
    final now = DateTime.now().toIso8601String();

    for (int i = startRow; i < table.length; i++) {
      final row = table[i];
      final lineNo = i + 1;

      final name = (nameCol < row.length ? row[nameCol] : '').trim();
      if (name.isEmpty) continue; // baris kosong lewati

      final category = (catCol < row.length && row[catCol].isNotEmpty)
          ? row[catCol].trim()
          : 'Bahan Baku';

      final unit = (unitCol < row.length && row[unitCol].isNotEmpty)
          ? row[unitCol].trim()
          : 'pcs';

      final stockStr = (stockCol < row.length ? row[stockCol] : '').replaceAll(
        RegExp(r'[^0-9]'),
        '',
      );
      final currentStock = int.tryParse(stockStr) ?? 0;

      final minStr = (minCol < row.length ? row[minCol] : '').replaceAll(
        RegExp(r'[^0-9]'),
        '',
      );
      final minStock = int.tryParse(minStr) ?? 5;

      final priceStr = (priceCol < row.length ? row[priceCol] : '').replaceAll(
        RegExp(r'[^0-9]'),
        '',
      );
      final pricePerUnit = int.tryParse(priceStr) ?? 0;
      if (pricePerUnit < 0) {
        errors.add('Baris $lineNo ($name): Harga tidak valid.');
        continue;
      }

      success.add(
        StockItemModel(
          id: CodeGeneratorService.generateStockId(category: category),
          name: name,
          category: category,
          unit: unit,
          currentStock: currentStock,
          minStock: minStock,
          pricePerUnit: pricePerUnit,
          createdAt: now,
        ),
      );
    }

    return ExcelImportResult(successItems: success, errors: errors);
  }

  // ---------------- TEMPLATE GENERATOR ----------------

  /// Buat file CSV template Menu (format mode stok universal)
  static List<int> generateMenuTemplateCsv() {
    final csv =
        'Nama Menu,Kategori,Harga,Mode Stok,Bahan/Grup,Stok Awal\n'
        'Dada Ayam Goreng,Makanan,18000,grup,Ayam,0\n'
        'Nasi Putih,Makanan,4000,tanpa,,\n'
        'Es Teh Manis,Minuman,4000,tanpa,,\n'
        'Kotak Bungkus,Paket,1000,bahan,Kotak Bungkus,100\n';
    return utf8.encode(csv);
  }

  /// Buat file CSV template Stok
  static List<int> generateStockTemplateCsv() {
    final csv =
        'Nama Bahan,Kategori,Satuan,Stok Awal,Batas Minimum,Harga Satuan\n'
        'Ayam Potong Segar,Bahan Baku,kg,40,15,36000\n'
        'Tepung Bumbu,Bahan Baku,kg,25,10,18000\n'
        'Minyak Goreng,Bahan Baku,liter,12,15,17000\n';
    return utf8.encode(csv);
  }
}
