import 'stock_mode.dart';
export 'business_type.dart';
export 'stock_mode.dart';

class InsufficientStock implements Exception {
  final String message;
  const InsufficientStock([this.message = 'Stok tidak mencukupi']);

  @override
  String toString() => 'InsufficientStock: $message';
}

class AppPermission {
  static const String pos = 'pos';
  static const String menu = 'menu';
  static const String stok = 'stok';
  static const String operasional = 'operasional';
  static const String laporan = 'laporan';
  static const String users = 'users';
  static const String syncConfig = 'sync';
  static const String audit = 'audit';

  static const Map<String, String> labels = {
    pos: 'Kasir & Transaksi (POS)',
    menu: 'Master Menu & Harga',
    stok: 'Stok Bahan & Mutasi',
    operasional: 'Biaya Operasional',
    laporan: 'Laporan & Analisis Laba',
    users: 'Manajemen Akun & Role',
    syncConfig: 'Database & Endpoint Firebase',
    audit: 'Log Aktivitas Tim',
  };

  static const List<String> all = [
    pos,
    menu,
    stok,
    operasional,
    laporan,
    users,
    audit,
    syncConfig,
  ];

  static List<String> presetForRole(String role) {
    switch (role.toLowerCase()) {
      case 'owner':
        return List<String>.from(all);
      case 'manajer':
        return [pos, menu, stok, operasional, laporan, audit];
      case 'supervisor':
        return [pos, menu, stok, laporan];
      case 'admin':
        return [pos, menu, stok, operasional, audit];
      case 'gudang':
        return [stok];
      case 'kasir':
        return [pos];
      // ponytail: role custom default ke kasir; user tinggal centang manual.
      default:
        return [pos];
    }
  }
}

class AppUser {
  final String id;
  final String username;
  final String password;
  final String name;
  final String role;
  final List<String> permissions;
  final bool mustChangeCredentials;
  final String createdAt;

  /// PIN 6-digit khusus untuk login cepat (dipakai terutama kasir).
  /// Disimpan ter-hash. Boleh kosong untuk akun owner lama.
  final String? pinHash;

  const AppUser({
    required this.id,
    required this.username,
    required this.password,
    required this.name,
    required this.role,
    required this.permissions,
    this.mustChangeCredentials = false,
    required this.createdAt,
    this.pinHash,
  });

  bool hasPermission(String perm) {
    if (role.toLowerCase() == 'owner') return true;
    return permissions.contains(perm);
  }

  AppUser copyWith({
    String? id,
    String? username,
    String? password,
    String? name,
    String? role,
    List<String>? permissions,
    bool? mustChangeCredentials,
    String? createdAt,
    String? pinHash,
  }) {
    return AppUser(
      id: id ?? this.id,
      username: username ?? this.username,
      password: password ?? this.password,
      name: name ?? this.name,
      role: role ?? this.role,
      permissions: permissions ?? this.permissions,
      mustChangeCredentials:
          mustChangeCredentials ?? this.mustChangeCredentials,
      createdAt: createdAt ?? this.createdAt,
      pinHash: pinHash ?? this.pinHash,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'username': username,
        'password': password,
        'name': name,
        'role': role,
        'permissions': permissions,
        'must_change_credentials': mustChangeCredentials,
        'created_at': createdAt,
        if (pinHash != null) 'pin_hash': pinHash,
      };

  factory AppUser.fromMap(Map<String, dynamic> map) {
    final roleStr = (map['role'] ?? 'kasir').toString();
    final rawPerms = map['permissions'];
    List<String> perms;
    if (rawPerms is List) {
      perms = rawPerms.map((e) => e.toString()).toList();
    } else {
      perms = AppPermission.presetForRole(roleStr);
    }
    return AppUser(
      id: (map['id'] ?? '').toString(),
      username: (map['username'] ?? '').toString(),
      password: (map['password'] ?? '').toString(),
      name: (map['name'] ?? map['username'] ?? '').toString(),
      role: roleStr,
      permissions: perms,
      mustChangeCredentials: map['must_change_credentials'] == true,
      createdAt:
          (map['created_at'] ?? DateTime.now().toIso8601String()).toString(),
      pinHash: map['pin_hash']?.toString(),
    );
  }
}

class MenuItemModel {
  final String id;
  final String name;
  final int price;
  final String category;
  final String createdAt;
  final String photo;

  /// BARU — Fase 1 (Universal Data Model)
  final StockMode stockMode;
  final String? stockItemId;
  final String? stockPoolId;

  /// DEPRECATED — dipertahankan untuk backward compatibility & rollback
  @Deprecated('Gunakan stockMode/stockItemId/stockPoolId')
  final int? stock;
  @Deprecated('Gunakan stockPoolId')
  final String? stockGroup;

  const MenuItemModel({
    required this.id,
    required this.name,
    required this.price,
    required this.category,
    required this.createdAt,
    this.stockMode = StockMode.direct,
    this.stockItemId,
    this.stockPoolId,
    this.stock,
    this.stockGroup,
    this.photo = '',
  });

