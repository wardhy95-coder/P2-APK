import 'dart:math';

import 'package:sqflite/sqflite.dart';

import '../../shared/constants/app_constants.dart';
import '../../shared/sqlite/database.dart';
import '../../products_qr/repository/product_repository.dart';

class CartItem {
  CartItem({
    required this.product,
    required this.quantity,
    required this.unitPrice,
  });

  final Product product;
  final double quantity;
  final int unitPrice;

  int get lineTotal => (unitPrice * quantity).round();
}

class CheckoutResult {
  CheckoutResult({
    required this.transactionId,
    required this.clientTxId,
    required this.total,
    required this.changeAmount,
  });

  final int transactionId;
  final String clientTxId;
  final int total;
  final int changeAmount;
}

class CheckoutRepository {
  static String createClientTxId() {
    final timestamp = DateTime.now().microsecondsSinceEpoch;
    final random = Random.secure().nextInt(1000000).toString().padLeft(6, '0');
    return 'TX-$timestamp-$random';
  }

  static Future<CheckoutResult> checkout({
    required List<CartItem> items,
    required int subtotal,
    required int discount,
    required int total,
    required int amountPaid,
    required String paymentMethod,
    required int userId,
    int? heldOrderId,
  }) async {
    if (items.isEmpty) {
      throw ArgumentError('Keranjang masih kosong');
    }
    if (amountPaid < total) {
      throw ArgumentError('Uang yang dibayar kurang dari total');
    }

    final database = await AppDatabase.instance;
    final clientTxId = createClientTxId();
    final now = DateTime.now().toIso8601String();
    final changeAmount = amountPaid - total;

    final transactionId = await database.transaction((transaction) async {
      for (final item in items) {
        final rows = await transaction.query(
          'products',
          where: 'id = ? AND active = 1',
          whereArgs: [item.product.id],
          limit: 1,
        );
        if (rows.isEmpty) {
          throw StateError('Produk ${item.product.name} tidak aktif');
        }
        final balanceBefore = (rows.first['stock_quantity'] as num).toDouble();
        if (balanceBefore < item.quantity) {
          throw StateError('Stok ${item.product.name} tidak cukup');
        }
      }

      final id = await transaction.insert('transactions', {
        'client_tx_id': clientTxId,
        'user_id': userId,
        'subtotal': subtotal,
        'discount': discount,
        'total': total,
        'payment_method': paymentMethod,
        'amount_paid': amountPaid,
        'change_amount': changeAmount,
        'status': 'COMPLETED',
        'created_at': now,
      }, conflictAlgorithm: ConflictAlgorithm.abort);

      for (final item in items) {
        await transaction.insert('transaction_items', {
          'transaction_id': id,
          'product_id': item.product.id,
          'quantity': item.quantity,
          'unit_price': item.unitPrice,
          'line_total': item.lineTotal,
        });

        final rows = await transaction.query(
          'products',
          columns: ['stock_quantity'],
          where: 'id = ?',
          whereArgs: [item.product.id],
          limit: 1,
        );
        final balanceBefore = (rows.first['stock_quantity'] as num).toDouble();
        final balanceAfter = balanceBefore - item.quantity;
        await transaction.update(
          'products',
          {'stock_quantity': balanceAfter, 'updated_at': now},
          where: 'id = ?',
          whereArgs: [item.product.id],
        );
        await transaction.insert('stock_movements', {
          'product_id': item.product.id,
          'movement_type': StockMovementTypes.sale,
          'quantity_delta': -item.quantity,
          'balance_before': balanceBefore,
          'balance_after': balanceAfter,
          'reference_id': clientTxId,
          'note': 'Penjualan POS',
          'user_id': userId,
          'created_at': now,
        });
      }
      if (heldOrderId != null) {
        final deleted = await transaction.delete(
          'pos_orders',
          where: "id = ? AND status = 'HELD'",
          whereArgs: [heldOrderId],
        );
        if (deleted != 1) {
          throw StateError('Pesanan antrian sudah tidak tersedia');
        }
      }
      return id;
    });

    return CheckoutResult(
      transactionId: transactionId,
      clientTxId: clientTxId,
      total: total,
      changeAmount: changeAmount,
    );
  }
}
