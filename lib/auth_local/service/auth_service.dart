import 'dart:convert';
import 'dart:isolate';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:sqflite/sqflite.dart';

import '../../shared/constants/app_constants.dart';
import '../../shared/sqlite/database.dart';

class AuthService {
  static const _pinIterations = 120000;

  static Future<String> hashPin(String pin) {
    return Isolate.run(() => _hashPin(pin));
  }

  static String _hashPin(String pin) {
    final salt = List<int>.generate(16, (_) => Random.secure().nextInt(256));
    final derived = _pbkdf2(pin, salt, _pinIterations);
    return 'pbkdf2-sha256:$_pinIterations:'
        '${base64UrlEncode(salt)}:${base64UrlEncode(derived)}';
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
    _validateNameAndPin(name, pin);
    final pinHash = await hashPin(pin);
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
        'pin_hash': pinHash,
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
      where: 'name = ? AND active = 1',
      whereArgs: [name.trim()],
      columns: ['id', 'name', 'pin_hash', 'role', 'active'],
      orderBy: 'id',
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final row = rows.first;
    final savedHash = row['pin_hash'] as String;
    final verified = await Isolate.run(() => _verifyPin(pin, savedHash));
    if (!verified) return null;
    if (!savedHash.startsWith('pbkdf2-sha256:')) {
      await database.update(
        'users',
        {'pin_hash': await hashPin(pin)},
        where: 'id = ? AND pin_hash = ?',
        whereArgs: [row['id'], savedHash],
      );
    }
    return {
      'id': row['id'],
      'name': row['name'],
      'role': row['role'],
      'active': row['active'],
    };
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
    required int ownerId,
    required String name,
    required String pin,
    required String role,
  }) async {
    _validateNameAndPin(name, pin);
    if (![UserRoles.admin, UserRoles.cashier].contains(role)) {
      throw ArgumentError.value(role, 'role', 'Role tidak valid');
    }
    final pinHash = await hashPin(pin);
    final database = await AppDatabase.instance;
    await database.transaction((transaction) async {
      await _requireActiveOwner(transaction, ownerId);
      await _assertUniqueUserName(transaction, name);
      await transaction.insert('users', {
        'name': name.trim(),
        'pin_hash': pinHash,
        'role': role,
        'active': 1,
        'created_at': DateTime.now().toIso8601String(),
      });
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
    final pinHash = await hashPin(pin);

    final database = await AppDatabase.instance;
    await database.transaction((transaction) async {
      await _requireActiveOwner(transaction, ownerId);
      await _assertUniqueUserName(transaction, trimmedName);
      await transaction.insert('users', {
        'name': trimmedName,
        'pin_hash': pinHash,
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
    if (pin != null && !_isValidPin(pin)) {
      throw ArgumentError.value(pin, 'pin', 'PIN harus berupa minimal 6 digit');
    }
    final pinHash = pin == null ? null : await hashPin(pin);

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
      if (pinHash != null) values['pin_hash'] = pinHash;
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

  static Future<void> _assertUniqueUserName(
    DatabaseExecutor database,
    String name,
  ) async {
    final duplicates = await database.query(
      'users',
      columns: ['id'],
      where: 'name = ? COLLATE NOCASE',
      whereArgs: [name.trim()],
      limit: 1,
    );
    if (duplicates.isNotEmpty) {
      throw StateError('Nama pengguna sudah digunakan');
    }
  }

  static void _validateWorkforceDetails({
    required String name,
    required String pin,
    required String role,
  }) {
    _validateNameAndPin(name, pin);
    if (![UserRoles.admin, UserRoles.cashier].contains(role)) {
      throw ArgumentError.value(role, 'role', 'Role workforce tidak valid');
    }
  }

  static void _validateNameAndPin(String name, String pin) {
    if (name.trim().isEmpty) throw ArgumentError('Nama pengguna wajib diisi');
    if (!_isValidPin(pin)) {
      throw ArgumentError('PIN harus berupa minimal 6 digit');
    }
  }

  static bool _isValidPin(String pin) =>
      pin.length >= 6 && RegExp(r'^\d+$').hasMatch(pin);

  static bool verifyPinHash(String pin, String savedHash) =>
      _verifyPin(pin, savedHash);

  static bool _verifyPin(String pin, String savedHash) {
    if (!savedHash.startsWith('pbkdf2-sha256:')) {
      final legacyHash = sha256.convert(utf8.encode('pos-apk:$pin')).toString();
      return _constantTimeEquals(
        utf8.encode(legacyHash),
        utf8.encode(savedHash),
      );
    }

    final parts = savedHash.split(':');
    final iterations = parts.length == 4 ? int.tryParse(parts[1]) : null;
    if (iterations == null || iterations < 10000 || iterations > 1000000) {
      return false;
    }
    try {
      final salt = base64Url.decode(parts[2]);
      final expected = base64Url.decode(parts[3]);
      final actual = _pbkdf2(pin, salt, iterations);
      return _constantTimeEquals(actual, expected);
    } on FormatException {
      return false;
    }
  }

  static List<int> _pbkdf2(String pin, List<int> salt, int iterations) {
    final hmac = Hmac(sha256, utf8.encode('pos-apk:$pin'));
    var u = hmac.convert([...salt, 0, 0, 0, 1]).bytes;
    final result = List<int>.from(u);
    for (var iteration = 1; iteration < iterations; iteration++) {
      u = hmac.convert(u).bytes;
      for (var index = 0; index < result.length; index++) {
        result[index] ^= u[index];
      }
    }
    return result;
  }

  static bool _constantTimeEquals(List<int> left, List<int> right) {
    var difference = left.length ^ right.length;
    final length = max(left.length, right.length);
    for (var index = 0; index < length; index++) {
      final leftByte = index < left.length ? left[index] : 0;
      final rightByte = index < right.length ? right[index] : 0;
      difference |= leftByte ^ rightByte;
    }
    return difference == 0;
  }
}
