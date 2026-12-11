import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:sqflite/sqflite.dart';

import '../../shared/constants/app_constants.dart';
import '../../shared/sqlite/database.dart';
import '../../shared/widgets/currency_format.dart';
import '../../products_qr/repository/product_repository.dart';
import '../../stock_movements/repository/stock_repository.dart';

class CartAddOn {
  const CartAddOn({
    required this.addOnId,
    required this.name,
    required this.unitPrice,
    required this.quantity,
  });

  final int addOnId;
  final String name;
  final int unitPrice;
  final int quantity;

  int get lineTotal => unitPrice * quantity;
}

class CartItem {
  CartItem({
    required this.product,
    required this.quantity,
    required this.unitPrice,
    this.addOns = const [],
  });

  final Product product;
  final double quantity;
  final int unitPrice;
  final List<CartAddOn> addOns;

  int get addOnTotal => addOns.fold<int>(
    0,
    (total, addOn) => total + (addOn.lineTotal * quantity).round(),
  );

  int get lineTotal => (unitPrice * quantity).round() + addOnTotal;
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

  static Future<String> getOrCreateClientTxId({
    required int userId,
    required List<CartItem> items,
    required int subtotal,
    required int discount,
    required int total,
    required int amountPaid,
    required String paymentMethod,
  }) async {
    final itemFingerprints =
        items.map((item) {
          final addOns = [...item.addOns]
            ..sort((left, right) => left.addOnId.compareTo(right.addOnId));
          return {
            'product_id': item.product.id,
            'quantity': item.quantity,
            'unit_price': item.unitPrice,
            'add_ons': addOns
                .map(
                  (addOn) => {
                    'id': addOn.addOnId,
                    'name': addOn.name,
                    'unit_price': addOn.unitPrice,
                    'quantity': addOn.quantity,
                  },
                )
                .toList(),
          };
        }).toList()..sort((left, right) {
          final productComparison = (left['product_id'] as int).compareTo(
            right['product_id'] as int,
          );
          if (productComparison != 0) return productComparison;
          return jsonEncode(left).compareTo(jsonEncode(right));
        });
    final fingerprint = sha256
        .convert(
          utf8.encode(
            jsonEncode({
              'user_id': userId,
              'items': itemFingerprints,
              'subtotal': subtotal,
              'discount': discount,
              'total': total,
              'amount_paid': amountPaid,
              'payment_method': paymentMethod,
            }),
          ),
        )
        .toString();

    final database = await AppDatabase.instance;
    return database.transaction((transaction) async {
      final pending = await transaction.query(
        'pending_checkout_attempts',
        columns: ['client_tx_id', 'fingerprint'],
        where: 'user_id = ?',
        whereArgs: [userId],
        limit: 1,
      );
      if (pending.isNotEmpty && pending.first['fingerprint'] == fingerprint) {
        return pending.first['client_tx_id'] as String;
      }

      final clientTxId = createClientTxId();
      await transaction.insert('pending_checkout_attempts', {
        'user_id': userId,
        'client_tx_id': clientTxId,
        'fingerprint': fingerprint,
        'created_at': DateTime.now().toIso8601String(),
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      return clientTxId;
    });
  }

  static Future<void> clearPendingClientTxId({
    required int userId,
    required String clientTxId,
  }) async {
    final database = await AppDatabase.instance;
    await database.delete(
      'pending_checkout_attempts',
      where: 'user_id = ? AND client_tx_id = ?',
      whereArgs: [userId, clientTxId],
    );
  }

  static int maximumAllowedDiscount(List<CartItem> items) {
    final subtotal = items.fold<int>(0, (sum, item) => sum + item.lineTotal);
    final minimumSubtotal = items.fold<int>(
      0,
      (sum, item) =>
          sum + (item.product.minimumSellingPrice * item.quantity).round(),
    );
    return (subtotal - minimumSubtotal).clamp(0, subtotal);
  }

  static void validateCheckoutInput({
    required List<CartItem> items,
    required String clientTxId,
    required int subtotal,
    required int discount,
    required int total,
    required int amountPaid,
    required String paymentMethod,
  }) {
    if (items.isEmpty) throw ArgumentError('Keranjang masih kosong');
    if (clientTxId.trim().isEmpty) {
      throw ArgumentError('ID transaksi wajib diisi');
    }
    if (!PaymentMethods.values.contains(paymentMethod)) {
      throw ArgumentError.value(paymentMethod, 'paymentMethod');
    }
    if (items.any(
          (item) =>
              !item.quantity.isFinite ||
              item.quantity <= 0 ||
              item.unitPrice < item.product.minimumSellingPrice ||
              !(item.unitPrice * item.quantity).isFinite ||
              !(item.product.minimumSellingPrice * item.quantity).isFinite,
        ) ||
        items.any(
          (item) =>
              item.addOns.any(
                (addOn) =>
                    addOn.addOnId <= 0 ||
                    addOn.name.trim().isEmpty ||
                    addOn.unitPrice < 0 ||
                    addOn.quantity <= 0 ||
                    !(addOn.unitPrice * addOn.quantity * item.quantity)
                        .isFinite,
              ) ||
              item.addOns.map((addOn) => addOn.addOnId).toSet().length !=
                  item.addOns.length,
        )) {
      throw ArgumentError('Jumlah dan harga barang harus valid');
    }
    final computedSubtotal = items.fold<int>(
      0,
      (sum, item) => sum + item.lineTotal,
    );
    if (subtotal != computedSubtotal || discount < 0) {
      throw ArgumentError('Rincian subtotal atau diskon tidak valid');
    }
    if (discount > maximumAllowedDiscount(items)) {
      throw ArgumentError('Diskon membuat total di bawah harga minimum');
    }
    if (total != subtotal - discount) {
      throw ArgumentError('Total transaksi tidak sesuai subtotal dan diskon');
    }
    if (amountPaid < total) {
      throw ArgumentError('Uang yang dibayar kurang dari total');
    }
  }

  static Future<CheckoutResult> checkout({
    required List<CartItem> items,
    required String clientTxId,
    required int subtotal,
    required int discount,
    required int total,
    required int amountPaid,
    required String paymentMethod,
    required int userId,
    int? heldOrderId,
  }) async {
    validateCheckoutInput(
      items: items,
      clientTxId: clientTxId,
      subtotal: subtotal,
      discount: discount,
      total: total,
      amountPaid: amountPaid,
      paymentMethod: paymentMethod,
    );

    final database = await AppDatabase.instance;
    final now = DateTime.now().toIso8601String();
    final changeAmount = amountPaid - total;

    return database.transaction((transaction) async {
      final users = await transaction.query(
        'users',
        columns: ['id'],
        where: 'id = ? AND active = 1',
        whereArgs: [userId],
        limit: 1,
      );
      if (users.isEmpty) throw StateError('Akun kasir tidak aktif');
      final existingTransactions = await transaction.query(
        'transactions',
        where: 'client_tx_id = ?',
        whereArgs: [clientTxId],
        limit: 1,
      );
      if (existingTransactions.isNotEmpty) {
        final existing = existingTransactions.first;
        final existingItems = await transaction.query(
          'transaction_items',
          where: 'transaction_id = ?',
          whereArgs: [existing['id']],
          orderBy: 'id',
        );
        final sameItems = await _sameItems(transaction, existingItems, items);
        final sameTransaction =
            existing['user_id'] == userId &&
            existing['subtotal'] == subtotal &&
            existing['discount'] == discount &&
            existing['total'] == total &&
            existing['payment_method'] == paymentMethod &&
            existing['amount_paid'] == amountPaid;
        if (!sameItems || !sameTransaction) {
          throw StateError('ID transaksi sudah digunakan untuk data berbeda');
        }
        return CheckoutResult(
          transactionId: existing['id'] as int,
          clientTxId: clientTxId,
          total: existing['total'] as int,
          changeAmount: existing['change_amount'] as int,
        );
      }

      await StockRepository.ensureNoActiveOpname(transaction);
      final shiftRows = await transaction.query(
        'shifts',
        columns: ['id'],
        where: 'user_id = ? AND status = ?',
        whereArgs: [userId, ShiftStatuses.open],
        orderBy: 'id DESC',
        limit: 1,
      );
      if (shiftRows.isEmpty) {
        throw StateError('Buka shift sebelum melakukan transaksi');
      }
      final shiftId = shiftRows.first['id'] as int;

      final requestedQuantities = <int, double>{};
      var minimumSubtotal = 0;
      for (final item in items) {
        final rows = await transaction.query(
          'products',
          columns: ['id', 'name', 'stock_quantity', 'minimum_selling_price'],
          where: 'id = ? AND active = 1',
          whereArgs: [item.product.id],
          limit: 1,
        );
        if (rows.isEmpty) {
          throw StateError('Produk ${item.product.name} tidak aktif');
        }
        final balanceBefore = (rows.first['stock_quantity'] as num).toDouble();
        final minimumSellingPrice = rows.first['minimum_selling_price'] as int;
        if (item.unitPrice < minimumSellingPrice) {
          throw StateError(
            'Harga ${item.product.name} di bawah harga minimum '
            '${formatRupiah(minimumSellingPrice)}',
          );
        }
        requestedQuantities.update(
          item.product.id,
          (quantity) => quantity + item.quantity,
          ifAbsent: () => item.quantity,
        );
        minimumSubtotal += (minimumSellingPrice * item.quantity).round();
        if (!balanceBefore.isFinite) {
          throw StateError('Saldo stok ${item.product.name} tidak valid');
        }
      }
      if (discount > subtotal - minimumSubtotal) {
        throw ArgumentError('Diskon membuat total di bawah harga minimum');
      }
      for (final entry in requestedQuantities.entries) {
        final rows = await transaction.query(
          'products',
          columns: ['stock_quantity', 'name'],
          where: 'id = ? AND active = 1',
          whereArgs: [entry.key],
          limit: 1,
        );
        final balance = (rows.first['stock_quantity'] as num).toDouble();
        if (balance < entry.value) {
          throw StateError('Stok ${rows.first['name']} tidak cukup');
        }
      }

      final id = await transaction.insert('transactions', {
        'client_tx_id': clientTxId,
        'shift_id': shiftId,
        'user_id': userId,
        'subtotal': subtotal,
        'discount': discount,
        'total': total,
        'payment_method': paymentMethod,
        'amount_paid': amountPaid,
        'change_amount': changeAmount,
        'status': TransactionStatuses.completed,
        'created_at': now,
      }, conflictAlgorithm: ConflictAlgorithm.abort);

      for (final item in items) {
        final itemId = await transaction.insert('transaction_items', {
          'transaction_id': id,
          'product_id': item.product.id,
          'quantity': item.quantity,
          'unit_price': item.unitPrice,
          'line_total': item.lineTotal,
        });
        for (final addOn in item.addOns) {
          await transaction.insert('transaction_item_add_ons', {
            'transaction_item_id': itemId,
            'addon_id': addOn.addOnId,
            'addon_name': addOn.name,
            'unit_price': addOn.unitPrice,
            'quantity': addOn.quantity,
          });
        }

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
      return CheckoutResult(
        transactionId: id,
        clientTxId: clientTxId,
        total: total,
        changeAmount: changeAmount,
      );
    });
  }

  static Future<bool> _sameItems(
    DatabaseExecutor database,
    List<Map<String, Object?>> savedItems,
    List<CartItem> requestedItems,
  ) async {
    if (savedItems.length != requestedItems.length) return false;
    for (var index = 0; index < savedItems.length; index++) {
      final saved = savedItems[index];
      final requested = requestedItems[index];
      if (saved['product_id'] != requested.product.id ||
          saved['unit_price'] != requested.unitPrice ||
          (saved['quantity'] as num).toDouble() != requested.quantity ||
          saved['line_total'] != requested.lineTotal) {
        return false;
      }
      final savedAddOns = await database.query(
        'transaction_item_add_ons',
        where: 'transaction_item_id = ?',
        whereArgs: [saved['id']],
        orderBy: 'addon_id',
      );
      final requestedAddOns = [...requested.addOns]
        ..sort((left, right) => left.addOnId.compareTo(right.addOnId));
      if (savedAddOns.length != requestedAddOns.length) return false;
      for (var addOnIndex = 0; addOnIndex < savedAddOns.length; addOnIndex++) {
        final savedAddOn = savedAddOns[addOnIndex];
        final requestedAddOn = requestedAddOns[addOnIndex];
        if (savedAddOn['addon_id'] != requestedAddOn.addOnId ||
            savedAddOn['addon_name'] != requestedAddOn.name ||
            savedAddOn['unit_price'] != requestedAddOn.unitPrice ||
            savedAddOn['quantity'] != requestedAddOn.quantity) {
          return false;
        }
      }
    }
    return true;
  }
}
