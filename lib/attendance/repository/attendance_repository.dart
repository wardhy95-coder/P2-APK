import 'package:sqflite/sqflite.dart';

import '../../shared/constants/app_constants.dart';
import '../../shared/sqlite/database.dart';

class AttendanceRepository {
  static Future<void> recordEvent({
    required int userId,
    required String eventType,
  }) async {
    if (![
      AttendanceEventTypes.checkIn,
      AttendanceEventTypes.checkOut,
    ].contains(eventType)) {
      throw ArgumentError.value(eventType, 'eventType');
    }
    final database = await AppDatabase.instance;
    await database.transaction((transaction) async {
      await _requireActiveUser(transaction, userId);
      final now = DateTime.now();
      final startOfDay = DateTime(now.year, now.month, now.day);
      final rows = await transaction.query(
        'attendance',
        columns: ['event_type'],
        where: 'user_id = ? AND created_at >= ?',
        whereArgs: [userId, startOfDay.toIso8601String()],
        orderBy: 'id DESC',
        limit: 1,
      );
      final lastEvent = rows.isEmpty ? null : rows.first['event_type'];
      if (eventType == AttendanceEventTypes.checkIn &&
          lastEvent == AttendanceEventTypes.checkIn) {
        throw StateError('Anda sudah absen masuk hari ini');
      }
      if (eventType == AttendanceEventTypes.checkOut &&
          lastEvent != AttendanceEventTypes.checkIn) {
        throw StateError('Absen masuk harus dilakukan sebelum absen pulang');
      }
      await transaction.insert('attendance', {
        'user_id': userId,
        'event_type': eventType,
        'created_at': now.toIso8601String(),
      });
    });
  }

  static Future<List<Map<String, Object?>>> history(int userId) async {
    final database = await AppDatabase.instance;
    final rows = await database.query(
      'attendance',
      where: 'user_id = ?',
      whereArgs: [userId],
      orderBy: 'id DESC',
      limit: 100,
    );
    return rows
        .map((row) => Map<String, Object?>.from(row))
        .toList(growable: false);
  }

