import 'dart:io';

import 'package:path/path.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../../shared/sqlite/database.dart';

class BackupRepository {
  static Future<String> createBackup() async {
    final database = await AppDatabase.instance;
    await database.execute('PRAGMA wal_checkpoint(FULL)');
    final databasesPath = await getDatabasesPath();
    final source = File(join(databasesPath, 'pos_apk.sqlite'));
    if (!await source.exists()) {
      throw StateError('File database utama tidak ditemukan');
    }

    final externalDirectory = await getExternalStorageDirectory();
    final baseDirectory =
        externalDirectory ?? await getApplicationDocumentsDirectory();
    final backupDirectory = Directory(
      join(baseDirectory.path, 'POS-APK-backup'),
    );
    if (!await backupDirectory.exists()) {
      await backupDirectory.create(recursive: true);
    }
    final timestamp = DateTime.now().toIso8601String().replaceAll(':', '-');
    final target = File(
      join(backupDirectory.path, 'pos_apk-$timestamp.sqlite'),
    );
    await source.copy(target.path);
    return target.path;
  }

  static Future<void> restoreBackup(String backupPath) async {
    final backup = File(backupPath);
    if (!await backup.exists()) {
      throw StateError('File backup tidak ditemukan');
    }
    await AppDatabase.closeAndReset();
    final databasesPath = await getDatabasesPath();
    final target = File(join(databasesPath, 'pos_apk.sqlite'));
    await backup.copy(target.path);
  }
}