  MenuItemModel copyWith({
    String? id,
    String? name,
    int? price,
    String? category,
    String? createdAt,
    StockMode? stockMode,
    String? stockItemId,
    String? stockPoolId,
    int? stock,
    String? stockGroup,
    String? photo,
    bool clearStockItemId = false,
    bool clearStockPoolId = false,
    bool clearStock = false,
    bool clearStockGroup = false,
  }) {
    return MenuItemModel(
      id: id ?? this.id,
      name: name ?? this.name,
      price: price ?? this.price,
      category: category ?? this.category,
      createdAt: createdAt ?? this.createdAt,
      stockMode: stockMode ?? this.stockMode,
      stockItemId: clearStockItemId ? null : (stockItemId ?? this.stockItemId),
      stockPoolId: clearStockPoolId ? null : (stockPoolId ?? this.stockPoolId),
      stock: clearStock ? null : (stock ?? this.stock),
      stockGroup: clearStockGroup ? null : (stockGroup ?? this.stockGroup),
      photo: photo ?? this.photo,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'price': price,
        'category': category,
        'created_at': createdAt,
        'photo': photo,
        'stock_mode': stockMode.name,
        'stock_item_id': stockItemId,
        'stock_pool_id': stockPoolId,
        'stock': stock,
        'stock_group': stockGroup,
      };

  factory MenuItemModel.fromMap(Map<String, dynamic> map) {
    StockMode parsedMode = StockMode.direct;
    if (map['stock_mode'] != null) {
      final modeStr = map['stock_mode'].toString();
      parsedMode = StockMode.values.firstWhere(
        (e) => e.name == modeStr,
        orElse: () => StockMode.direct,
      );
    }

    return MenuItemModel(
      id: (map['id'] ?? '').toString(),
      name: (map['name'] ?? '').toString(),
      price: int.tryParse(map['price']?.toString() ?? '0') ?? 0,
      category: (map['category'] ?? 'Makanan').toString(),
      createdAt:
          (map['created_at'] ?? DateTime.now().toIso8601String()).toString(),
      photo: (map['photo'] ?? '').toString(),
      stockMode: parsedMode,
      stockItemId: map['stock_item_id']?.toString(),
      stockPoolId: map['stock_pool_id']?.toString(),
      stock: map['stock'] != null ? int.tryParse(map['stock'].toString()) : null,
      stockGroup: map['stock_group']?.toString(),
    );
  }
}

/// Dompet stok bersama antar menu (Data Lifecycle: 1 baris per bahan utama).
class StockPoolModel {
  final String id;
  final String name;

  /// Sisa dalam porsi (potong).
  final int qty;

  /// Satuan beli, mis. "ekor", dan isi porsi per satuan (1 ekor = 8 potong).
  final String unit;
  final int perUnit;

  /// BARU — Fase 1
  final String? linkedItemId;
  final int? conversionFactor;
  final DateTime? migratedAt;

  const StockPoolModel({
    required this.id,
    required this.name,
    required this.qty,
    this.unit = 'porsi',
    this.perUnit = 1,
    this.linkedItemId,
    this.conversionFactor,
    this.migratedAt,
  });

  StockPoolModel copyWith({
    String? name,
    int? qty,
    String? unit,
    int? perUnit,
    String? linkedItemId,
    int? conversionFactor,
    DateTime? migratedAt,
    bool clearLinkedItemId = false,
    bool clearConversionFactor = false,
    bool clearMigratedAt = false,
  }) =>
      StockPoolModel(
        id: id,
        name: name ?? this.name,
        qty: qty ?? this.qty,
        unit: unit ?? this.unit,
        perUnit: perUnit ?? this.perUnit,
        linkedItemId: clearLinkedItemId
            ? null
            : (linkedItemId ?? this.linkedItemId),
        conversionFactor: clearConversionFactor
            ? null
            : (conversionFactor ?? this.conversionFactor),
        migratedAt:
            clearMigratedAt ? null : (migratedAt ?? this.migratedAt),
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'qty': qty,
        'unit': unit,
        'per_unit': perUnit,
        'linked_item_id': linkedItemId,
        'conversion_factor': conversionFactor,
        'migrated_at': migratedAt?.toIso8601String(),
      };

  factory StockPoolModel.fromMap(Map<String, dynamic> map) => StockPoolModel(
        id: (map['id'] ?? '').toString(),
        name: (map['name'] ?? '').toString(),
        qty: int.tryParse(map['qty']?.toString() ?? '0') ?? 0,
        unit: (map['unit'] ?? 'porsi').toString(),
        perUnit: (int.tryParse(map['per_unit']?.toString() ?? '1') ?? 1)
            .clamp(1, 1000),
        linkedItemId: map['linked_item_id']?.toString(),
        conversionFactor: map['conversion_factor'] != null
            ? int.tryParse(map['conversion_factor'].toString())
            : null,
        migratedAt: map['migrated_at'] != null
            ? DateTime.tryParse(map['migrated_at'].toString())
            : null,
      );
}

class StockItemModel {
  final String id;
  final String name;
  final String category;
  final String unit;
  final int minStock;
  final int currentStock;
  final int pricePerUnit;
  final String createdAt;

  /// BARU — Fase 1
  final double? unitCost;
  final DateTime? migratedAt;

  const StockItemModel({
    required this.id,
    required this.name,
    required this.category,
    required this.unit,
    required this.minStock,
    required this.currentStock,
    required this.pricePerUnit,
    required this.createdAt,
    this.unitCost,
    this.migratedAt,
  });

  bool get isEmpty => currentStock <= 0;
  bool get isLow => currentStock > 0 && currentStock <= minStock;

