import 'dart:math';

import 'package:sqflite/sqflite.dart';

import '../../shared/constants/app_constants.dart';
import '../../shared/sqlite/database.dart';

class Product {
  Product({
    required this.id,
    required this.sku,
    required this.barcode,
    required this.internalQrCode,
    required this.name,
    required this.basePrice,
    required this.sellingPrice,
    required this.minimumSellingPrice,
    required this.unit,
    required this.stockQuantity,
    required this.minimumStock,
  });

  final int id;
  final String sku;
  final String? barcode;
  final String internalQrCode;
  final String name;
  final int basePrice;
  final int sellingPrice;
  final int minimumSellingPrice;
  final String unit;
  final double stockQuantity;
  final double minimumStock;

  factory Product.fromMap(Map<String, Object?> map) {
    return Product(
      id: map['id'] as int,
      sku: map['sku'] as String,
      barcode: map['barcode'] as String?,
      internalQrCode: map['internal_qr_code'] as String,
      name: map['name'] as String,
      basePrice: map['base_price'] as int,
      sellingPrice: map['selling_price'] as int,
      minimumSellingPrice: map['minimum_selling_price'] as int,
      unit: map['unit'] as String,
      stockQuantity: (map['stock_quantity'] as num).toDouble(),
      minimumStock: (map['minimum_stock'] as num).toDouble(),
    );
  }
}

class ProductRepository {
  static Future<Product?> findByCode(String code) async {
    final database = await AppDatabase.instance;
    final rows = await database.query(
      'products',
      where: 'active = 1 AND (sku = ? OR barcode = ? OR internal_qr_code = ?)',
      whereArgs: [code, code, code],
      limit: 2,
    );
    if (rows.length > 1) {
      throw StateError('Kode "$code" digunakan oleh lebih dari satu produk');
    }
    return rows.isEmpty ? null : Product.fromMap(rows.first);
  }

  static Future<List<Product>> list({String query = ''}) async {
    final database = await AppDatabase.instance;
    final normalized = query.trim();
    final rows = normalized.isEmpty
        ? await database.query('products', where: 'active = 1', orderBy: 'name')
        : await database.query(
            'products',
            where: 'active = 1 AND (name LIKE ? OR sku LIKE ? OR barcode LIKE ? OR internal_qr_code LIKE ?)',
            whereArgs: [
              '%$normalized%',
              '%$normalized%',
              '%$normalized%',
              '%$normalized%',
            ],
            orderBy: 'name',
          );
    return rows.map(Product.fromMap).toList(growable: false);
  }

  static String createInternalQrCode() {
    final now = DateTime.now();
    final random = Random.secure().nextInt(1000000).toString().padLeft(6, '0');
    return 'PRD-${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}$random';
  }

  static Future<void> create({
    required int userId,
    required String sku,
    required String? barcode,
    required String name,
    required int basePrice,
    required int sellingPrice,
    required int minimumSellingPrice,
    required String unit,
    required double stockQuantity,
    required double minimumStock,
  }) async {
    _validatePrices(
      basePrice: basePrice,
      sellingPrice: sellingPrice,
      minimumSellingPrice: minimumSellingPrice,
    );
    if (!stockQuantity.isFinite ||
        stockQuantity < 0 ||
        !minimumStock.isFinite ||
        minimumStock < 0) {
      throw ArgumentError('Jumlah stok harus berupa angka valid nonnegatif');
    }
    final database = await AppDatabase.instance;
    final now = DateTime.now().toIso8601String();
    await database.transaction((transaction) async {
      await _requireProductManager(transaction, userId);
      await _assertBarcodeAvailable(transaction, barcode);
      final productId = await transaction.insert('products', {
        'sku': sku.trim(),
        'barcode': barcode?.trim().isEmpty == true ? null : barcode?.trim(),
        'internal_qr_code': createInternalQrCode(),
        'name': name.trim(),
        'base_price': basePrice,
        'selling_price': sellingPrice,
        'minimum_selling_price': minimumSellingPrice,
        'unit': unit.trim(),
        'stock_quantity': stockQuantity,
        'minimum_stock': minimumStock,
        'active': 1,
        'created_at': now,
        'updated_at': now,
      }, conflictAlgorithm: ConflictAlgorithm.abort);
      if (stockQuantity != 0) {
        await transaction.insert('stock_movements', {
          'product_id': productId,
          'movement_type': 'STOCK_IN',
          'quantity_delta': stockQuantity,
          'balance_before': 0,
          'balance_after': stockQuantity,
          'reference_id': 'INITIAL-STOCK',
          'note': 'Stok awal produk',
          'user_id': userId,
          'created_at': now,
        });
      }
    });
  }

