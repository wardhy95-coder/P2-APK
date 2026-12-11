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

    final database = await AppDatabase.instance;
    await database.transaction((transaction) async {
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
      final sessionId = await transaction.insert('stock_opname_sessions', {
        'mode': mode,
        'status': 'OPEN',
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

  static Future<void> countOpnameItem({
    required int itemId,
    required double countedQty,
  }) async {
    final database = await AppDatabase.instance;
    final rows = await database.query(
      'stock_opname_items',
      columns: ['system_qty'],
      where: 'id = ?',
      whereArgs: [itemId],
      limit: 1,
    );
    if (rows.isEmpty) throw StateError('Item opname tidak ditemukan');
    final systemQty = (rows.first['system_qty'] as num).toDouble();
    await database.update(
      'stock_opname_items',
      {'counted_qty': countedQty, 'variance': countedQty - systemQty},
      where: 'id = ?',
      whereArgs: [itemId],
    );
  }

  static Future<List<Map<String, Object?>>> listOpnameItems(
    int sessionId,
  ) async {
    final database = await AppDatabase.instance;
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
    required double tolerance,
    required int finalizerId,
  }) async {
    final database = await AppDatabase.instance;
    return database.transaction((transaction) async {
      final items = await transaction.rawQuery(
        '''
        SELECT oi.id, oi.product_id, oi.system_qty, oi.counted_qty,
               oi.variance, oi.approved_by
        FROM stock_opname_items oi
        WHERE oi.session_id = ? AND oi.counted_qty IS NOT NULL
        ''',
        [sessionId],
      );
      var pendingApproval = false;
      for (final item in items) {
        final variance = (item['variance'] as num).toDouble();
        final approvedBy = item['approved_by'] as int?;
        if (variance.abs() <= tolerance) {
          await transaction.update(
            'stock_opname_items',
            {'approved_by': finalizerId},
            where: 'id = ?',
            whereArgs: [item['id']],
          );
        } else if (approvedBy == null) {
          pendingApproval = true;
          continue;
        }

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
          'status': pendingApproval ? 'PENDING_OWNER_APPROVAL' : 'FINALIZED',
          'finalized_at': pendingApproval
              ? null
              : DateTime.now().toIso8601String(),
          'finalized_by': pendingApproval ? null : finalizerId,
        },
        where: 'id = ?',
        whereArgs: [sessionId],
      );
      return pendingApproval;
    });
  }

  static Future<void> approveOpnameVariance({
    required int itemId,
    required int ownerId,
  }) async {
    final database = await AppDatabase.instance;
    await database.update(
      'stock_opname_items',
      {'approved_by': ownerId},
      where: 'id = ?',
      whereArgs: [itemId],
    );
  }
}