  StockItemModel copyWith({
    String? id,
    String? name,
    String? category,
    String? unit,
    int? minStock,
    int? currentStock,
    int? pricePerUnit,
    String? createdAt,
    double? unitCost,
    DateTime? migratedAt,
    bool clearUnitCost = false,
    bool clearMigratedAt = false,
  }) {
    return StockItemModel(
      id: id ?? this.id,
      name: name ?? this.name,
      category: category ?? this.category,
      unit: unit ?? this.unit,
      minStock: minStock ?? this.minStock,
      currentStock: currentStock ?? this.currentStock,
      pricePerUnit: pricePerUnit ?? this.pricePerUnit,
      createdAt: createdAt ?? this.createdAt,
      unitCost: clearUnitCost ? null : (unitCost ?? this.unitCost),
      migratedAt: clearMigratedAt ? null : (migratedAt ?? this.migratedAt),
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'category': category,
        'unit': unit,
        'min_stock': minStock,
        'current_stock': currentStock,
        'price_per_unit': pricePerUnit,
        'created_at': createdAt,
        'unit_cost': unitCost,
        'migrated_at': migratedAt?.toIso8601String(),
      };

  factory StockItemModel.fromMap(Map<String, dynamic> map) {
    return StockItemModel(
      id: (map['id'] ?? '').toString(),
      name: (map['name'] ?? '').toString(),
      category: (map['category'] ?? 'Bahan Pokok').toString(),
      unit: (map['unit'] ?? 'kg').toString(),
      minStock: int.tryParse(map['min_stock']?.toString() ?? '5') ?? 5,
      currentStock: int.tryParse(map['current_stock']?.toString() ?? '0') ?? 0,
      pricePerUnit: int.tryParse(map['price_per_unit']?.toString() ?? '0') ?? 0,
      createdAt:
          (map['created_at'] ?? DateTime.now().toIso8601String()).toString(),
      unitCost: map['unit_cost'] != null
          ? double.tryParse(map['unit_cost'].toString())
          : null,
      migratedAt: map['migrated_at'] != null
          ? DateTime.tryParse(map['migrated_at'].toString())
          : null,
    );
  }
}

class StockHistoryModel {
  final String id;
  final String stockItemId;
  final String itemName;
  final String unit;
  final String type; // 'in' or 'out'
  final int qty;
  final int totalPrice;
  final String notes;
  final String? reason;
  final String createdBy;
  final String createdAt;

  const StockHistoryModel({
    required this.id,
    required this.stockItemId,
    required this.itemName,
    required this.unit,
    required this.type,
    required this.qty,
    required this.totalPrice,
    required this.notes,
    this.reason,
    required this.createdBy,
    required this.createdAt,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'stock_item_id': stockItemId,
        'item_name': itemName,
        'unit': unit,
        'type': type,
        'qty': qty,
        'price_per_unit': totalPrice,
        'notes': notes,
        if (reason != null) 'reason': reason,
        'created_by': createdBy,
        'created_at': createdAt,
      };

  factory StockHistoryModel.fromMap(Map<String, dynamic> map) {
    return StockHistoryModel(
      id: (map['id'] ?? '').toString(),
      stockItemId: (map['stock_item_id'] ?? '').toString(),
      itemName: (map['item_name'] ?? 'Item').toString(),
      unit: (map['unit'] ?? 'unit').toString(),
      type: (map['type'] ?? 'in').toString(),
      qty: int.tryParse(map['qty']?.toString() ?? '0') ?? 0,
      totalPrice: int.tryParse(map['price_per_unit']?.toString() ?? '0') ?? 0,
      notes: (map['notes'] ?? '').toString(),
      reason: map['reason']?.toString(),
      createdBy: (map['created_by'] ?? 'Admin').toString(),
      createdAt:
          (map['created_at'] ?? DateTime.now().toIso8601String()).toString(),
    );
  }
}

class ExpenseModel {
  final String id;
  final String name;
  final String category;
  final String date;
  final int amount;
  final String description;
  final String createdAt;

  const ExpenseModel({
    required this.id,
    required this.name,
    required this.date,
    required this.amount,
    required this.description,
    this.category = 'Operasional',
    required this.createdAt,
  });

  ExpenseModel copyWith({
    String? id,
    String? name,
    String? category,
    String? date,
    int? amount,
    String? description,
    String? createdAt,
  }) =>
      ExpenseModel(
        id: id ?? this.id,
        name: name ?? this.name,
        category: category ?? this.category,
        date: date ?? this.date,
        amount: amount ?? this.amount,
        description: description ?? this.description,
        createdAt: createdAt ?? this.createdAt,
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'category': category,
        'date': date,
        'amount': amount,
        'description': description,
        'created_at': createdAt,
      };

  factory ExpenseModel.fromMap(Map<String, dynamic> map) {
    final now = DateTime.now().toIso8601String();
    return ExpenseModel(
      id: (map['id'] ?? '').toString(),
      name: (map['name'] ?? 'Operasional').toString(),
      category: (map['category'] ?? 'Operasional').toString(),
      date: (map['date'] ?? now).toString(),
      amount: int.tryParse(map['amount']?.toString() ?? '0') ?? 0,
      description: (map['description'] ?? '').toString(),
      createdAt: (map['created_at'] ?? now).toString(),
    );
  }
}

class OrderItemModel {
  final String menuId;
  final String name;
  final int price;
  final int qty;

  /// Catatan dapur, mis. "pedas", "tanpa sambal", "nasi setengah".
  final String note;

  const OrderItemModel({
    required this.menuId,
    required this.name,
    required this.price,
    required this.qty,
    this.note = '',
  });

  int get subtotal => price * qty;

