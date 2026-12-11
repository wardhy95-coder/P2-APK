import 'package:flutter/foundation.dart';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

import '../constants/app_constants.dart';
import 'migrations.dart';

class AppDatabase {
  AppDatabase._();

  static Database? _database;

  @visibleForTesting
  static void setInstanceForTesting(Database? database) {
    _database = database;
  }

  static Future<Database> get instance async {
    if (_database != null) {
      return _database!;
    }

    final databasePath = await getDatabasesPath();
    final path = join(databasePath, 'pos_apk.sqlite');
    _database = await openDatabase(
      path,
      version: databaseVersion,
      onConfigure: (database) async {
        await database.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: (database, version) async {
        await migrateDatabase(database);
      },
      onUpgrade: (database, oldVersion, newVersion) async {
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