  static Future<Map<String, Object?>?> openShift(int userId) async {
    final database = await AppDatabase.instance;
    final rows = await database.query(
      'shifts',
      where: 'user_id = ? AND status = ?',
      whereArgs: [userId, ShiftStatuses.open],
      orderBy: 'id DESC',
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return Map<String, Object?>.from(rows.first);
  }

  static Future<int> openShiftSession({
    required int userId,
    required int openingCash,
  }) async {
    if (openingCash < 0) {
      throw ArgumentError.value(openingCash, 'openingCash');
    }
    final database = await AppDatabase.instance;
    return database.transaction((transaction) async {
      await _requireActiveUser(transaction, userId);
      final current = await transaction.query(
        'shifts',
        columns: ['id'],
        where: 'user_id = ? AND status = ?',
        whereArgs: [userId, ShiftStatuses.open],
        limit: 1,
      );
      if (current.isNotEmpty) throw StateError('Shift masih terbuka');
      return transaction.insert('shifts', {
        'user_id': userId,
        'opening_cash': openingCash,
        'status': ShiftStatuses.open,
        'opened_at': DateTime.now().toIso8601String(),
      });
    });
  }

  static Future<Map<String, Object?>> closeShift({
    required int userId,
    required int countedCash,
  }) async {
    if (countedCash < 0) {
      throw ArgumentError.value(countedCash, 'countedCash');
    }
    final database = await AppDatabase.instance;
    return database.transaction((transaction) async {
      await _requireActiveUser(transaction, userId);
      final shiftRows = await transaction.query(
        'shifts',
        where: 'user_id = ? AND status = ?',
        whereArgs: [userId, ShiftStatuses.open],
        orderBy: 'id DESC',
        limit: 1,
      );
      if (shiftRows.isEmpty) throw StateError('Belum ada shift terbuka');
      final shift = shiftRows.first;
      final shiftId = shift['id'] as int;
      final openingCash = shift['opening_cash'] as int;
      final rows = await transaction.rawQuery(
        '''
        SELECT COALESCE(SUM(total), 0) AS cash_total
        FROM transactions
        WHERE payment_method = ?
          AND shift_id = ?
          AND status = ?
        ''',
        [PaymentMethods.cash, shiftId, TransactionStatuses.completed],
      );
      final cashSales = (rows.first['cash_total'] as num).toInt();
      final expectedCash = openingCash + cashSales;
      final variance = countedCash - expectedCash;
      final closedAt = DateTime.now().toIso8601String();
      await transaction.update(
        'shifts',
        {
          'counted_cash': countedCash,
          'expected_cash': expectedCash,
          'cash_variance': variance,
          'status': ShiftStatuses.submittedHandover,
          'closed_at': closedAt,
        },
        where: 'id = ?',
        whereArgs: [shiftId],
      );
      await transaction.insert('handovers', {
        'shift_id': shiftId,
        'submitted_cash': countedCash,
        'status': ShiftStatuses.submittedHandover,
        'submitted_at': closedAt,
      });
      return {
        'shift_id': shiftId,
        'expected_cash': expectedCash,
        'counted_cash': countedCash,
        'cash_variance': variance,
      };
    });
  }

  static Future<List<Map<String, Object?>>> pendingHandovers({
    required int actorId,
  }) async {
    final database = await AppDatabase.instance;
    await _requireHandoverReceiver(database, actorId);
    final rows = await database.rawQuery(
      '''
      SELECT handovers.id, handovers.shift_id, handovers.submitted_cash,
             handovers.submitted_at, handovers.reconciliation_note,
             shifts.expected_cash, shifts.cash_variance,
             users.name AS cashier_name
      FROM handovers
      JOIN shifts ON shifts.id = handovers.shift_id
      JOIN users ON users.id = shifts.user_id
      WHERE handovers.status = ?
      ORDER BY handovers.submitted_at, handovers.id
      ''',
      [ShiftStatuses.submittedHandover],
    );
    return rows
        .map((row) => Map<String, Object?>.from(row))
        .toList(growable: false);
  }

  static Future<void> receiveHandover({
    required int actorId,
    required int handoverId,
    required int receivedCash,
    required String reconciliationNote,
  }) async {
    if (receivedCash < 0) {
      throw ArgumentError.value(receivedCash, 'receivedCash');
    }
    final database = await AppDatabase.instance;
    await database.transaction((transaction) async {
      await _requireHandoverReceiver(transaction, actorId);
      final rows = await transaction.rawQuery(
        '''
        SELECT handovers.shift_id, handovers.submitted_cash,
               shifts.expected_cash
        FROM handovers
        JOIN shifts ON shifts.id = handovers.shift_id
        WHERE handovers.id = ? AND handovers.status = ?
          AND shifts.status = ?
        LIMIT 1
        ''',
        [
          handoverId,
          ShiftStatuses.submittedHandover,
          ShiftStatuses.submittedHandover,
        ],
      );
      if (rows.isEmpty) {
        throw StateError('Setoran tidak ditemukan atau sudah diterima');
      }
      final shiftId = rows.first['shift_id'] as int;
      final submittedCash = (rows.first['submitted_cash'] as num).toInt();
      final expectedCash = (rows.first['expected_cash'] as num).toInt();
      final note = reconciliationNote.trim();
      if ((receivedCash != expectedCash || submittedCash != expectedCash) &&
          note.isEmpty) {
        throw ArgumentError(
          'Alasan wajib diisi jika setoran berbeda dari kas seharusnya',
        );
      }
      final receivedAt = DateTime.now().toIso8601String();
      final updatedHandover = await transaction.update(
        'handovers',
        {
          'received_cash': receivedCash,
          'received_at': receivedAt,
          'admin_id': actorId,
          'status': ShiftStatuses.receivedByAdmin,
          'reconciliation_note': note.isEmpty ? null : note,
        },
        where: 'id = ? AND status = ?',
        whereArgs: [handoverId, ShiftStatuses.submittedHandover],
      );
      final updatedShift = await transaction.update(
        'shifts',
        {'status': ShiftStatuses.receivedByAdmin},
        where: 'id = ? AND status = ?',
        whereArgs: [shiftId, ShiftStatuses.submittedHandover],
      );
      if (updatedHandover != 1 || updatedShift != 1) {
        throw StateError('Setoran berubah saat sedang dikonfirmasi');
      }
    });
  }

  static Future<void> _requireActiveUser(
    DatabaseExecutor database,
    int userId,
  ) async {
    final users = await database.query(
      'users',
      columns: ['id'],
      where: 'id = ? AND active = 1',
      whereArgs: [userId],
      limit: 1,
    );
    if (users.isEmpty) {
      throw StateError('Akun tidak aktif atau tidak ditemukan');
    }
  }

  static Future<void> _requireHandoverReceiver(
    DatabaseExecutor database,
    int actorId,
  ) async {
    final users = await database.query(
      'users',
      columns: ['id'],
      where: 'id = ? AND active = 1 AND role IN (?, ?)',
      whereArgs: [actorId, UserRoles.owner, UserRoles.admin],
      limit: 1,
    );
    if (users.isEmpty) {
      throw StateError('Penerimaan setoran hanya untuk Owner/Admin aktif');
    }
  }
}
