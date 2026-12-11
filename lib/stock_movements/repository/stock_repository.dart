import 'package:sqflite/sqflite.dart';

import '../../shared/constants/app_constants.dart';
import '../../shared/sqlite/database.dart';

class StockMovementRow {
  StockMovementRow({
    required this.productName,
    required this.movementType,
    required this.quantityDelta,
    required this.balanceAfter,
    required this.createdAt,
  });

  final String productName;
  final String movementType;
  final double quantityDelta;
  final double balanceAfter;
  final String createdAt;
}

class StockRepository {
  static Future<void> adjustStock({
    required int productId,
    required double quantityDelta,
    required String movementType,
    required int userId,
    required String note,
  }) async {
    if (![
      StockMovementTypes.stockIn,
      StockMovementTypes.stockOut,
      StockMovementTypes.adjustment,
    ].contains(movementType)) {
      throw ArgumentError.value(movementType, 'movementType');
    }
    if (!quantityDelta.isFinite || quantityDelta == 0) {
      throw ArgumentError.value(quantityDelta, 'quantityDelta');
    }
    if ((movementType == StockMovementTypes.stockIn && quantityDelta < 0) ||
        (movementType == StockMovementTypes.stockOut && quantityDelta > 0)) {
      throw ArgumentError('Arah perubahan stok tidak sesuai jenis mutasi');
    }

    final database = await AppDatabase.instance;
    await database.transaction((transaction) async {
      await _requireInventoryManager(transaction, userId);
      await ensureNoActiveOpname(transaction);
      final rows = await transaction.query(
        'products',
        columns: ['stock_quantity', 'name'],
        where: 'id = ? AND active = 1',
        whereArgs: [productId],
        limit: 1,
      );
      if (rows.isEmpty) throw StateError('Produk tidak ditemukan');

      final balanceBefore = (rows.first['stock_quantity'] as num).toDouble();
      final balanceAfter = balanceBefore + quantityDelta;
      if (balanceAfter < 0) {
        throw StateError('Stok hasil penyesuaian tidak boleh negatif');
      }
      await transaction.update(
        'products',
        {
          'stock_quantity': balanceAfter,
          'updated_at': DateTime.now().toIso8601String(),
        },
        where: 'id = ?',
        whereArgs: [productId],
      );
      await transaction.insert('stock_movements', {
        'product_id': productId,
        'movement_type': movementType,
        'quantity_delta': quantityDelta,
        'balance_before': balanceBefore,
        'balance_after': balanceAfter,
        'reference_id': 'MANUAL',
        'note': note,
        'user_id': userId,
        'created_at': DateTime.now().toIso8601String(),
      });
    });
  }

  static Future<List<StockMovementRow>> movementHistory() async {
    final database = await AppDatabase.instance;
    final rows = await database.rawQuery('''
      SELECT p.name AS product_name,
             sm.movement_type,
             sm.quantity_delta,
             sm.balance_after,
             sm.created_at
      FROM stock_movements sm
      JOIN products p ON p.id = sm.product_id
      ORDER BY sm.id DESC
      LIMIT 200
    ''');
    return rows
        .map(
          (row) => StockMovementRow(
            productName: row['product_name'] as String,
            movementType: row['movement_type'] as String,
            quantityDelta: (row['quantity_delta'] as num).toDouble(),
            balanceAfter: (row['balance_after'] as num).toDouble(),
            createdAt: row['created_at'] as String,
          ),
        )
        .toList(growable: false);
  }

  static Future<int> createOpnameSession({
    required String mode,
    required int openedBy,
  }) async {
    final database = await AppDatabase.instance;
    return database.transaction((transaction) async {
      await _requireInventoryManager(transaction, openedBy);
      await ensureNoActiveOpname(transaction);
      final sessionId = await transaction.insert('stock_opname_sessions', {
        'mode': mode,
        'status': OpnameStatuses.open,
        'opened_by': openedBy,
        'opened_at': DateTime.now().toIso8601String(),
      });
      final products = await transaction.query(
        'products',
        columns: ['id', 'stock_quantity'],
        where: 'active = 1',
      );
      for (final product in products) {
        final systemQty = (product['stock_quantity'] as num).toDouble();
        await transaction.insert('stock_opname_items', {
          'session_id': sessionId,
          'product_id': product['id'],
          'system_qty': systemQty,
        });
      }
      return sessionId;
    });
  }

