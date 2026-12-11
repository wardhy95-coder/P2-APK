import 'dart:typed_data';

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
    required String name,
    required String address,
    Uint8List? selectedLogoBytes,
    bool removeLogo = false,
  }) async {
    var logoBytes = selectedLogoBytes;
    if (logoBytes == null && !removeLogo) {
      logoBytes = (await get()).logoBytes;
    }

    final database = await AppDatabase.instance;
    await database.update('store_profile', {
      'name': name.trim(),
      'address': address.trim(),
      'logo': logoBytes,
    }, where: 'id = 1');
  }
}
