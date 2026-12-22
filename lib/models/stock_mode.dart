/// Mode pelacakan stok produk/menu (Universal Data Model - Fase 1).
enum StockMode {
  /// 1 produk = 1 StockItemModel (SKU/bahan/barang retail mandiri).
  direct,

  /// Beberapa produk berbagi 1 StockPoolModel (porsi bersama, misal: Ayam potong).
  pool,

  /// 1 produk tersusun dari BOM (Bill of Materials) multi-bahan. (Reserved Fase 3).
  recipe,

  /// Tanpa pelacakan stok (jasa, ongkir, dsb).
  none,
}