  static Future<List<Map<String, Object?>>> listOpenOpnameSessions({
    required int actorId,
  }) async {
    final database = await AppDatabase.instance;
    await _requireInventoryManager(database, actorId);
    final rows = await database.query(
      'stock_opname_sessions',
      where: 'status IN (?, ?)',
      whereArgs: [OpnameStatuses.open, OpnameStatuses.pendingOwnerApproval],
      orderBy: 'opened_at DESC',
    );
    return rows
        .map((row) => Map<String, Object?>.from(row))
        .toList(growable: false);
  }

  static Future<void> countOpnameItem({
    required int itemId,
    required double countedQty,
    required int actorId,
  }) async {
    if (!countedQty.isFinite || countedQty < 0) {
      throw ArgumentError.value(countedQty, 'countedQty');
    }
    final database = await AppDatabase.instance;
    await database.transaction((transaction) async {
      await _requireInventoryManager(transaction, actorId);
      final rows = await transaction.rawQuery(
        '''
        SELECT oi.system_qty, sessions.status
        FROM stock_opname_items oi
        JOIN stock_opname_sessions sessions ON sessions.id = oi.session_id
        WHERE oi.id = ?
        ''',
        [itemId],
      );
      if (rows.isEmpty ||
          ![
            OpnameStatuses.open,
            OpnameStatuses.pendingOwnerApproval,
          ].contains(rows.first['status'])) {
        throw StateError('Item opname tidak tersedia untuk dihitung');
      }
      final systemQty = (rows.first['system_qty'] as num).toDouble();
      await transaction.update(
        'stock_opname_items',
        {
          'counted_qty': countedQty,
          'variance': countedQty - systemQty,
          'approved_by': null,
        },
        where: 'id = ?',
        whereArgs: [itemId],
      );
    });
  }

  static Future<List<Map<String, Object?>>> listOpnameItems(
    int sessionId, {
    required int actorId,
  }) async {
    final database = await AppDatabase.instance;
    await _requireInventoryManager(database, actorId);
    final rows = await database.rawQuery(
      '''
      SELECT oi.id, oi.product_id, oi.system_qty, oi.counted_qty,
             oi.variance, oi.approved_by, p.name AS product_name
      FROM stock_opname_items oi
      JOIN products p ON p.id = oi.product_id
      WHERE oi.session_id = ?
      ORDER BY p.name
      ''',
      [sessionId],
    );
    return rows
        .map((row) => Map<String, Object?>.from(row))
        .toList(growable: false);
  }

