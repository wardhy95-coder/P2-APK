import 'dart:io';

import 'package:path/path.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../../shared/constants/app_constants.dart';
import '../../shared/sqlite/database.dart';
import '../../shared/sqlite/migrations.dart';

class BackupRepository {
  static Future<String> createBackup({required int actorId}) async {
    final database = await AppDatabase.instance;
    await _requireBackupManager(database, actorId);
    final checkpoint = await database.rawQuery('PRAGMA wal_checkpoint(FULL)');
    if (checkpoint.isNotEmpty &&
        (checkpoint.first['busy'] as num?)?.toInt() != 0) {
      throw StateError('Database sedang digunakan; backup belum dapat dibuat');
    }
    final source = File(join(await getDatabasesPath(), 'pos_apk.sqlite'));
    if (!await source.exists()) {
      throw StateError('File database utama tidak ditemukan');
    }

    final backupDirectory = await _backupDirectory();
    if (!await backupDirectory.exists()) {
      await backupDirectory.create(recursive: true);
    }
    final timestamp = DateTime.now().toIso8601String().replaceAll(':', '-');
    final target = File(
      join(backupDirectory.path, 'pos_apk-$timestamp.sqlite'),
    );
    final temporary = File('${target.path}.tmp');
    try {
      await database.transaction((transaction) async {
        await transaction.rawQuery('PRAGMA user_version');
        await source.copy(temporary.path);
      });
      await temporary.rename(target.path);
    } finally {
      if (await temporary.exists()) await temporary.delete();
    }
    return target.path;
  }

  static Future<List<File>> listBackups({required int actorId}) async {
    final database = await AppDatabase.instance;
    await _requireBackupManager(database, actorId);
    final directory = await _backupDirectory();
    if (!await directory.exists()) return const [];
    final files = await directory
        .list()
        .where((entity) => entity is File && entity.path.endsWith('.sqlite'))
        .cast<File>()
        .toList();
    files.sort((left, right) => right.path.compareTo(left.path));
    return files;
  }

  static Future<void> restoreBackup({
    required int actorId,
    required String backupPath,
  }) async {
    final database = await AppDatabase.instance;
    await _requireBackupManager(database, actorId);
    final backup = File(backupPath);
    if (!await backup.exists()) {
      throw StateError('File backup tidak ditemukan');
    }
    final databasesPath = await getDatabasesPath();
    final target = File(join(databasesPath, 'pos_apk.sqlite'));
    if (backup.absolute.path == target.absolute.path) {
      throw ArgumentError('Pilih file backup, bukan database aktif');
    }
    final temporary = File('${target.path}.restore.tmp');
    if (await temporary.exists()) await temporary.delete();
    await backup.copy(temporary.path);

    try {
      final validationDatabase = await openDatabase(
        temporary.path,
        singleInstance: false,
        onConfigure: (db) async {
          await db.execute('PRAGMA foreign_keys = ON');
        },
      );
      try {
        await migrateDatabase(validationDatabase);
        final integrity = await validationDatabase.rawQuery(
          'PRAGMA integrity_check',
        );
        if (integrity.isEmpty || integrity.first.values.first != 'ok') {
          throw StateError(
            'Backup gagal melewati pemeriksaan integritas SQLite',
          );
        }
        final foreignKeyErrors = await validationDatabase.rawQuery(
          'PRAGMA foreign_key_check',
        );
        if (foreignKeyErrors.isNotEmpty) {
          throw StateError(
            'Backup memiliki relasi foreign key yang tidak valid',
          );
        }
      } finally {
        await validationDatabase.close();
      }
    } catch (error) {
      if (await temporary.exists()) await temporary.delete();
      rethrow;
    }

    await AppDatabase.closeAndReset();
    for (final suffix in ['-wal', '-shm']) {
      final sidecar = File('${target.path}$suffix');
      if (await sidecar.exists()) await sidecar.delete();
    }
    final previous = File('${target.path}.before-restore');
    if (await previous.exists()) await previous.delete();
    final hadPrevious = await target.exists();
    if (hadPrevious) await target.rename(previous.path);
    try {
      await temporary.rename(target.path);
      await AppDatabase.instance;
    } catch (error) {
      await AppDatabase.closeAndReset();
      if (await target.exists()) await target.delete();
      if (hadPrevious && await previous.exists()) {
        await previous.rename(target.path);
      }
      rethrow;
    } finally {
      if (await temporary.exists()) await temporary.delete();
    }
    if (hadPrevious) await previous.delete();
  }

  static Future<Directory> _backupDirectory() async {
    final externalDirectory = await getExternalStorageDirectory();
    final baseDirectory =
        externalDirectory ?? await getApplicationDocumentsDirectory();
    return Directory(join(baseDirectory.path, 'POS-APK-backup'));
  }

  static Future<void> _requireBackupManager(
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
      throw StateError('Backup hanya tersedia untuk Owner/Admin aktif');
    }
  }
}