  OrderItemModel copyWith({int? qty, String? note}) => OrderItemModel(
        menuId: menuId,
        name: name,
        price: price,
        qty: qty ?? this.qty,
        note: note ?? this.note,
      );

  Map<String, dynamic> toMap() => {
        'menu_id': menuId,
        'name': name,
        'price': price,
        'qty': qty,
        'note': note,
        'subtotal': subtotal,
      };

  factory OrderItemModel.fromMap(Map<String, dynamic> map) {
    return OrderItemModel(
      menuId: (map['menu_id'] ?? '').toString(),
      name: (map['name'] ?? '').toString(),
      price: int.tryParse(map['price']?.toString() ?? '0') ?? 0,
      qty: int.tryParse(map['qty']?.toString() ?? '1') ?? 1,
      note: (map['note'] ?? '').toString(),
    );
  }
}

class TransactionModel {
  final String id;
  final String invoice;
  final String userId;
  final String cashierName;
  final String date;
  final int total;
  final int cashReceived;
  final int changeAmount;
  final String paymentMethod;
  final bool takeaway;
  final List<OrderItemModel> items;
  final bool synced;

  /// Potongan harga nominal. Total = jumlah item - diskon.
  final int discount;

  /// Transaksi dibatalkan (void). Tidak dihitung sebagai omzet.
  final bool voided;
  final String voidReason;
  final String voidedBy;
  final String voidedAt;

  const TransactionModel({
    required this.id,
    required this.invoice,
    required this.userId,
    required this.cashierName,
    required this.date,
    required this.total,
    required this.cashReceived,
    required this.changeAmount,
    required this.paymentMethod,
    required this.takeaway,
    required this.items,
    this.synced = false,
    this.discount = 0,
    this.voided = false,
    this.voidReason = '',
    this.voidedBy = '',
    this.voidedAt = '',
  });

  bool get isVoided => voided;

  TransactionModel copyWith({
    bool? synced,
    int? discount,
    bool? voided,
    String? voidReason,
    String? voidedBy,
    String? voidedAt,
  }) => TransactionModel(
        id: id,
        invoice: invoice,
        userId: userId,
        cashierName: cashierName,
        date: date,
        total: total,
        cashReceived: cashReceived,
        changeAmount: changeAmount,
        paymentMethod: paymentMethod,
        takeaway: takeaway,
        items: items,
        synced: synced ?? this.synced,
        discount: discount ?? this.discount,
        voided: voided ?? this.voided,
        voidReason: voidReason ?? this.voidReason,
        voidedBy: voidedBy ?? this.voidedBy,
        voidedAt: voidedAt ?? this.voidedAt,
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'invoice': invoice,
        'user_id': userId,
        'cashier_name': cashierName,
        'date': date,
        'total': total,
        'cash_received': cashReceived,
        'change_amount': changeAmount,
        'payment': paymentMethod,
        'takeaway': takeaway,
        'details': items.map((e) => e.toMap()).toList(),
        'synced': synced,
        'discount': discount,
        'voided': voided,
        'void_reason': voidReason,
        'voided_by': voidedBy,
        'voided_at': voidedAt,
        'created_at': date,
      };

  factory TransactionModel.fromMap(Map<String, dynamic> map) {
    final rawDetails = map['details'];
    List<OrderItemModel> parsedItems = [];
    if (rawDetails is List) {
      parsedItems = rawDetails
          .whereType<Map>()
          .map((e) => OrderItemModel.fromMap(Map<String, dynamic>.from(e)))
          .toList();
    }
    final totalVal = int.tryParse(map['total']?.toString() ?? '0') ?? 0;
    return TransactionModel(
      id: (map['id'] ?? '').toString(),
      invoice: (map['invoice'] ?? 'INV-000').toString(),
      userId: (map['user_id'] ?? '').toString(),
      cashierName: (map['cashier_name'] ?? 'Kasir').toString(),
      date: (map['date'] ?? DateTime.now().toIso8601String()).toString(),
      total: totalVal,
      cashReceived:
          int.tryParse(map['cash_received']?.toString() ?? '$totalVal') ??
              totalVal,
      changeAmount: int.tryParse(map['change_amount']?.toString() ?? '0') ?? 0,
      paymentMethod: (map['payment'] ?? 'Tunai').toString(),
      takeaway: map['takeaway'] == true,
      items: parsedItems,
      synced: map['synced'] == true,
      discount: int.tryParse(map['discount']?.toString() ?? '0') ?? 0,
      voided: map['voided'] == true,
      voidReason: (map['void_reason'] ?? '').toString(),
      voidedBy: (map['voided_by'] ?? '').toString(),
      voidedAt: (map['voided_at'] ?? '').toString(),
    );
  }
}

class SyncQueueItem {
  final String id;
  final String collection;
  final String docId;
  final String action; // 'upsert' or 'delete'
  final Map<String, dynamic> data;
  final String createdAt;

  const SyncQueueItem({
    required this.id,
    required this.collection,
    required this.docId,
    required this.action,
    required this.data,
    required this.createdAt,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'collection': collection,
        'doc_id': docId,
        'action': action,
        'data': data,
        'created_at': createdAt,
      };

  factory SyncQueueItem.fromMap(Map<String, dynamic> map) {
    return SyncQueueItem(
      id: (map['id'] ?? '').toString(),
      collection: (map['collection'] ?? '').toString(),
      docId: (map['doc_id'] ?? '').toString(),
      action: (map['action'] ?? 'upsert').toString(),
      data: map['data'] is Map
          ? Map<String, dynamic>.from(map['data'] as Map)
          : <String, dynamic>{},
      createdAt:
          (map['created_at'] ?? DateTime.now().toIso8601String()).toString(),
    );
  }
}

class FirebaseEndpointConfig {
  final bool isOnlineEnabled;
  final bool autoSync;
  final int syncIntervalSeconds;
  final String rawPastedConfig;
  final String projectId;
  final String apiKey;
  final String customEndpoint;
  final String? lastSyncAt;
  final String lastSyncMessage;