  static Future<bool> finalizeOpname({
    required int sessionId,
    required int finalizerId,
  }) async {
    final database = await AppDatabase.instance;
    return database.transaction((transaction) async {
      await _requireInventoryManager(transaction, finalizerId);
      final sessions = await transaction.query(
        'stock_opname_sessions',
        columns: ['id'],
        where: 'id = ? AND status IN (?, ?)',
        whereArgs: [
          sessionId,
          OpnameStatuses.open,
          OpnameStatuses.pendingOwnerApproval,
        ],
        limit: 1,
      );
      if (sessions.isEmpty) {
        throw StateError('Sesi opname tidak tersedia untuk difinalisasi');
      }
      final items = await transaction.rawQuery(
        '''
        SELECT oi.id, oi.product_id, oi.system_qty, oi.counted_qty,
               oi.variance, oi.approved_by
        FROM stock_opname_items oi
        WHERE oi.session_id = ?
        ''',
        [sessionId],
      );
      if (items.isEmpty || items.any((item) => item['counted_qty'] == null)) {
        throw StateError('Hitung semua produk sebelum finalisasi opname');
      }
      final pendingApproval = items.any((item) {
        final variance = (item['variance'] as num).toDouble();
        return variance.abs() > 1 && item['approved_by'] == null;
      });
      if (pendingApproval) {
        await transaction.update(
          'stock_opname_sessions',
          {'status': OpnameStatuses.pendingOwnerApproval},
          where: 'id = ?',
          whereArgs: [sessionId],
        );
        return true;
      }
      for (final item in items) {
        final productId = item['product_id'] as int;
        final countedQty = (item['counted_qty'] as num).toDouble();
        final rows = await transaction.query(
          'products',
          columns: ['stock_quantity'],
          where: 'id = ?',
          whereArgs: [productId],
          limit: 1,
        );
        if (rows.isEmpty) continue;
        final balanceBefore = (rows.first['stock_quantity'] as num).toDouble();
        if (balanceBefore == countedQty) continue;
        await transaction.update(
          'products',
          {
            'stock_quantity': countedQty,
            'updated_at': DateTime.now().toIso8601String(),
          },
          where: 'id = ?',
          whereArgs: [productId],
        );
        await transaction.insert('stock_movements', {
          'product_id': productId,
          'movement_type': StockMovementTypes.adjustment,
          'quantity_delta': countedQty - balanceBefore,
          'balance_before': balanceBefore,
          'balance_after': countedQty,
          'reference_id': 'OPNAME-$sessionId',
          'note': 'Penyesuaian hasil stok opname',
          'user_id': finalizerId,
          'created_at': DateTime.now().toIso8601String(),
        });
      }
      await transaction.update(
        'stock_opname_sessions',
        {
          'status': OpnameStatuses.finalized,
          'finalized_at': DateTime.now().toIso8601String(),
          'finalized_by': finalizerId,
        },
        where: 'id = ?',
        whereArgs: [sessionId],
      );
      return false;
    });
  }

  static Future<void> approveOpnameVariance({
    required int itemId,
    required int ownerId,
  }) async {
    final database = await AppDatabase.instance;
    await database.transaction((transaction) async {
      final owners = await transaction.query(
        'users',
        columns: ['id'],
        where: 'id = ? AND role = ? AND active = 1',
        whereArgs: [ownerId, UserRoles.owner],
        limit: 1,
      );
      if (owners.isEmpty) {
        throw StateError(
          'Persetujuan selisih hanya dapat dilakukan Owner aktif',
        );
      }
      final items = await transaction.rawQuery(
        '''
        SELECT oi.variance
        FROM stock_opname_items oi
        JOIN stock_opname_sessions sessions ON sessions.id = oi.session_id
        WHERE oi.id = ? AND oi.counted_qty IS NOT NULL
          AND sessions.status = ?
        ''',
        [itemId, OpnameStatuses.pendingOwnerApproval],
      );
      if (items.isEmpty || (items.first['variance'] as num).abs() <= 1) {
        throw StateError('Item tidak memerlukan persetujuan Owner');
      }
      await transaction.update(
        'stock_opname_items',
        {'approved_by': ownerId},
        where: 'id = ?',
        whereArgs: [itemId],
      );
    });
  }

  static Future<void> _requireInventoryManager(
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
      throw StateError('Mutasi stok hanya tersedia untuk Owner/Admin aktif');
    }
  }

  static Future<void> ensureNoActiveOpname(DatabaseExecutor database) async {
    final sessions = await database.query(
      'stock_opname_sessions',
      columns: ['id'],
      where: 'status IN (?, ?)',
      whereArgs: [OpnameStatuses.open, OpnameStatuses.pendingOwnerApproval],
      limit: 1,
    );
    if (sessions.isNotEmpty) {
      throw StateError(
        'Mutasi stok tidak dapat dilakukan selama sesi opname aktif',
      );
    }
  }
}
