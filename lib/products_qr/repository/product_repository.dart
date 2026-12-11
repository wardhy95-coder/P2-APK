import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../../shared/constants/app_constants.dart';
import '../../shared/sqlite/database.dart';
import '../../stock_movements/repository/stock_repository.dart';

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
    this.categoryId,
    this.categoryName,
    this.photoPath,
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
  final int? categoryId;
  final String? categoryName;
  final String? photoPath;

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
      categoryId: map['category_id'] as int?,
      categoryName: map['category_name'] as String?,
      photoPath: map['photo_path'] as String?,
    );
  }
}

class ProductCategory {
  const ProductCategory({required this.id, required this.name});

  final int id;
  final String name;

  factory ProductCategory.fromMap(Map<String, Object?> map) {
    return ProductCategory(id: map['id'] as int, name: map['name'] as String);
  }
}

class ProductRepository {
  static final ValueNotifier<int> categoriesRevision = ValueNotifier<int>(0);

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

  static Future<List<ProductCategory>> listCategories() async {
    final database = await AppDatabase.instance;
    final rows = await database.query('product_categories', orderBy: 'name');
    return rows.map(ProductCategory.fromMap).toList(growable: false);
  }

  static Future<List<Product>> list({
    String query = '',
    int? categoryId,
  }) async {
    final database = await AppDatabase.instance;
    final normalized = query.trim();
    final conditions = <String>['p.active = 1'];
    final arguments = <Object?>[];
    if (normalized.isNotEmpty) {
      conditions.add(
        '(p.name LIKE ? OR p.sku LIKE ? OR p.barcode LIKE ? OR '
        'p.internal_qr_code LIKE ?)',
      );
      arguments.addAll(List<Object>.filled(4, '%$normalized%'));
    }
    if (categoryId != null) {
      conditions.add('p.category_id = ?');
      arguments.add(categoryId);
    }
    final rows = await database.rawQuery('''
      SELECT p.*, c.name AS category_name
      FROM products p
      LEFT JOIN product_categories c ON c.id = p.category_id
      WHERE ${conditions.join(' AND ')}
      ORDER BY p.name
    ''', arguments);
    return rows.map(Product.fromMap).toList(growable: false);
  }

  static Future<void> createCategory({
    required int userId,
    required String name,
  }) async {
    final normalized = _validateCategoryName(name);
    final database = await AppDatabase.instance;
    final now = DateTime.now().toIso8601String();
    await database.transaction((transaction) async {
      await _requireProductManager(transaction, userId);
      await _assertCategoryNameAvailable(transaction, normalized);
      final categoryId = await transaction.insert('product_categories', {
        'name': normalized,
        'created_at': now,
        'updated_at': now,
      }, conflictAlgorithm: ConflictAlgorithm.abort);
      await _recordCategoryAudit(
        transaction,
        userId: userId,
        action: 'CREATE',
        categoryId: categoryId,
        name: normalized,
        createdAt: now,
      );
    });
    categoriesRevision.value++;
  }

  static Future<void> renameCategory({
    required int userId,
    required int id,
    required String name,
  }) async {
    final normalized = _validateCategoryName(name);
    final database = await AppDatabase.instance;
    final now = DateTime.now().toIso8601String();
    await database.transaction((transaction) async {
      await _requireProductManager(transaction, userId);
      await _assertCategoryNameAvailable(
        transaction,
        normalized,
        exceptCategoryId: id,
      );
      final updated = await transaction.update(
        'product_categories',
        {'name': normalized, 'updated_at': now},
        where: 'id = ?',
        whereArgs: [id],
        conflictAlgorithm: ConflictAlgorithm.abort,
      );
      if (updated != 1) throw StateError('Kategori tidak ditemukan');
      await _recordCategoryAudit(
        transaction,
        userId: userId,
        action: 'RENAME',
        categoryId: id,
        name: normalized,
        createdAt: now,
      );
    });
    categoriesRevision.value++;
  }

