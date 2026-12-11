import '../../shared/constants/app_constants.dart';
import '../../shared/sqlite/database.dart';

class ReportRepository {
  static Future<Map<String, Object?>> salesSummary() async {
    final database = await AppDatabase.instance;
    final rows = await database.rawQuery(
      '''
      SELECT COALESCE(SUM(total), 0) AS sales_total,
             COUNT(*) AS transaction_count
      FROM transactions
      WHERE status = ?
      ''',
      [TransactionStatuses.completed],
    );
    final row = rows.first;
    return {
      'sales_total': (row['sales_total'] as num).toInt(),
      'transaction_count': (row['transaction_count'] as num).toInt(),
    };
  }

  static Future<Map<String, Object?>> stockSummary() async {
    final database = await AppDatabase.instance;
    final rows = await database.rawQuery('''
      SELECT COUNT(*) AS product_count,
             COALESCE(SUM(stock_quantity), 0) AS stock_total,
             SUM(CASE WHEN stock_quantity <= minimum_stock THEN 1 ELSE 0 END)
               AS low_stock_count
      FROM products
      WHERE active = 1
      ''');
    final row = rows.first;
    return {
      'product_count': (row['product_count'] as num).toInt(),
      'stock_total': (row['stock_total'] as num).toDouble(),
      'low_stock_count': (row['low_stock_count'] as num).toInt(),
    };
  }

  static Future<List<Map<String, Object?>>> recentTransactions() async {
    final database = await AppDatabase.instance;
    final rows = await database.query(
      'transactions',
      orderBy: 'id DESC',
      limit: 100,
    );
    return rows
        .map((row) => Map<String, Object?>.from(row))
        .toList(growable: false);
  }
}
