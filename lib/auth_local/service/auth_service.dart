import 'dart:convert';

import 'package:crypto/crypto.dart';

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
}
