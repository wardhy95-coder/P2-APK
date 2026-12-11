import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:sqflite/sqflite.dart';

import '../../shared/constants/app_constants.dart';
import '../../shared/sqlite/database.dart';

class AuthService {
  static String hashPin(String pin) {
    return sha256.convert(utf8.encode('pos-apk:$pin')).toString();
  }

  static Future<bool> hasUsers() async {
    final database = await AppDatabase.instance;
    final rows = await database.rawQuery('SELECT COUNT(*) AS total FROM users');
    return (rows.first['total'] as int) > 0;
  }

  static Future<void> createOwner({
    required String name,
    required String pin,
  }) async {
    final database = await AppDatabase.instance;
    await database.transaction((transaction) async {
      final existing = await transaction.rawQuery(
        'SELECT COUNT(*) AS total FROM users',
      );
      if ((existing.first['total'] as int) > 0) {
        throw StateError('Owner sudah terdaftar');
      }
      await transaction.insert('users', {
        'name': name.trim(),
        'pin_hash': hashPin(pin),
        'role': UserRoles.owner,
        'active': 1,
        'created_at': DateTime.now().toIso8601String(),
      });
    });
  }

  static Future<Map<String, Object?>?> login({
    required String name,
    required String pin,
  }) async {
    final database = await AppDatabase.instance;
    final rows = await database.query(
      'users',
      where: 'name = ? AND pin_hash = ? AND active = 1',
      whereArgs: [name.trim(), hashPin(pin)],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return Map<String, Object?>.from(rows.first);
  }

  static Future<List<Map<String, Object?>>> listUsers() async {
    final database = await AppDatabase.instance;
    final rows = await database.query(
      'users',
      columns: ['id', 'name', 'role', 'active'],
      orderBy: 'name',
    );
    return rows
        .map((row) => Map<String, Object?>.from(row))
        .toList(growable: false);
  }

  static Future<List<Map<String, Object?>>> workforceOverview({
    required int ownerId,
    required DateTime day,
  }) async {
    final database = await AppDatabase.instance;
    await _requireActiveOwner(database, ownerId);
    final startOfDay = DateTime(day.year, day.month, day.day);
    final startOfNextDay = startOfDay.add(const Duration(days: 1));
    final rows = await database.rawQuery(
      '''
      SELECT
        users.id,
        users.name,
        users.role,
        users.active,
        (
          SELECT attendance.event_type
          FROM attendance
          WHERE attendance.user_id = users.id
            AND attendance.created_at >= ?
            AND attendance.created_at < ?
          ORDER BY attendance.id DESC
          LIMIT 1
        ) AS today_event,
        EXISTS(
          SELECT 1 FROM shifts
          WHERE shifts.user_id = users.id AND shifts.status = 'OPEN'
        ) AS has_open_shift
      FROM users
      WHERE users.role IN (?, ?)
      ORDER BY users.active DESC, users.name COLLATE NOCASE
      ''',
      [
        startOfDay.toIso8601String(),
        startOfNextDay.toIso8601String(),
        UserRoles.admin,
        UserRoles.cashier,
      ],
    );
    return rows
        .map((row) => Map<String, Object?>.from(row))
        .toList(growable: false);
  }

  static Future<void> createUser({
    required String name,
    required String pin,
    required String role,
  }) async {
    if (![UserRoles.owner, UserRoles.admin, UserRoles.cashier].contains(role)) {
      throw ArgumentError.value(role, 'role', 'Role tidak valid');
    }
    final database = await AppDatabase.instance;
    await database.insert('users', {
      'name': name.trim(),
      'pin_hash': hashPin(pin),
      'role': role,
      'active': 1,
      'created_at': DateTime.now().toIso8601String(),
    });
  }

  static Future<void> createWorkforceMember({
    required int ownerId,
    required String name,
    required String pin,
    required String role,
  }) async {
    final trimmedName = name.trim();
    _validateWorkforceDetails(name: trimmedName, pin: pin, role: role);

    final database = await AppDatabase.instance;
    await database.transaction((transaction) async {
      await _requireActiveOwner(transaction, ownerId);
      final duplicates = await transaction.query(
        'users',
        columns: ['id'],
        where: 'name = ? COLLATE NOCASE',
        whereArgs: [trimmedName],
        limit: 1,
      );
      if (duplicates.isNotEmpty) {
        throw StateError('Nama pengguna sudah digunakan');
      }
      await transaction.insert('users', {
        'name': trimmedName,
        'pin_hash': hashPin(pin),
        'role': role,
        'active': 1,
        'created_at': DateTime.now().toIso8601String(),
      });
    });
  }

  static Future<void> updateWorkforceMember({
    required int ownerId,
    required int userId,
    required String role,
    required bool active,
    String? pin,
  }) async {
    if (![UserRoles.admin, UserRoles.cashier].contains(role)) {
      throw ArgumentError.value(role, 'role', 'Role workforce tidak valid');
    }
    if (pin != null && (pin.length < 6 || int.tryParse(pin) == null)) {
      throw ArgumentError.value(pin, 'pin', 'PIN harus berupa minimal 6 digit');
    }

    final database = await AppDatabase.instance;
    await database.transaction((transaction) async {
      await _requireActiveOwner(transaction, ownerId);
      final users = await transaction.query(
        'users',
        where: 'id = ? AND role IN (?, ?)',
        whereArgs: [userId, UserRoles.admin, UserRoles.cashier],
        limit: 1,
      );
      if (users.isEmpty) throw StateError('Akun workforce tidak ditemukan');

      final values = <String, Object?>{'role': role, 'active': active ? 1 : 0};
      if (pin != null) values['pin_hash'] = hashPin(pin);
      await transaction.update(
        'users',
        values,
        where: 'id = ?',
        whereArgs: [userId],
      );
    });
  }

  static Future<void> _requireActiveOwner(
    DatabaseExecutor database,
    int ownerId,
  ) async {
    final owners = await database.query(
      'users',
      columns: ['id'],
      where: 'id = ? AND role = ? AND active = 1',
      whereArgs: [ownerId, UserRoles.owner],
      limit: 1,
    );
    if (owners.isEmpty) {
      throw StateError('Akses hanya tersedia untuk Owner aktif');
    }
  }

  static void _validateWorkforceDetails({
    required String name,
    required String pin,
    required String role,
  }) {
    if (name.isEmpty) throw ArgumentError('Nama pengguna wajib diisi');
    if (pin.length < 6 || int.tryParse(pin) == null) {
      throw ArgumentError('PIN harus berupa minimal 6 digit');
    }
    if (![UserRoles.admin, UserRoles.cashier].contains(role)) {
      throw ArgumentError.value(role, 'role', 'Role workforce tidak valid');
    }
  }
}