  /// Tanggal koneksi Firebase pertama kali dipasang.
  final String? connectedAt;

  /// 'auto' = langsung tiap 20 detik, 'scheduled' = jam sepi pilihan user,
  /// 'manual' = hanya saat user menekan Push Sekarang.
  final String syncSchedule;

  /// Jam mulai (0-23) untuk jadwal sync saat toko sepi.
  final int scheduledSyncHour;

  /// Penanda kapan terakhir sync terjadwal berjalan (cegah dobel per jam).
  final String? lastScheduledSyncAt;
  final List<String> activePaymentMethods;

  /// Storage cloud untuk foto menu (Supabase / S3 / R2 / URL sendiri). Kosong = foto hanya
  /// tersimpan lokal di perangkat owner.
  final String photoStorageUrl;
  final String photoStorageKey;
  final String photoStorageBucket;

  /// 'supabase' | 's3' | 'r2' | 'custom'.
  /// s3/r2/custom memakai unggah PUT/awalan URL generik.
  final String photoStorageKind;

  const FirebaseEndpointConfig({
    this.isOnlineEnabled = false,
    this.autoSync = true,
    this.syncIntervalSeconds = 20,
    this.rawPastedConfig = '',
    this.projectId = '',
    this.apiKey = '',
    this.customEndpoint = '',
    this.lastSyncAt,
    this.lastSyncMessage = 'Mode Database Lokal (Offline)',
    this.connectedAt,
    this.syncSchedule = 'auto',
    this.scheduledSyncHour = 22,
    this.lastScheduledSyncAt,
    this.activePaymentMethods = const ['Tunai', 'QRIS', 'Transfer', 'Debit'],
    this.photoStorageUrl = '',
    this.photoStorageKey = '',
    this.photoStorageBucket = 'menu-photos',
    this.photoStorageKind = 'supabase',
  });

  bool get hasPhotoStorage =>
      photoStorageUrl.trim().isNotEmpty && photoStorageKey.trim().isNotEmpty;

  bool get isSupabaseStorage =>
      photoStorageKind == 'supabase' && hasPhotoStorage;

  bool get hasValidEndpoint =>
      projectId.trim().isNotEmpty || customEndpoint.trim().isNotEmpty;

  String get firestoreBaseUrl {
    if (customEndpoint.trim().isNotEmpty &&
        customEndpoint.trim().startsWith('http')) {
      final clean = customEndpoint.trim().replaceAll(RegExp(r'/+$'), '');
      if (clean.contains('/documents')) return clean;
      if (clean.contains('firebaseio.com') ||
          clean.contains('firebasedatabase.app')) {
        return clean;
      }
    }
    return 'https://firestore.googleapis.com/v1/projects/${projectId.trim()}/databases/(default)/documents';
  }

  /// Apakah jadwal sekarang membolehkan push otomatis?
  bool get autoSyncAllowedNow {
    if (!isOnlineEnabled || !hasValidEndpoint) return false;
    switch (syncSchedule) {
      case 'manual':
        return false;
      case 'scheduled':
        final now = DateTime.now();
        if (now.hour != scheduledSyncHour) return false;
        final last = lastScheduledSyncAt;
        if (last == null) return true;
        final lastDate = DateTime.tryParse(last);
        return lastDate == null || lastDate.hour != now.hour ||
            lastDate.day != now.day;
      case 'auto':
      default:
        return true;
    }
  }

  bool get isRealtimeDbUrl =>
      customEndpoint.contains('firebaseio.com') ||
      customEndpoint.contains('firebasedatabase.app');

  FirebaseEndpointConfig copyWith({
    bool? isOnlineEnabled,
    bool? autoSync,
    int? syncIntervalSeconds,
    String? rawPastedConfig,
    String? projectId,
    String? apiKey,
    String? customEndpoint,
    String? lastSyncAt,
    String? lastSyncMessage,
    String? connectedAt,
    String? syncSchedule,
    int? scheduledSyncHour,
    String? lastScheduledSyncAt,
    List<String>? activePaymentMethods,
    String? photoStorageUrl,
    String? photoStorageKey,
    String? photoStorageBucket,
    String? photoStorageKind,
  }) {
    return FirebaseEndpointConfig(
      isOnlineEnabled: isOnlineEnabled ?? this.isOnlineEnabled,
      autoSync: autoSync ?? this.autoSync,
      syncIntervalSeconds: syncIntervalSeconds ?? this.syncIntervalSeconds,
      rawPastedConfig: rawPastedConfig ?? this.rawPastedConfig,
      projectId: projectId ?? this.projectId,
      apiKey: apiKey ?? this.apiKey,
      customEndpoint: customEndpoint ?? this.customEndpoint,
      lastSyncAt: lastSyncAt ?? this.lastSyncAt,
      lastSyncMessage: lastSyncMessage ?? this.lastSyncMessage,
      connectedAt: connectedAt ?? this.connectedAt,
      syncSchedule: syncSchedule ?? this.syncSchedule,
      scheduledSyncHour: scheduledSyncHour ?? this.scheduledSyncHour,
      lastScheduledSyncAt: lastScheduledSyncAt ?? this.lastScheduledSyncAt,
      activePaymentMethods: activePaymentMethods ?? this.activePaymentMethods,
      photoStorageUrl: photoStorageUrl ?? this.photoStorageUrl,
      photoStorageKey: photoStorageKey ?? this.photoStorageKey,
      photoStorageBucket: photoStorageBucket ?? this.photoStorageBucket,
      photoStorageKind: photoStorageKind ?? this.photoStorageKind,
    );
  }

