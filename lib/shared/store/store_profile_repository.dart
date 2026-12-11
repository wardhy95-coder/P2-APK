import 'dart:typed_data';

import '../constants/app_constants.dart';
import '../sqlite/database.dart';

class StoreProfile {
  const StoreProfile({
    required this.name,
    required this.address,
    this.logoBytes,
  });

  final String name;
  final String address;
  final Uint8List? logoBytes;

  static const defaults = StoreProfile(name: 'POS Offline', address: '');
}

class StoreProfileRepository {
  static Future<StoreProfile> get() async {
    final database = await AppDatabase.instance;
    final rows = await database.query('store_profile', where: 'id = 1');
    if (rows.isEmpty) return StoreProfile.defaults;
    final row = rows.first;
    return StoreProfile(
      name: row['name'] as String,
      address: row['address'] as String,
      logoBytes: row['logo'] as Uint8List?,
    );
  }

  static Future<void> save({
    required int actorId,
    required String name,
    required String address,
    Uint8List? selectedLogoBytes,
    bool removeLogo = false,
  }) async {
    final database = await AppDatabase.instance;
    await database.transaction((transaction) async {
      final users = await transaction.query(
        'users',
        columns: ['id'],
        where: 'id = ? AND active = 1 AND role IN (?, ?)',
        whereArgs: [actorId, UserRoles.owner, UserRoles.admin],
        limit: 1,
      );
      if (users.isEmpty) {
        throw StateError('Identitas toko hanya dapat diubah Owner/Admin aktif');
      }

      var logoBytes = selectedLogoBytes;
      if (logoBytes == null && !removeLogo) {
        final profiles = await transaction.query(
          'store_profile',
          columns: ['logo'],
          where: 'id = 1',
          limit: 1,
        );
        logoBytes = profiles.isEmpty
            ? null
            : profiles.first['logo'] as Uint8List?;
      }
      await transaction.update('store_profile', {
        'name': name.trim(),
        'address': address.trim(),
        'logo': logoBytes,
      }, where: 'id = 1');
      await transaction.insert('audit_log', {
        'user_id': actorId,
        'action': 'STORE_PROFILE_UPDATE',
        'entity_type': 'STORE_PROFILE',
        'entity_id': '1',
        'detail': name.trim(),
        'created_at': DateTime.now().toIso8601String(),
      });
    });
  }
}
