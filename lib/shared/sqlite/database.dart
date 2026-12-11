import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

import 'migrations.dart';

class AppDatabase {
  AppDatabase._();

  static Database? _database;

  static Future<Database> get instance async {
    if (_database != null) {
      return _database!;
    }

    final databasePath = await getDatabasesPath();
    final path = join(databasePath, 'pos_apk.sqlite');
    _database = await openDatabase(
      path,
      version: 1,
      onConfigure: (database) async {
        await database.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: (database, version) async {
        await migrateDatabase(database);
      },
      onOpen: (database) async {
        await migrateDatabase(database);
      },
    );
    return _database!;
  }

  static Future<void> closeAndReset() async {
    await _database?.close();
    _database = null;
  }
}
