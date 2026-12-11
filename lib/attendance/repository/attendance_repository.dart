import '../../shared/sqlite/database.dart';

class AttendanceRepository {
  static Future<void> recordEvent({
    required int userId,
    required String eventType,
  }) async {
    if (!['CHECK_IN', 'CHECK_OUT'].contains(eventType)) {
      throw ArgumentError.value(eventType, 'eventType');
    }
    final database = await AppDatabase.instance;
    await database.insert('attendance', {
      'user_id': userId,
      'event_type': eventType,
      'created_at': DateTime.now().toIso8601String(),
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
      whereArgs: [userId, 'OPEN'],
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
    final database = await AppDatabase.instance;
    final current = await openShift(userId);
    if (current != null) throw StateError('Shift masih terbuka');
    return database.insert('shifts', {
      'user_id': userId,
      'opening_cash': openingCash,
      'status': 'OPEN',
      'opened_at': DateTime.now().toIso8601String(),
    });
  }

  static Future<Map<String, Object?>> closeShift({
    required int userId,
    required int countedCash,
  }) async {
    final database = await AppDatabase.instance;
    return database.transaction((transaction) async {
      final shiftRows = await transaction.query(
        'shifts',
        where: 'user_id = ? AND status = ?',
        whereArgs: [userId, 'OPEN'],
        orderBy: 'id DESC',
        limit: 1,
      );
      if (shiftRows.isEmpty) throw StateError('Belum ada shift terbuka');
      final shift = shiftRows.first;
      final shiftId = shift['id'] as int;
      final openingCash = shift['opening_cash'] as int;
      final openedAt = shift['opened_at'] as String;
      final rows = await transaction.rawQuery(
        '''
        SELECT COALESCE(SUM(total), 0) AS cash_total
        FROM transactions
        WHERE payment_method = 'TUNAI'
          AND user_id = ?
          AND created_at >= ?
        ''',
        [userId, openedAt],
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
          'status': 'SUBMITTED_HANDOVER',
          'closed_at': closedAt,
        },
        where: 'id = ?',
        whereArgs: [shiftId],
      );
      await transaction.insert('handovers', {
        'shift_id': shiftId,
        'submitted_cash': countedCash,
        'status': 'SUBMITTED_HANDOVER',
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
}