  static Future<void> update({
    required int userId,
    required int id,
    required String sku,
    required String? barcode,
    required String name,
    required int basePrice,
    required int sellingPrice,
    required int minimumSellingPrice,
    required String unit,
    required double minimumStock,
  }) async {
    _validatePrices(
      basePrice: basePrice,
      sellingPrice: sellingPrice,
      minimumSellingPrice: minimumSellingPrice,
    );
    if (!minimumStock.isFinite || minimumStock < 0) {
      throw ArgumentError('Stok minimum harus berupa angka valid nonnegatif');
    }
    final database = await AppDatabase.instance;
    await database.transaction((transaction) async {
      await _requireProductManager(transaction, userId);
      await _assertBarcodeAvailable(transaction, barcode, exceptProductId: id);
      final updated = await transaction.update(
        'products',
        {
          'sku': sku.trim(),
          'barcode': barcode?.trim().isEmpty == true ? null : barcode?.trim(),
          'name': name.trim(),
          'base_price': basePrice,
          'selling_price': sellingPrice,
          'minimum_selling_price': minimumSellingPrice,
          'unit': unit.trim(),
          'minimum_stock': minimumStock,
          'updated_at': DateTime.now().toIso8601String(),
        },
        where: 'id = ?',
        whereArgs: [id],
        conflictAlgorithm: ConflictAlgorithm.abort,
      );
      if (updated != 1) throw StateError('Produk tidak ditemukan');
    });
  }

  static Future<void> deactivate({required int id, required int userId}) async {
    final database = await AppDatabase.instance;
    await database.transaction((transaction) async {
      await _requireProductManager(transaction, userId);
      final updated = await transaction.update(
        'products',
        {'active': 0, 'updated_at': DateTime.now().toIso8601String()},
        where: 'id = ?',
        whereArgs: [id],
      );
      if (updated != 1) throw StateError('Produk tidak ditemukan');
    });
  }

  static void _validatePrices({
    required int basePrice,
    required int sellingPrice,
    required int minimumSellingPrice,
  }) {
    if (basePrice < 0 ||
        sellingPrice < 0 ||
        minimumSellingPrice < 0 ||
        minimumSellingPrice > sellingPrice) {
      throw ArgumentError(
        'Harga harus nonnegatif dan harga minimum tidak boleh '
        'melebihi harga jual',
      );
    }
  }

  static Future<void> _requireProductManager(
    DatabaseExecutor transaction,
    int userId,
  ) async {
    final users = await transaction.query(
      'users',
      columns: ['id'],
      where: 'id = ? AND active = 1 AND role IN (?, ?)',
      whereArgs: [userId, UserRoles.owner, UserRoles.admin],
      limit: 1,
    );
    if (users.isEmpty) {
      throw StateError('Akses produk hanya tersedia untuk Owner/Admin aktif');
    }
  }

  static Future<void> _assertBarcodeAvailable(
    DatabaseExecutor transaction,
    String? barcode, {
    int? exceptProductId,
  }) async {
    final normalized = barcode?.trim();
    if (normalized == null || normalized.isEmpty) return;
    final rows = await transaction.query(
      'products',
      columns: ['id'],
      where: exceptProductId == null
          ? 'barcode = ?'
          : 'barcode = ? AND id != ?',
      whereArgs: exceptProductId == null
          ? [normalized]
          : [normalized, exceptProductId],
      limit: 1,
    );
    if (rows.isNotEmpty) {
      throw StateError('Barcode "$normalized" sudah digunakan');
    }
  }
}