  String get _baseUrl => photoStorageUrl.trim().replaceAll(RegExp(r'/+$'), '');

  /// URL publik untuk membaca satu foto.
  /// Supabase pakai jalur storage khusus; jenis lain dianggap sudah publik
  /// di [photoStorageUrl]/[photoStorageBucket].
  String publicPhotoUrl(String path) => isSupabaseStorage
      ? '$_baseUrl/storage/v1/object/public/${photoStorageBucket.trim()}/$path'
      : '$_baseUrl/${photoStorageBucket.trim()}/$path';

  /// URL unggah (PUT) sesuai jenis penyedia.
  String uploadUrl(String object) => isSupabaseStorage
      ? '$_baseUrl/storage/v1/object/${photoStorageBucket.trim()}/$object'
      : '$_baseUrl/${photoStorageBucket.trim()}/$object';

  Map<String, dynamic> toMap() => {
        'is_online_enabled': isOnlineEnabled,
        'auto_sync': autoSync,
        'sync_interval_seconds': syncIntervalSeconds,
        'raw_pasted_config': rawPastedConfig,
        'project_id': projectId,
        'api_key': apiKey,
        'custom_endpoint': customEndpoint,
        'last_sync_at': lastSyncAt,
        'last_sync_message': lastSyncMessage,
        'connected_at': connectedAt,
        'sync_schedule': syncSchedule,
        'scheduled_sync_hour': scheduledSyncHour,
        'last_scheduled_sync_at': lastScheduledSyncAt,
        'active_payment_methods': activePaymentMethods,
        'photo_storage_url': photoStorageUrl,
        'photo_storage_key': photoStorageKey,
        'photo_storage_bucket': photoStorageBucket,
        'photo_storage_kind': photoStorageKind,
      };

  factory FirebaseEndpointConfig.fromMap(Map<String, dynamic> map) {
    return FirebaseEndpointConfig(
      isOnlineEnabled: map['is_online_enabled'] == true,
      autoSync: map['auto_sync'] != false,
      syncIntervalSeconds:
          int.tryParse(map['sync_interval_seconds']?.toString() ?? '20') ?? 20,
      rawPastedConfig: (map['raw_pasted_config'] ?? '').toString(),
      projectId: (map['project_id'] ?? '').toString(),
      apiKey: (map['api_key'] ?? '').toString(),
      customEndpoint: (map['custom_endpoint'] ?? '').toString(),
      lastSyncAt: map['last_sync_at']?.toString(),
      lastSyncMessage:
          (map['last_sync_message'] ?? 'Mode Database Lokal (Offline)')
              .toString(),
      connectedAt: map['connected_at']?.toString(),
      syncSchedule: (map['sync_schedule'] ?? 'auto').toString(),
      scheduledSyncHour:
          int.tryParse(map['scheduled_sync_hour']?.toString() ?? '22') ?? 22,
      lastScheduledSyncAt: map['last_scheduled_sync_at']?.toString(),
      activePaymentMethods: map['active_payment_methods'] != null
          ? List<String>.from(map['active_payment_methods'])
          : ['Tunai', 'QRIS', 'Transfer', 'Debit'],
      photoStorageUrl: (map['photo_storage_url'] ?? '').toString(),
      photoStorageKey: (map['photo_storage_key'] ?? '').toString(),
      photoStorageBucket:
          (map['photo_storage_bucket'] ?? 'menu-photos').toString(),
      photoStorageKind: (map['photo_storage_kind'] ?? 'supabase').toString(),
    );
  }

