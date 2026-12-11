import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;
import 'package:pos_apk/attendance/repository/attendance_repository.dart';
import 'package:pos_apk/pos_checkout/repository/checkout_repository.dart';
import 'package:pos_apk/products_qr/repository/product_repository.dart';
import 'package:pos_apk/shared/constants/app_constants.dart';
import 'package:pos_apk/shared/sqlite/database.dart';
import 'package:pos_apk/shared/sqlite/migrations.dart';
import 'package:pos_apk/shared/store/store_profile_repository.dart';
import 'package:pos_apk/stock_movements/repository/stock_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Database database;
  late int productId;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    database = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: databaseVersion,
        onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
        onCreate: (db, _) => migrateDatabase(db),
      ),
    );
    AppDatabase.setInstanceForTesting(database);
    await _insertUser(database, id: 1, role: UserRoles.owner);
    await _insertUser(database, id: 2, role: UserRoles.admin);
    await _insertUser(database, id: 3, role: UserRoles.cashier);
    productId = await database.insert('products', {
      'sku': 'SKU-1',
      'internal_qr_code': 'QR-1',
      'name': 'Produk',
      'base_price': 50,
      'selling_price': 100,
      'minimum_selling_price': 80,
      'unit': 'pcs',
      'stock_quantity': 10.0,
      'minimum_stock': 0.0,
      'created_at': '2026-01-01T00:00:00.000',
      'updated_at': '2026-01-01T00:00:00.000',
    });
  });

  tearDown(() async {
    AppDatabase.setInstanceForTesting(null);
    await database.close();
  });

  test(
    'opname locks checkout and other stock changes until finalized',
    () async {
      await database.insert('shifts', {
        'user_id': 3,
        'opening_cash': 0,
        'status': ShiftStatuses.open,
        'opened_at': DateTime.now().toIso8601String(),
      });
      final sessionId = await StockRepository.createOpnameSession(
        mode: 'FULL',
        openedBy: 2,
      );

      await expectLater(
        StockRepository.adjustStock(
          productId: productId,
          quantityDelta: 1,
          movementType: StockMovementTypes.stockIn,
          userId: 2,
          note: 'Mutasi saat opname',
        ),
        throwsStateError,
      );
      final product = Product.fromMap(
        (await database.query(
          'products',
          where: 'id = ?',
          whereArgs: [productId],
        )).single,
      );
      final items = [CartItem(product: product, quantity: 1, unitPrice: 100)];
      final clientTxId = await CheckoutRepository.getOrCreateClientTxId(
        userId: 3,
        items: items,
        subtotal: 100,
        discount: 0,
        total: 100,
        amountPaid: 100,
        paymentMethod: PaymentMethods.cash,
      );
      await expectLater(
        CheckoutRepository.checkout(
          items: items,
          clientTxId: clientTxId,
          subtotal: 100,
          discount: 0,
          total: 100,
          amountPaid: 100,
          paymentMethod: PaymentMethods.cash,
          userId: 3,
        ),
        throwsStateError,
      );
      await expectLater(
        StockRepository.createOpnameSession(mode: 'FULL', openedBy: 2),
        throwsStateError,
      );

      final opnameItems = await StockRepository.listOpnameItems(
        sessionId,
        actorId: 2,
      );
      await StockRepository.countOpnameItem(
        itemId: opnameItems.single['id'] as int,
        countedQty: 8,
        actorId: 2,
      );
      expect(
        await StockRepository.finalizeOpname(
          sessionId: sessionId,
          finalizerId: 2,
        ),
        isTrue,
      );
      await StockRepository.approveOpnameVariance(
        itemId: opnameItems.single['id'] as int,
        ownerId: 1,
      );
      expect(
        await StockRepository.finalizeOpname(
          sessionId: sessionId,
          finalizerId: 2,
        ),
        isFalse,
      );
      final stock = await database.query(
        'products',
        columns: ['stock_quantity'],
        where: 'id = ?',
        whereArgs: [productId],
      );
      expect(stock.single['stock_quantity'], 8);
    },
  );

  test(
    'checkout retry ID survives a committed request and is fingerprinted',
    () async {
      await database.insert('shifts', {
        'user_id': 3,
        'opening_cash': 0,
        'status': ShiftStatuses.open,
        'opened_at': DateTime.now().toIso8601String(),
      });
      final product = Product.fromMap(
        (await database.query(
          'products',
          where: 'id = ?',
          whereArgs: [productId],
        )).single,
      );
      final items = [CartItem(product: product, quantity: 2, unitPrice: 100)];
      Future<String> attemptId({int paid = 200}) =>
          CheckoutRepository.getOrCreateClientTxId(
            userId: 3,
            items: items,
            subtotal: 200,
            discount: 0,
            total: 200,
            amountPaid: paid,
            paymentMethod: PaymentMethods.cash,
          );

      final clientTxId = await attemptId();
      final result = await CheckoutRepository.checkout(
        items: items,
        clientTxId: clientTxId,
        subtotal: 200,
        discount: 0,
        total: 200,
        amountPaid: 200,
        paymentMethod: PaymentMethods.cash,
        userId: 3,
      );
      expect(await attemptId(), clientTxId);
      final retry = await CheckoutRepository.checkout(
        items: items,
        clientTxId: await attemptId(),
        subtotal: 200,
        discount: 0,
        total: 200,
        amountPaid: 200,
        paymentMethod: PaymentMethods.cash,
        userId: 3,
      );
      expect(retry.transactionId, result.transactionId);
      expect(await database.query('transactions'), hasLength(1));
      final stock = await database.query(
        'products',
        columns: ['stock_quantity'],
        where: 'id = ?',
        whereArgs: [productId],
      );
      expect(stock.single['stock_quantity'], 8);

      expect(await attemptId(paid: 250), isNot(clientTxId));
    },
  );

  test(
    'checkout retry identity survives a database close and reopen',
    () async {
      final temporaryDirectory = await Directory.systemTemp.createTemp(
        'pos-checkout-retry-',
      );
      final databasePath = path.join(temporaryDirectory.path, 'retry.sqlite');
      late Database persistentDatabase;
      try {
        persistentDatabase = await _openTestDatabase(databasePath);
        AppDatabase.setInstanceForTesting(persistentDatabase);
        await _insertUser(persistentDatabase, id: 3, role: UserRoles.cashier);
        final persistentProductId = await persistentDatabase.insert(
          'products',
          {
            'sku': 'RETRY-SKU',
            'internal_qr_code': 'RETRY-QR',
            'name': 'Produk Retry',
            'base_price': 50,
            'selling_price': 100,
            'minimum_selling_price': 80,
            'unit': 'pcs',
            'stock_quantity': 10.0,
            'minimum_stock': 0.0,
            'created_at': DateTime.now().toIso8601String(),
            'updated_at': DateTime.now().toIso8601String(),
          },
        );
        await persistentDatabase.insert('shifts', {
          'user_id': 3,
          'opening_cash': 0,
          'status': ShiftStatuses.open,
          'opened_at': DateTime.now().toIso8601String(),
        });
        final product = Product.fromMap(
          (await persistentDatabase.query(
            'products',
            where: 'id = ?',
            whereArgs: [persistentProductId],
          )).single,
        );
        final items = [CartItem(product: product, quantity: 1, unitPrice: 100)];
        final clientTxId = await CheckoutRepository.getOrCreateClientTxId(
          userId: 3,
          items: items,
          subtotal: 100,
          discount: 0,
          total: 100,
          amountPaid: 100,
          paymentMethod: PaymentMethods.cash,
        );
        final original = await CheckoutRepository.checkout(
          items: items,
          clientTxId: clientTxId,
          subtotal: 100,
          discount: 0,
          total: 100,
          amountPaid: 100,
          paymentMethod: PaymentMethods.cash,
          userId: 3,
        );

        await persistentDatabase.close();
        persistentDatabase = await databaseFactoryFfi.openDatabase(
          databasePath,
        );
        AppDatabase.setInstanceForTesting(persistentDatabase);

        final retryClientTxId = await CheckoutRepository.getOrCreateClientTxId(
          userId: 3,
          items: items,
          subtotal: 100,
          discount: 0,
          total: 100,
          amountPaid: 100,
          paymentMethod: PaymentMethods.cash,
        );
        expect(retryClientTxId, clientTxId);
        final retry = await CheckoutRepository.checkout(
          items: items,
          clientTxId: retryClientTxId,
          subtotal: 100,
          discount: 0,
          total: 100,
          amountPaid: 100,
          paymentMethod: PaymentMethods.cash,
          userId: 3,
        );
        expect(retry.transactionId, original.transactionId);
        expect(await persistentDatabase.query('transactions'), hasLength(1));
      } finally {
        AppDatabase.setInstanceForTesting(database);
        await persistentDatabase.close();
        await temporaryDirectory.delete(recursive: true);
      }
    },
  );

  test('store profile save is restricted to active Owner and Admin', () async {
    await expectLater(
      StoreProfileRepository.save(
        actorId: 3,
        name: 'Kasir mengubah toko',
        address: '',
      ),
      throwsStateError,
    );
    await StoreProfileRepository.save(
      actorId: 2,
      name: 'Toko Baru',
      address: 'Alamat',
    );
    expect((await StoreProfileRepository.get()).name, 'Toko Baru');
    final audit = await database.query(
      'audit_log',
      where: 'action = ?',
      whereArgs: ['STORE_PROFILE_UPDATE'],
    );
    expect(audit, hasLength(1));
    expect(audit.single['user_id'], 2);
  });

  test(
    'handover requires and stores reconciliation notes for variances',
    () async {
      await AttendanceRepository.openShiftSession(
        userId: 3,
        openingCash: 50000,
      );
      final closed = await AttendanceRepository.closeShift(
        userId: 3,
        countedCash: 49000,
      );
      final handover = (await AttendanceRepository.pendingHandovers(actorId: 2))
          .single;

      await expectLater(
        AttendanceRepository.receiveHandover(
          actorId: 2,
          handoverId: handover['id'] as int,
          receivedCash: 49000,
          reconciliationNote: '',
        ),
        throwsArgumentError,
      );
      await AttendanceRepository.receiveHandover(
        actorId: 2,
        handoverId: handover['id'] as int,
        receivedCash: 48000,
        reconciliationNote: 'Selisih dihitung bersama kasir',
      );

      final received = (await database.query('handovers')).single;
      expect(received['received_cash'], 48000);
      expect(received['reconciliation_note'], 'Selisih dihitung bersama kasir');
      expect(closed['cash_variance'], -1000);
      expect(handover['expected_cash'], 50000);
    },
  );
}

Future<void> _insertUser(
  Database database, {
  required int id,
  required String role,
}) async {
  await database.insert('users', {
    'id': id,
    'name': 'User $id',
    'pin_hash': 'hash',
    'role': role,
    'active': 1,
    'created_at': DateTime.now().toIso8601String(),
  });
}

Future<Database> _openTestDatabase(String databasePath) =>
    databaseFactoryFfi.openDatabase(
      databasePath,
      options: OpenDatabaseOptions(
        version: databaseVersion,
        onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
        onCreate: (db, _) => migrateDatabase(db),
      ),
    );
