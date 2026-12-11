import 'package:sqflite/sqflite.dart';

import '../../shared/constants/app_constants.dart';
import '../../shared/sqlite/database.dart';

class AddOn {
  const AddOn({
    required this.id,
    required this.name,
    required this.price,
    required this.active,
    this.productId,
    this.productName,
  });

  final int id;
  final String name;
  final int price;
  final bool active;
  final int? productId;
  final String? productName;

  factory AddOn.fromMap(Map<String, Object?> map) {
    return AddOn(
      id: map['id'] as int,
      name: map['name'] as String,
      price: map['price'] as int,
      active: map['active'] == 1,
      productId: map['product_id'] as int?,
      productName: map['product_name'] as String?,
    );
  }
}

class AddOnRepository {
  static Future<List<AddOn>> listAvailableForProduct(int productId) async {
    final database = await AppDatabase.instance;
    final rows = await database.rawQuery(
      '''
      SELECT id, name, price, active, product_id
      FROM add_ons
      WHERE active = 1 AND (product_id IS NULL OR product_id = ?)
      ORDER BY name COLLATE NOCASE, id
      ''',
      [productId],
    );
    return rows.map(AddOn.fromMap).toList(growable: false);
  }

  static Future<List<AddOn>> listAll() async {
    final database = await AppDatabase.instance;
    final rows = await database.rawQuery('''
      SELECT add_ons.*, products.name AS product_name
      FROM add_ons
      LEFT JOIN products ON products.id = add_ons.product_id
      ORDER BY add_ons.active DESC, add_ons.name COLLATE NOCASE, add_ons.id
    ''');
    return rows.map(AddOn.fromMap).toList(growable: false);
  }

  static Future<void> create({
    required int userId,
    required String name,
    required int price,
    int? productId,
  }) async {
    final normalizedName = _validate(name, price);
    final database = await AppDatabase.instance;
    final now = DateTime.now().toIso8601String();
    await database.transaction((transaction) async {
      await _requireManager(transaction, userId);
      await _validateProduct(transaction, productId);
      final addOnId = await transaction.insert('add_ons', {
        'product_id': productId,
        'name': normalizedName,
        'price': price,
        'active': 1,
        'created_at': now,
        'updated_at': now,
      }, conflictAlgorithm: ConflictAlgorithm.abort);
      await _recordAudit(
        transaction,
        userId: userId,
        action: 'CREATE',
        addOnId: addOnId,
        detail: '$normalizedName • $price',
        createdAt: now,
      );
    });
  }

  static Future<void> update({
    required int userId,
    required int id,
    required String name,
    required int price,
    int? productId,
  }) async {
    final normalizedName = _validate(name, price);
    final database = await AppDatabase.instance;
    final now = DateTime.now().toIso8601String();
    await database.transaction((transaction) async {
      await _requireManager(transaction, userId);
      await _validateProduct(transaction, productId, requireActive: false);
      final updated = await transaction.update(
        'add_ons',
        {
          'product_id': productId,
          'name': normalizedName,
          'price': price,
          'updated_at': now,
        },
        where: 'id = ?',
        whereArgs: [id],
        conflictAlgorithm: ConflictAlgorithm.abort,
      );
      if (updated != 1) throw StateError('Add-On tidak ditemukan');
      await _recordAudit(
        transaction,
        userId: userId,
        action: 'UPDATE',
        addOnId: id,
        detail: '$normalizedName • $price',
        createdAt: now,
      );
    });
  }

  static Future<void> setActive({
    required int userId,
    required int id,
    required bool active,
  }) async {
    final database = await AppDatabase.instance;
    final now = DateTime.now().toIso8601String();
    await database.transaction((transaction) async {
      await _requireManager(transaction, userId);
      final updated = await transaction.update(
        'add_ons',
        {'active': active ? 1 : 0, 'updated_at': now},
        where: 'id = ?',
        whereArgs: [id],
      );
      if (updated != 1) throw StateError('Add-On tidak ditemukan');
      await _recordAudit(
        transaction,
        userId: userId,
        action: active ? 'ACTIVATE' : 'DEACTIVATE',
        addOnId: id,
        detail: 'active=${active ? 1 : 0}',
        createdAt: now,
      );
    });
  }

  static String _validate(String name, int price) {
    final normalized = name.trim();
    if (normalized.isEmpty || normalized.length > 80) {
      throw ArgumentError('Nama Add-On wajib diisi (maksimal 80 karakter)');
    }
    if (price < 0) throw ArgumentError('Harga Add-On tidak boleh negatif');
    return normalized;
  }

  static Future<void> _validateProduct(
    DatabaseExecutor database,
    int? productId, {
    bool requireActive = true,
  }) async {
    if (productId == null) return;
    final products = await database.query(
      'products',
      columns: ['id'],
      where: requireActive ? 'id = ? AND active = 1' : 'id = ?',
      whereArgs: [productId],
      limit: 1,
    );
    if (products.isEmpty) throw StateError('Produk Add-On tidak ditemukan');
  }

  static Future<void> _requireManager(
    DatabaseExecutor database,
    int userId,
  ) async {
    final users = await database.query(
      'users',
      columns: ['id'],
      where: 'id = ? AND active = 1 AND role IN (?, ?)',
      whereArgs: [userId, UserRoles.owner, UserRoles.admin],
      limit: 1,
    );
    if (users.isEmpty) {
      throw StateError('Pengelolaan Add-On hanya tersedia untuk Owner/Admin');
    }
  }

  static Future<void> _recordAudit(
    DatabaseExecutor database, {
    required int userId,
    required String action,
    required int addOnId,
    required String detail,
    required String createdAt,
  }) async {
    await database.insert('audit_log', {
      'user_id': userId,
      'action': 'ADD_ON_$action',
      'entity_type': 'ADD_ON',
      'entity_id': addOnId.toString(),
      'detail': detail,
      'created_at': createdAt,
    });
  }
}