  static Future<void> deleteCategory({
    required int userId,
    required int id,
  }) async {
    final database = await AppDatabase.instance;
    final now = DateTime.now().toIso8601String();
    await database.transaction((transaction) async {
      await _requireProductManager(transaction, userId);
      final categories = await transaction.query(
        'product_categories',
        columns: ['name'],
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (categories.isEmpty) throw StateError('Kategori tidak ditemukan');
      final name = categories.first['name'] as String;
      await transaction.delete(
        'product_categories',
        where: 'id = ?',
        whereArgs: [id],
      );
      await _recordCategoryAudit(
        transaction,
        userId: userId,
        action: 'DELETE',
        categoryId: id,
        name: name,
        createdAt: now,
      );
    });
    categoriesRevision.value++;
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
    int? categoryId,
    String? photoSourcePath,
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
    final photoPath = photoSourcePath == null
        ? null
        : await _copyPhotoIntoAppDirectory(photoSourcePath);
    try {
      await database.transaction((transaction) async {
        await _requireProductManager(transaction, userId);
        await StockRepository.ensureNoActiveOpname(transaction);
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
          'category_id': categoryId,
          'photo_path': photoPath,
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
    } catch (_) {
      await _removeCopiedPhoto(photoPath);
      rethrow;
    }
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
    int? categoryId,
    String? photoSourcePath,
    bool removePhoto = false,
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
    final photoPath = photoSourcePath == null
        ? null
        : await _copyPhotoIntoAppDirectory(photoSourcePath);
    try {
      await database.transaction((transaction) async {
        await _requireProductManager(transaction, userId);
        await _assertBarcodeAvailable(
          transaction,
          barcode,
          exceptProductId: id,
        );
        final values = <String, Object?>{
          'sku': sku.trim(),
          'barcode': barcode?.trim().isEmpty == true ? null : barcode?.trim(),
          'name': name.trim(),
          'base_price': basePrice,
          'selling_price': sellingPrice,
          'minimum_selling_price': minimumSellingPrice,
          'unit': unit.trim(),
          'minimum_stock': minimumStock,
          'category_id': categoryId,
          'updated_at': DateTime.now().toIso8601String(),
        };
        if (photoPath != null || removePhoto) {
          values['photo_path'] = photoPath;
        }
        final updated = await transaction.update(
          'products',
          values,
          where: 'id = ?',
          whereArgs: [id],
          conflictAlgorithm: ConflictAlgorithm.abort,
        );
        if (updated != 1) throw StateError('Produk tidak ditemukan');
      });
    } catch (_) {
      await _removeCopiedPhoto(photoPath);
      rethrow;
    }
  }

  static Future<void> deactivate({required int id, required int userId}) async {
    final database = await AppDatabase.instance;
    await database.transaction((transaction) async {
      await _requireProductManager(transaction, userId);
      await StockRepository.ensureNoActiveOpname(transaction);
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

  static String _validateCategoryName(String name) {
    final normalized = name.trim();
    if (normalized.isEmpty || normalized.length > 80) {
      throw ArgumentError('Nama kategori wajib diisi (maksimal 80 karakter)');
    }
    return normalized;
  }

  static Future<void> _assertCategoryNameAvailable(
    DatabaseExecutor transaction,
    String name, {
    int? exceptCategoryId,
  }) async {
    final duplicate = await transaction.query(
      'product_categories',
      columns: ['id'],
      where: exceptCategoryId == null ? 'name = ?' : 'name = ? AND id != ?',
      whereArgs: exceptCategoryId == null ? [name] : [name, exceptCategoryId],
      limit: 1,
    );
    if (duplicate.isNotEmpty) {
      throw StateError('Kategori "$name" sudah ada');
    }
  }

  static Future<String> _copyPhotoIntoAppDirectory(String sourcePath) async {
    final source = File(sourcePath);
    if (!await source.exists()) {
      throw StateError('File foto produk tidak ditemukan');
    }
    final directory = await getApplicationDocumentsDirectory();
    final photoDirectory = Directory(
      path.join(directory.path, 'product_photos'),
    );
    await photoDirectory.create(recursive: true);
    final extension = path.extension(sourcePath).toLowerCase();
    final safeExtension = RegExp(r'^\.[a-z0-9]{1,5}$').hasMatch(extension)
        ? extension
        : '.jpg';
    final random = Random.secure().nextInt(1 << 32).toRadixString(16);
    final destination = File(
      path.join(
        photoDirectory.path,
        '${DateTime.now().microsecondsSinceEpoch}_$random$safeExtension',
      ),
    );
    await source.copy(destination.path);
    return destination.path;
  }

  static Future<void> _removeCopiedPhoto(String? photoPath) async {
    if (photoPath == null) return;
    final file = File(photoPath);
    if (await file.exists()) await file.delete();
  }

  static Future<void> _recordCategoryAudit(
    DatabaseExecutor transaction, {
    required int userId,
    required String action,
    required int categoryId,
    required String name,
    required String createdAt,
  }) async {
    await transaction.insert('audit_log', {
      'user_id': userId,
      'action': 'PRODUCT_CATEGORY_$action',
      'entity_type': 'PRODUCT_CATEGORY',
      'entity_id': categoryId.toString(),
      'detail': name,
      'created_at': createdAt,
    });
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