  /// Parses pasted JS snippet (`const firebaseConfig = { ... }`), JSON, or URL.
  static FirebaseEndpointConfig parseFromRawInput(
    String raw, {
    FirebaseEndpointConfig? current,
  }) {
    final base = current ?? const FirebaseEndpointConfig();
    final text = raw.trim();
    if (text.isEmpty) {
      return base.copyWith(
        rawPastedConfig: '',
        projectId: '',
        apiKey: '',
        customEndpoint: '',
        isOnlineEnabled: false,
        lastSyncMessage: 'Mode Database Lokal (Offline)',
      );
    }

    String extractedProjectId = '';
    String extractedApiKey = '';
    String extractedEndpoint = '';

    // Check if user pasted a direct URL
    if (text.startsWith('http://') || text.startsWith('https://')) {
      extractedEndpoint = text;
      final projMatch = RegExp(r'projects/([a-zA-Z0-9_-]+)').firstMatch(text);
      if (projMatch != null) {
        extractedProjectId = projMatch.group(1) ?? '';
      }
      final keyMatch = RegExp(r'[?&]key=([a-zA-Z0-9_-]+)').firstMatch(text);
      if (keyMatch != null) {
        extractedApiKey = keyMatch.group(1) ?? '';
      }
    } else {
      // Parse JS or JSON firebaseConfig snippet
      final projRegex =
          RegExp(r'''projectId\s*:\s*["']([^"']+)["']|"projectId"\s*:\s*"([^"]+)"''');
      final keyRegex =
          RegExp(r'''apiKey\s*:\s*["']([^"']+)["']|"apiKey"\s*:\s*"([^"]+)"''');

      final pm = projRegex.firstMatch(text);
      if (pm != null) {
        extractedProjectId = (pm.group(1) ?? pm.group(2) ?? '').trim();
      }
      final km = keyRegex.firstMatch(text);
      if (km != null) {
        extractedApiKey = (km.group(1) ?? km.group(2) ?? '').trim();
      }

      // If user just pasted a plain projectId like "studio-8544978572-a05a9"
      if (extractedProjectId.isEmpty &&
          !text.contains(' ') &&
          !text.contains('{')) {
        extractedProjectId = text;
      }
    }

    return base.copyWith(
      rawPastedConfig: text,
      projectId: extractedProjectId,
      apiKey: extractedApiKey,
      customEndpoint: extractedEndpoint,
      isOnlineEnabled:
          extractedProjectId.isNotEmpty || extractedEndpoint.isNotEmpty,
      lastSyncMessage:
          (extractedProjectId.isNotEmpty || extractedEndpoint.isNotEmpty)
              ? 'Endpoint siap • Menunggu sinkronisasi'
              : 'Format endpoint belum lengkap',
    );
  }
}

class ActivityLogModel {
  final String id;
  final String actorId;
  final String actorName;
  final String actorRole;
  final String action; // 'create' | 'update' | 'delete' | 'login' | 'logout' | 'config' | 'restore'
  final String target; // 'menu' | 'stock' | 'expense' | 'user' | 'transaction' | 'config' | 'backup'
  final String detail;
  final String createdAt;

  const ActivityLogModel({
    required this.id,
    required this.actorId,
    required this.actorName,
    required this.actorRole,
    required this.action,
    required this.target,
    required this.detail,
    required this.createdAt,
  });

  String get actionLabel {
    switch (action) {
      case 'create':
        return 'Menambah';
      case 'update':
        return 'Mengubah';
      case 'delete':
        return 'Menghapus';
      case 'login':
        return 'Login';
      case 'logout':
        return 'Logout';
      case 'config':
        return 'Ubah Pengaturan';
      case 'restore':
        return 'Restore Backup';
      default:
        return action;
    }
  }

  String get targetLabel {
    switch (target) {
      case 'menu':
        return 'Master Menu';
      case 'stock':
        return 'Stok Bahan';
      case 'expense':
        return 'Biaya Operasional';
      case 'user':
        return 'Akun & Hak Akses';
      case 'transaction':
        return 'Transaksi';
      case 'config':
        return 'Database & Firebase';
      case 'backup':
        return 'Backup Data';
      case 'auth':
        return 'Kredensial Akun';
      default:
        return target;
    }
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'actor_id': actorId,
        'actor_name': actorName,
        'actor_role': actorRole,
        'action': action,
        'target': target,
        'detail': detail,
        'created_at': createdAt,
      };

  factory ActivityLogModel.fromMap(Map<String, dynamic> map) {
    return ActivityLogModel(
      id: (map['id'] ?? '').toString(),
      actorId: (map['actor_id'] ?? '').toString(),
      actorName: (map['actor_name'] ?? 'Sistem').toString(),
      actorRole: (map['actor_role'] ?? '').toString(),
      action: (map['action'] ?? 'update').toString(),
      target: (map['target'] ?? '').toString(),
      detail: (map['detail'] ?? '').toString(),
      createdAt:
          (map['created_at'] ?? DateTime.now().toIso8601String()).toString(),
    );
  }
}

/// Data pemulihan darurat offline untuk akun Owner:
/// 1. Hash kunci darurat Master Key (DFR-XXXX-...)
/// 2. Dua pertanyaan keamanan kustom & hash jawabannya
/// 3. Rate limiting (pencatatan percobaan salah & lockout timestamp)
class SecurityRecoveryModel {
  final String masterKeyHash;
  final String question1;
  final String answer1Hash;
  final String question2;
  final String answer2Hash;

  /// Penanda perangkat tempat jawaban dibuat (12 char pertama hash pepper).
  /// Kalau perangkat berganti lewat restore backup, jalur pertanyaan dikunci
  /// dan user diarahkan ke jalur Kunci Darurat.
  final String pepperId;
  final int failedAttempts;
  final String? lockedUntil;
  final String createdAt;
  final String? lastUsedAt;

  const SecurityRecoveryModel({
    required this.masterKeyHash,
    required this.question1,
    required this.answer1Hash,
    required this.question2,
    required this.answer2Hash,
    this.pepperId = '',
    this.failedAttempts = 0,
    this.lockedUntil,
    required this.createdAt,
    this.lastUsedAt,
  });

  bool get isLockedOut {
    if (lockedUntil == null) return false;
    final until = DateTime.tryParse(lockedUntil!);
    if (until == null) return false;
    return DateTime.now().isBefore(until);
  }

  int get remainingLockoutSeconds {
    if (lockedUntil == null) return 0;
    final until = DateTime.tryParse(lockedUntil!);
    if (until == null) return 0;
    final diff = until.difference(DateTime.now()).inSeconds;
    return diff > 0 ? diff : 0;
  }

