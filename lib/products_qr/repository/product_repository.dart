import 'dart:math';

import 'package:sqflite/sqflite.dart';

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
      limit: 1,
    );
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
    final database = await AppDatabase.instance;
    final now = DateTime.now().toIso8601String();
    await database.transaction((transaction) async {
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
          'created_at': now,
        });
      }
    });
  }

  static Future<void> update({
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
    final database = await AppDatabase.instance;
    await database.update(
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
  }

  static Future<void> deactivate(int id) async {
    final database = await AppDatabase.instance;
    await database.update(
      'products',
      {'active': 0, 'updated_at': DateTime.now().toIso8601String()},
      where: 'id = ?',
      whereArgs: [id],
    );
  }
}
