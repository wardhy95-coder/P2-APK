import 'package:flutter_test/flutter_test.dart';
import 'package:pos_apk/products_qr/repository/product_repository.dart';
import 'package:pos_apk/shared/constants/app_constants.dart';
import 'package:pos_apk/shared/sqlite/database.dart';
import 'package:pos_apk/shared/sqlite/migrations.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Database database;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    database = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: databaseVersion,
        onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
        onCreate: (db, _) => migrateDatabase(db),
      ),
    );
    AppDatabase.setInstanceForTesting(database);
    await database.insert('users', {
      'id': 1,
      'name': 'Owner',
      'pin_hash': 'hash',
      'role': UserRoles.owner,
      'active': 1,
      'created_at': DateTime.now().toIso8601String(),
    });
  });

  tearDown(() async {
    AppDatabase.setInstanceForTesting(null);
    await database.close();
  });

  test('creates a normalized category and records its audit entry', () async {
    final revision = ProductRepository.categoriesRevision.value;

    await ProductRepository.createCategory(userId: 1, name: '  Minuman  ');

    expect(await ProductRepository.listCategories(), [
      isA<ProductCategory>().having(
        (category) => category.name,
        'name',
        'Minuman',
      ),
    ]);
    expect(ProductRepository.categoriesRevision.value, revision + 1);
    final audit = await database.query('audit_log');
    expect(audit.single['action'], 'PRODUCT_CATEGORY_CREATE');
    expect(audit.single['detail'], 'Minuman');
  });

  test('rejects empty and duplicate category names', () async {
    await expectLater(
      ProductRepository.createCategory(userId: 1, name: '  '),
      throwsArgumentError,
    );
    await ProductRepository.createCategory(userId: 1, name: 'Minuman');
    await expectLater(
      ProductRepository.createCategory(userId: 1, name: ' minuman '),
      throwsStateError,
    );
    expect(await ProductRepository.listCategories(), hasLength(1));
  });
}
