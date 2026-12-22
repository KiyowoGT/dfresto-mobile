import 'dart:math';

/// Generator ID unik terstruktur dengan teknik pengkodean baku untuk POS:
/// - Akun: USR-<ROLE>-<YYMMDD>-<HEX>
/// - Menu: MNU-<KAT>-<YYMMDD>-<HEX>
/// - Stok: STK-<KAT>-<YYMMDD>-<HEX>
/// - Transaksi: TRX-<DEVICE_HASH>-<YYMMDD>-<COUNTER/HEX>
/// - Pengeluaran: EXP-<YYMMDD>-<HEX>
class CodeGeneratorService {
  CodeGeneratorService._();

  static final _random = Random();

  /// Format tanggal: YYMMDD (contoh: 261108 untuk 8 Nov 2026)
  static String _formatDate(DateTime dt) {
    final yy = (dt.year % 100).toString().padLeft(2, '0');
    final mm = dt.month.toString().padLeft(2, '0');
    final dd = dt.day.toString().padLeft(2, '0');
    return '$yy$mm$dd';
  }

  /// Random hex string
  static String _randomHex(int length) {
    const chars = '0123456789ABCDEF';
    return List.generate(length, (_) => chars[_random.nextInt(chars.length)]).join();
  }

  /// Singkatan role (OWN, KSR, STF)
  static String _roleCode(String role) {
    final r = role.toLowerCase().trim();
    if (r == 'owner') return 'OWN';
    if (r == 'kasir' || r == 'cashier') return 'KSR';
    return 'STF';
  }

  /// Singkatan kategori menu (MKN, MNM, SNK, PKT, LAIN)
  static String _menuCategoryCode(String category) {
    final c = category.toLowerCase().trim();
    if (c.contains('makan')) return 'MKN';
    if (c.contains('minum')) return 'MNM';
    if (c.contains('snack') || c.contains('camil')) return 'SNK';
    if (c.contains('paket')) return 'PKT';
    if (c.length >= 3) {
      return c.substring(0, 3).toUpperCase();
    }
    return 'GEN';
  }

  /// Singkatan kategori stok bahan baku (BB, KEM, BUM, GEN)
  static String _stockCategoryCode(String category) {
    final c = category.toLowerCase().trim();
    if (c.contains('baku')) return 'BB';
    if (c.contains('kemas')) return 'KEM';
    if (c.contains('bumbu')) return 'BUM';
    if (c.length >= 3) {
      return c.substring(0, 3).toUpperCase();
    }
    return 'STK';
  }

  /// Generate ID Akun User: USR-<ROLE>-<YYMMDD>-<HEX4>
  static String generateUserId({required String role, DateTime? date}) {
    final dt = date ?? DateTime.now();
    return 'USR-${_roleCode(role)}-${_formatDate(dt)}-${_randomHex(4)}';
  }

  /// Generate ID Menu: MNU-<KAT>-<YYMMDD>-<HEX4>
  static String generateMenuId({required String category, DateTime? date}) {
    final dt = date ?? DateTime.now();
    return 'MNU-${_menuCategoryCode(category)}-${_formatDate(dt)}-${_randomHex(4)}';
  }

  /// Generate ID Stok: STK-<KAT>-<YYMMDD>-<HEX4>
  static String generateStockId({required String category, DateTime? date}) {
    final dt = date ?? DateTime.now();
    return 'STK-${_stockCategoryCode(category)}-${_formatDate(dt)}-${_randomHex(4)}';
  }

  /// Generate ID Transaksi: TRX-<DEVICE>-<YYMMDD>-<HEX6>
  static String generateTransactionId({String deviceShort = 'D1', DateTime? date}) {
    final dt = date ?? DateTime.now();
    final dev = deviceShort.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '').toUpperCase();
    final d = dev.isEmpty ? 'POS' : (dev.length > 4 ? dev.substring(0, 4) : dev);
    return 'TRX-$d-${_formatDate(dt)}-${_randomHex(6)}';
  }

  /// Generate ID Pengeluaran: EXP-<YYMMDD>-<HEX4>
  static String generateExpenseId({DateTime? date}) {
    final dt = date ?? DateTime.now();
    return 'EXP-${_formatDate(dt)}-${_randomHex(4)}';
  }
}
