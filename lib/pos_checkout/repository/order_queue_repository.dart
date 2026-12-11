import 'package:sqflite/sqflite.dart';

import '../../products_qr/repository/product_repository.dart';
import '../../shared/sqlite/database.dart';
import 'checkout_repository.dart';

class QueuedOrderSummary {
  const QueuedOrderSummary({
    required this.id,
    required this.customerLabel,
    required this.itemCount,
    required this.quantityCount,
    required this.subtotal,
    required this.updatedAt,
  });

  final int id;
  final String customerLabel;
  final int itemCount;
  final double quantityCount;
  final int subtotal;
  final String updatedAt;
}

class QueuedOrder {
  const QueuedOrder({
    required this.id,
    required this.customerLabel,
    required this.items,
  });

  final int id;
  final String customerLabel;
  final List<CartItem> items;
}

class OrderQueueRepository {
  static Future<List<QueuedOrderSummary>> listHeldOrders() async {
    final database = await AppDatabase.instance;
    final rows = await database.rawQuery('''
      SELECT
        orders.id,
        orders.customer_label,
        orders.updated_at,
        COUNT(items.id) AS item_count,
        COALESCE(SUM(items.quantity), 0) AS quantity_count,
        COALESCE(
          SUM(
            ROUND(items.quantity * items.unit_price) + COALESCE((
              SELECT SUM(
                ROUND(items.quantity * add_ons.unit_price * add_ons.quantity)
              )
              FROM pos_order_item_add_ons AS add_ons
              WHERE add_ons.order_item_id = items.id
            ), 0)
          ),
          0
        ) AS subtotal
      FROM pos_orders AS orders
      LEFT JOIN pos_order_items AS items ON items.order_id = orders.id
      WHERE orders.status = 'HELD'
      GROUP BY orders.id
      ORDER BY orders.updated_at DESC, orders.id DESC
    ''');
    return rows
        .map(
          (row) => QueuedOrderSummary(
            id: row['id'] as int,
            customerLabel: row['customer_label'] as String,
            itemCount: (row['item_count'] as num).toInt(),
            quantityCount: (row['quantity_count'] as num).toDouble(),
            subtotal: (row['subtotal'] as num).round(),
            updatedAt: row['updated_at'] as String,
          ),
        )
        .toList(growable: false);
  }

  static Future<QueuedOrder> loadOrder(int orderId) async {
    final database = await AppDatabase.instance;
    final orderRows = await database.query(
      'pos_orders',
      columns: ['id', 'customer_label'],
      where: "id = ? AND status = 'HELD'",
      whereArgs: [orderId],
      limit: 1,
    );
    if (orderRows.isEmpty) {
      throw StateError('Pesanan antrian tidak ditemukan');
    }

    final itemRows = await database.rawQuery(
      '''
      SELECT products.*, items.id AS order_item_id,
             items.quantity, items.unit_price
      FROM pos_order_items AS items
      JOIN products ON products.id = items.product_id
      WHERE items.order_id = ?
      ORDER BY items.id
      ''',
      [orderId],
    );
    final cartItems = <CartItem>[];
    for (final row in itemRows) {
      final addOnRows = await database.query(
        'pos_order_item_add_ons',
        where: 'order_item_id = ?',
        whereArgs: [row['order_item_id']],
        orderBy: 'addon_id',
      );
      cartItems.add(
        CartItem(
          product: Product.fromMap(row),
          quantity: (row['quantity'] as num).toDouble(),
          unitPrice: row['unit_price'] as int,
          addOns: addOnRows
              .map(
                (addOn) => CartAddOn(
                  addOnId: addOn['addon_id'] as int,
                  name: addOn['addon_name'] as String,
                  unitPrice: addOn['unit_price'] as int,
                  quantity: addOn['quantity'] as int,
                ),
              )
              .toList(growable: false),
        ),
      );
    }
    return QueuedOrder(
      id: orderId,
      customerLabel: orderRows.first['customer_label'] as String,
      items: cartItems,
    );
  }

  static Future<int> createHeldOrder({
    required String customerLabel,
    required List<CartItem> items,
    required int userId,
  }) async {
    if (items.isEmpty) throw ArgumentError('Pesanan masih kosong');
    final database = await AppDatabase.instance;
    final now = DateTime.now().toIso8601String();
    return database.transaction((transaction) async {
      final orderId = await transaction.insert('pos_orders', {
        'customer_label': customerLabel.trim(),
        'created_by': userId,
        'created_at': now,
        'updated_at': now,
      });
      final label = customerLabel.trim().isEmpty
          ? 'Pesanan #$orderId'
          : customerLabel.trim();
      await transaction.update(
        'pos_orders',
        {'customer_label': label},
        where: 'id = ?',
        whereArgs: [orderId],
      );
      await _insertItems(transaction, orderId, items);
      return orderId;
    });
  }

  static Future<void> updateHeldOrder({
    required int orderId,
    required String customerLabel,
    required List<CartItem> items,
  }) async {
    final database = await AppDatabase.instance;
    final now = DateTime.now().toIso8601String();
    await database.transaction((transaction) async {
      final updated = await transaction.update(
        'pos_orders',
        {
          'customer_label': customerLabel.trim().isEmpty
              ? 'Pesanan #$orderId'
              : customerLabel.trim(),
          'updated_at': now,
        },
        where: "id = ? AND status = 'HELD'",
        whereArgs: [orderId],
      );
      if (updated != 1) {
        throw StateError('Pesanan antrian sudah tidak tersedia');
      }
      await transaction.delete(
        'pos_order_items',
        where: 'order_id = ?',
        whereArgs: [orderId],
      );
      await _insertItems(transaction, orderId, items);
    });
  }

  static Future<void> deleteHeldOrder(int orderId) async {
    final database = await AppDatabase.instance;
    final deleted = await database.delete(
      'pos_orders',
      where: "id = ? AND status = 'HELD'",
      whereArgs: [orderId],
    );
    if (deleted != 1) throw StateError('Pesanan antrian tidak ditemukan');
  }

  static Future<void> _insertItems(
    DatabaseExecutor transaction,
    int orderId,
    List<CartItem> items,
  ) async {
    for (final item in items) {
      final orderItemId = await transaction.insert('pos_order_items', {
        'order_id': orderId,
        'product_id': item.product.id,
        'quantity': item.quantity,
        'unit_price': item.unitPrice,
      });
      for (final addOn in item.addOns) {
        await transaction.insert('pos_order_item_add_ons', {
          'order_item_id': orderItemId,
          'addon_id': addOn.addOnId,
          'addon_name': addOn.name,
          'unit_price': addOn.unitPrice,
          'quantity': addOn.quantity,
        });
      }
    }
  }
}
