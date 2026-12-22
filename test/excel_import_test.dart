import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:dfresto_mobile/models/models.dart';
import 'package:dfresto_mobile/services/excel_import_service.dart';

void main() {
  test('ExcelImportService parses CSV menu and stock', () {
    const menuCsv = '''
Nama Menu,Kategori,Harga,Mode Stok,Bahan/Grup,Stok Awal
Nasi Goreng Spesial,Makanan,22000,tanpa,,
Kopi Susu Gula Aren,Minuman,12000,bahan,Kopi,50
''';
    final table = ExcelImportService.parseSpreadsheetBytes(
        utf8.encode(menuCsv), 'menu.csv');
    expect(table.length, 3);

    final res = ExcelImportService.parseMenuItems(table);
    expect(res.hasErrors, isFalse);
    expect(res.successCount, 2);
    expect(res.successItems[0].name, 'Nasi Goreng Spesial');
    expect(res.successItems[0].price, 22000);
    expect(res.successItems[1].category, 'Minuman');
    expect(res.successItems[0].stockMode, StockMode.none);
    expect(res.successItems[0].stock, isNull);
    expect(res.successItems[1].stockMode, StockMode.direct);
    expect(res.successItems[1].stockGroup, 'Kopi');
  });

  test('ExcelImportService parses real XLSX from openpyxl/xlsxwriter', () {
    final res = Process.runSync(
      '/home/alstear/.dsh/dsh-runtimes/dsh-primary-runtime/dependencies/python/bin/python3',
      [
        '-c',
        '''
import xlsxwriter, io, sys
buf = io.BytesIO()
wb = xlsxwriter.Workbook(buf)
ws = wb.add_worksheet()
ws.write_row(0, 0, ["Nama Menu", "Kategori", "Harga", "Mode Stok", "Bahan/Grup", "Stok Awal"])
ws.write_row(1, 0, ["Bebek Bakar Madu", "Makanan", 35000, "grup", "Bebek", 0])
ws.write_row(2, 0, ["Jus Alpukat", "Minuman", 15000, "tanpa", "", 0])
wb.close()
sys.stdout.buffer.write(buf.getvalue())
'''
      ],
      stdoutEncoding: null,
    );
    final xlsxBytes = res.stdout as List<int>;

    final table = ExcelImportService.parseSpreadsheetBytes(xlsxBytes, 'menu.xlsx');
    expect(table.length, 3);
    final importRes = ExcelImportService.parseMenuItems(table);
    expect(importRes.hasErrors, isFalse);
    expect(importRes.successCount, 2);
    expect(importRes.successItems[0].name, 'Bebek Bakar Madu');
    expect(importRes.successItems[0].price, 35000);
    expect(importRes.successItems[1].name, 'Jus Alpukat');
    expect(importRes.successItems[1].price, 15000);
    expect(importRes.successItems[0].stockMode, StockMode.pool);
    expect(importRes.successItems[0].stockGroup, 'Bebek');
    expect(importRes.successItems[1].stockMode, StockMode.none);
  });

  test('template CSV yang diunduh bisa dibaca ulang oleh parser', () {
    final csv = utf8.decode(ExcelImportService.generateMenuTemplateCsv());
    final table = ExcelImportService.parseSpreadsheetBytes(
        utf8.encode(csv), 'template_menu.csv');
    final res = ExcelImportService.parseMenuItems(table);

    expect(res.hasErrors, isFalse);
    expect(res.successCount, 4);
    expect(res.successItems.map((m) => m.stockMode).toList(), [
      StockMode.pool,
      StockMode.none,
      StockMode.none,
      StockMode.direct,
    ]);
    // Baris grup membawa nama grup, bukan stok angka
    expect(res.successItems.first.stockGroup, 'Ayam');
    expect(res.successItems.first.stock, 0);
    // Mode tanpa tidak menyimpan stok
    expect(res.successItems[1].stock, isNull);
  });

  test('file lama tanpa kolom mode tetap terbaca sebagai mode bahan', () {
    const oldCsv = '''
Nama Menu,Kategori,Harga,Stok
Nasi Goreng,Makanan,22000,30
''';
    final table = ExcelImportService.parseSpreadsheetBytes(
        utf8.encode(oldCsv), 'lama.csv');
    final res = ExcelImportService.parseMenuItems(table);
    expect(res.successCount, 1);
    expect(res.successItems.single.stockMode, StockMode.direct);
  });

  test('ExcelImportService parses XLSX stock items', () {
    final res = Process.runSync(
      '/home/alstear/.dsh/dsh-runtimes/dsh-primary-runtime/dependencies/python/bin/python3',
      [
        '-c',
        '''
import xlsxwriter, io, sys
buf = io.BytesIO()
wb = xlsxwriter.Workbook(buf)
ws = wb.add_worksheet()
ws.write_row(0, 0, ["Nama Bahan", "Kategori", "Satuan", "Stok Awal", "Batas Minimum", "Harga Satuan"])
ws.write_row(1, 0, ["Daging Sapi", "Bahan Baku", "kg", 15, 5, 120000])
wb.close()
sys.stdout.buffer.write(buf.getvalue())
'''
      ],
      stdoutEncoding: null,
    );
    final xlsxBytes = res.stdout as List<int>;

    final table = ExcelImportService.parseSpreadsheetBytes(xlsxBytes, 'stock.xlsx');
    expect(table.length, 2);
    final importRes = ExcelImportService.parseStockItems(table);
    expect(importRes.hasErrors, isFalse);
    expect(importRes.successCount, 1);
    expect(importRes.successItems[0].name, 'Daging Sapi');
    expect(importRes.successItems[0].unit, 'kg');
    expect(importRes.successItems[0].currentStock, 15);
    expect(importRes.successItems[0].pricePerUnit, 120000);
  });
}