  SecurityRecoveryModel copyWith({
    String? masterKeyHash,
    String? question1,
    String? answer1Hash,
    String? question2,
    String? answer2Hash,
    String? pepperId,
    int? failedAttempts,
    String? lockedUntil,
    String? createdAt,
    String? lastUsedAt,
    bool clearLockout = false,
  }) {
    return SecurityRecoveryModel(
      masterKeyHash: masterKeyHash ?? this.masterKeyHash,
      question1: question1 ?? this.question1,
      answer1Hash: answer1Hash ?? this.answer1Hash,
      question2: question2 ?? this.question2,
      answer2Hash: answer2Hash ?? this.answer2Hash,
      pepperId: pepperId ?? this.pepperId,
      failedAttempts: failedAttempts ?? this.failedAttempts,
      lockedUntil: clearLockout ? null : (lockedUntil ?? this.lockedUntil),
      createdAt: createdAt ?? this.createdAt,
      lastUsedAt: lastUsedAt ?? this.lastUsedAt,
    );
  }

  Map<String, dynamic> toMap() => {
        'master_key_hash': masterKeyHash,
        'question_1': question1,
        'answer_1_hash': answer1Hash,
        'question_2': question2,
        'answer_2_hash': answer2Hash,
        'pepper_id': pepperId,
        'failed_attempts': failedAttempts,
        'locked_until': lockedUntil,
        'created_at': createdAt,
        'last_used_at': lastUsedAt,
      };

  factory SecurityRecoveryModel.fromMap(Map<String, dynamic> map) {
    return SecurityRecoveryModel(
      masterKeyHash: (map['master_key_hash'] ?? '').toString(),
      question1: (map['question_1'] ?? '').toString(),
      answer1Hash: (map['answer_1_hash'] ?? '').toString(),
      question2: (map['question_2'] ?? '').toString(),
      answer2Hash: (map['answer_2_hash'] ?? '').toString(),
      pepperId: (map['pepper_id'] ?? '').toString(),
      failedAttempts:
          int.tryParse(map['failed_attempts']?.toString() ?? '0') ?? 0,
      lockedUntil: map['locked_until']?.toString(),
      createdAt:
          (map['created_at'] ?? DateTime.now().toIso8601String()).toString(),
      lastUsedAt: map['last_used_at']?.toString(),
    );
  }
}


/// Pesanan ditahan: keranjang yang belum dibayar, disimpan di perangkat.
/// Dipakai saat pembeli belum siap bayar, supaya giliran berikutnya lancar.
class HeldOrderModel {
  final String id;

  /// Label pembeli/meja, mis. "Meja 4 - Budi".
  final String label;
  final List<OrderItemModel> items;
  final bool takeaway;
  final String cashierId;
  final String cashierName;
  final String createdAt;

  const HeldOrderModel({
    required this.id,
    required this.label,
    required this.items,
    required this.takeaway,
    required this.cashierId,
    required this.cashierName,
    required this.createdAt,
  });

  int get subtotal => items.fold(0, (s, i) => s + i.subtotal);
  int get totalItem => items.fold(0, (s, i) => s + i.qty);

  Map<String, dynamic> toMap() => {
        'id': id,
        'label': label,
        'details': items.map((e) => e.toMap()).toList(),
        'takeaway': takeaway,
        'cashier_id': cashierId,
        'cashier_name': cashierName,
        'created_at': createdAt,
      };

  factory HeldOrderModel.fromMap(Map<String, dynamic> map) {
    final raw = map['details'];
    return HeldOrderModel(
      id: (map['id'] ?? '').toString(),
      label: (map['label'] ?? '').toString(),
      items: raw is List
          ? raw
              .whereType<Map>()
              .map((e) => OrderItemModel.fromMap(Map<String, dynamic>.from(e)))
              .toList()
          : const [],
      takeaway: map['takeaway'] == true,
      cashierId: (map['cashier_id'] ?? '').toString(),
      cashierName: (map['cashier_name'] ?? '').toString(),
      createdAt: (map['created_at'] ?? '').toString(),
    );
  }
}

/// Sesi kas (shift): modal awal saat buka, kas fisik saat tutup, selisih.
class ShiftModel {
  final String id;
  final String cashierId;
  final String cashierName;
  final String openedAt;
  final int openingCash;
  final String closedAt;
  final int closingCash;

  const ShiftModel({
    required this.id,
    required this.cashierId,
    required this.cashierName,
    required this.openedAt,
    required this.openingCash,
    this.closedAt = '',
    this.closingCash = 0,
  });

  bool get isOpen => closedAt.isEmpty;

  ShiftModel copyWith({String? closedAt, int? closingCash}) => ShiftModel(
        id: id,
        cashierId: cashierId,
        cashierName: cashierName,
        openedAt: openedAt,
        openingCash: openingCash,
        closedAt: closedAt ?? this.closedAt,
        closingCash: closingCash ?? this.closingCash,
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'cashier_id': cashierId,
        'cashier_name': cashierName,
        'opened_at': openedAt,
        'opening_cash': openingCash,
        'closed_at': closedAt,
        'closing_cash': closingCash,
      };

  factory ShiftModel.fromMap(Map<String, dynamic> map) => ShiftModel(
        id: (map['id'] ?? '').toString(),
        cashierId: (map['cashier_id'] ?? '').toString(),
        cashierName: (map['cashier_name'] ?? '').toString(),
        openedAt: (map['opened_at'] ?? '').toString(),
        openingCash: int.tryParse(map['opening_cash']?.toString() ?? '0') ?? 0,
        closedAt: (map['closed_at'] ?? '').toString(),
        closingCash: int.tryParse(map['closing_cash']?.toString() ?? '0') ?? 0,
      );
}
