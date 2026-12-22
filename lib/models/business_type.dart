import 'stock_mode.dart';

enum BusinessType {
  fnb,
  campuran,
}

enum MenuTemplate {
  warungAyam,
  warungNasi,
  kedaiMinuman,
  kosong,
}

class BusinessLabels {
  final String productLabel;       // "Menu" vs "Produk & Menu"
  final String stockLabel;         // "Porsi / Bahan" vs "Stok Barang & Porsi"
  final String inventoryTitle;     // "Bahan Baku & Porsi" vs "Inventaris & Stok"
  final String quickAddLabel;       // "Tambah Menu" vs "Tambah Produk"

  const BusinessLabels({
    required this.productLabel,
    required this.stockLabel,
    required this.inventoryTitle,
    required this.quickAddLabel,
  });

  factory BusinessLabels.forType(BusinessType type) {
    switch (type) {
      case BusinessType.fnb:
        return const BusinessLabels(
          productLabel: 'Menu',
          stockLabel: 'Porsi & Bahan',
          inventoryTitle: 'Bahan Baku & Porsi',
          quickAddLabel: 'Tambah Menu',
        );
      case BusinessType.campuran:
        return const BusinessLabels(
          productLabel: 'Produk & Menu',
          stockLabel: 'Stok Barang & Porsi',
          inventoryTitle: 'Inventaris Toko & Resto',
          quickAddLabel: 'Tambah Produk / Menu',
        );
    }
  }
}

class BusinessPreset {
  final BusinessType type;
  final BusinessLabels labels;
  final List<String> defaultCategories;
  final StockMode defaultStockMode;
  final bool showRetailTab;

  const BusinessPreset({
    required this.type,
    required this.labels,
    required this.defaultCategories,
    required this.defaultStockMode,
    required this.showRetailTab,
  });

  static BusinessPreset of(BusinessType? type) {
    final effective = type ?? BusinessType.fnb;
    switch (effective) {
      case BusinessType.fnb:
        return BusinessPreset(
          type: BusinessType.fnb,
          labels: BusinessLabels.forType(BusinessType.fnb),
          defaultCategories: const ['Makanan', 'Minuman', 'Snack', 'Paket'],
          defaultStockMode: StockMode.direct,
          showRetailTab: false,
        );
      case BusinessType.campuran:
        return BusinessPreset(
          type: BusinessType.campuran,
          labels: BusinessLabels.forType(BusinessType.campuran),
          defaultCategories: const ['Makanan', 'Minuman', 'Retail', 'Jasa / Lainnya'],
          defaultStockMode: StockMode.direct,
          showRetailTab: true,
        );
    }
  }
}
