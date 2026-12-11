import 'package:sqflite/sqflite.dart';

import '../constants/app_constants.dart';

Future<void> migrateDatabase(Database database) async {
  final versionRows = await database.rawQuery('PRAGMA user_version');
  var version = versionRows.isEmpty
      ? 0
      : int.parse(versionRows.first.values.first.toString());
  if (version > databaseVersion) {
    throw StateError(
      'Database versi $version tidak didukung oleh aplikasi '
      '(maksimum $databaseVersion)',
    );
  }
  if (version < 1) {
    await database.transaction((transaction) async {
      await transaction.execute('''
        CREATE TABLE users (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          name TEXT NOT NULL,
          pin_hash TEXT NOT NULL,
          role TEXT NOT NULL,
          active INTEGER NOT NULL DEFAULT 1,
          created_at TEXT NOT NULL
        )
      ''');
      await transaction.execute('''
        CREATE TABLE products (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          sku TEXT NOT NULL UNIQUE,
          barcode TEXT,
          internal_qr_code TEXT NOT NULL UNIQUE,
          name TEXT NOT NULL,
          base_price INTEGER NOT NULL DEFAULT 0,
          selling_price INTEGER NOT NULL DEFAULT 0,
          minimum_selling_price INTEGER NOT NULL DEFAULT 0,
          unit TEXT NOT NULL DEFAULT 'pcs',
          stock_quantity REAL NOT NULL DEFAULT 0,
          minimum_stock REAL NOT NULL DEFAULT 0,
          photo_path TEXT,
          active INTEGER NOT NULL DEFAULT 1,
          created_at TEXT NOT NULL,
          updated_at TEXT NOT NULL
        )
      ''');
      await transaction.execute('''
        CREATE TABLE stock_movements (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          product_id INTEGER NOT NULL,
          movement_type TEXT NOT NULL,
          quantity_delta REAL NOT NULL,
          balance_before REAL NOT NULL,
          balance_after REAL NOT NULL,
          reference_id TEXT,
          note TEXT,
          user_id INTEGER,
          created_at TEXT NOT NULL,
          FOREIGN KEY(product_id) REFERENCES products(id)
        )
      ''');
      await transaction.execute('''
        CREATE TABLE transactions (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          client_tx_id TEXT NOT NULL UNIQUE,
          user_id INTEGER,
          subtotal INTEGER NOT NULL,
          discount INTEGER NOT NULL DEFAULT 0,
          total INTEGER NOT NULL,
          payment_method TEXT NOT NULL,
          amount_paid INTEGER NOT NULL,
          change_amount INTEGER NOT NULL,
          status TEXT NOT NULL DEFAULT 'COMPLETED',
          created_at TEXT NOT NULL
        )
      ''');
      await transaction.execute('''
        CREATE TABLE transaction_items (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          transaction_id INTEGER NOT NULL,
          product_id INTEGER NOT NULL,
          quantity REAL NOT NULL,
          unit_price INTEGER NOT NULL,
          line_total INTEGER NOT NULL,
          FOREIGN KEY(transaction_id) REFERENCES transactions(id),
          FOREIGN KEY(product_id) REFERENCES products(id)
        )
      ''');
      await transaction.execute('''
        CREATE TABLE attendance (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          user_id INTEGER NOT NULL,
          event_type TEXT NOT NULL,
          created_at TEXT NOT NULL
        )
      ''');
      await transaction.execute('''
        CREATE TABLE shifts (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          user_id INTEGER NOT NULL,
          opening_cash INTEGER NOT NULL,
          counted_cash INTEGER,
          expected_cash INTEGER,
          cash_variance INTEGER,
          status TEXT NOT NULL,
          opened_at TEXT NOT NULL,
          closed_at TEXT
        )
      ''');
      await transaction.execute('''
        CREATE TABLE handovers (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          shift_id INTEGER NOT NULL,
          submitted_cash INTEGER NOT NULL,
          received_cash INTEGER,
          status TEXT NOT NULL,
          submitted_at TEXT NOT NULL,
          received_at TEXT,
          admin_id INTEGER
        )
      ''');
      await transaction.execute('''
        CREATE TABLE stock_opname_sessions (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          mode TEXT NOT NULL,
          status TEXT NOT NULL,
          opened_by INTEGER,
          opened_at TEXT NOT NULL,
          finalized_at TEXT,
          finalized_by INTEGER
        )
      ''');
      await transaction.execute('''
        CREATE TABLE stock_opname_items (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          session_id INTEGER NOT NULL,
          product_id INTEGER NOT NULL,
          system_qty REAL NOT NULL,
          counted_qty REAL,
          variance REAL,
          approved_by INTEGER,
          FOREIGN KEY(session_id) REFERENCES stock_opname_sessions(id),
          FOREIGN KEY(product_id) REFERENCES products(id)
        )
      ''');
      await transaction.execute('''
        CREATE TABLE audit_log (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          user_id INTEGER,
          action TEXT NOT NULL,
          entity_type TEXT,
          entity_id TEXT,
          detail TEXT,
          created_at TEXT NOT NULL
        )
      ''');
      await transaction.execute(
        'CREATE INDEX idx_products_sku ON products(sku)',
      );
      await transaction.execute(
        'CREATE INDEX idx_products_barcode ON products(barcode)',
      );
      await transaction.execute(
        'CREATE INDEX idx_products_internal_qr ON products(internal_qr_code)',
      );
      await transaction.execute(
        'CREATE INDEX idx_transactions_client_tx_id ON transactions(client_tx_id)',
      );
      await transaction.execute('PRAGMA user_version = 1');
    });
    version = 1;
  }
  if (version < 2) {
    await database.transaction((transaction) async {
      await transaction.execute('''
        CREATE TABLE store_profile (
          id INTEGER PRIMARY KEY CHECK (id = 1),
          name TEXT NOT NULL DEFAULT 'POS Offline',
          address TEXT NOT NULL DEFAULT '',
          logo BLOB
        )
      ''');
      await transaction.insert('store_profile', {
        'id': 1,
        'name': 'POS Offline',
        'address': '',
        'logo': null,
      });
      await transaction.execute('PRAGMA user_version = 2');
    });
    version = 2;
  }
  if (version < 3) {
    await database.transaction((transaction) async {
      await transaction.execute('''
        CREATE TABLE pos_orders (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          customer_label TEXT NOT NULL,
          status TEXT NOT NULL DEFAULT 'HELD',
          created_by INTEGER NOT NULL,
          created_at TEXT NOT NULL,
          updated_at TEXT NOT NULL,
          FOREIGN KEY(created_by) REFERENCES users(id)
        )
      ''');
      await transaction.execute('''
        CREATE TABLE pos_order_items (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          order_id INTEGER NOT NULL,
          product_id INTEGER NOT NULL,
          quantity REAL NOT NULL CHECK (quantity > 0),
          unit_price INTEGER NOT NULL,
          FOREIGN KEY(order_id) REFERENCES pos_orders(id) ON DELETE CASCADE,
          FOREIGN KEY(product_id) REFERENCES products(id),
          UNIQUE(order_id, product_id)
        )
      ''');
      await transaction.execute(
        'CREATE INDEX idx_pos_orders_status_updated ON pos_orders(status, updated_at)',
      );
      await transaction.execute('PRAGMA user_version = 3');
    });
    version = 3;
  }
  if (version < 4) {
    await database.transaction((transaction) async {
      await transaction.execute(
        'ALTER TABLE transactions ADD COLUMN shift_id INTEGER '
        'REFERENCES shifts(id)',
      );
      await transaction.execute('''
        UPDATE transactions
        SET shift_id = (
          SELECT shifts.id
          FROM shifts
          WHERE shifts.user_id = transactions.user_id
            AND transactions.created_at >= shifts.opened_at
            AND (
              shifts.closed_at IS NULL
              OR transactions.created_at <= shifts.closed_at
            )
          ORDER BY shifts.opened_at DESC, shifts.id DESC
          LIMIT 1
        )
        WHERE shift_id IS NULL
      ''');
      await transaction.execute(
        'CREATE INDEX idx_transactions_shift_id ON transactions(shift_id)',
      );
      await transaction.execute('PRAGMA user_version = 4');
    });
  }
  if (version < 5) {
    await database.transaction((transaction) async {
      await transaction.execute('''
        CREATE TABLE product_categories (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          name TEXT NOT NULL COLLATE NOCASE UNIQUE,
          created_at TEXT NOT NULL,
          updated_at TEXT NOT NULL
        )
      ''');
      await transaction.execute(
        'ALTER TABLE products ADD COLUMN category_id INTEGER '
        'REFERENCES product_categories(id) ON DELETE SET NULL',
      );
      await transaction.execute(
        'CREATE INDEX idx_products_category_id ON products(category_id)',
      );
      await transaction.execute('PRAGMA user_version = 5');
    });
    version = 5;
  }
  if (version < 6) {
    await database.transaction((transaction) async {
      await transaction.execute('''
        CREATE TABLE add_ons (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          product_id INTEGER,
          name TEXT NOT NULL,
          price INTEGER NOT NULL CHECK (price >= 0),
          active INTEGER NOT NULL DEFAULT 1 CHECK (active IN (0, 1)),
          created_at TEXT NOT NULL,
          updated_at TEXT NOT NULL,
          FOREIGN KEY(product_id) REFERENCES products(id) ON DELETE CASCADE
        )
      ''');
      await transaction.execute(
        'CREATE INDEX idx_add_ons_product_active '
        'ON add_ons(product_id, active)',
      );
      await transaction.execute('''
        CREATE TABLE transaction_item_add_ons (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          transaction_item_id INTEGER NOT NULL,
          addon_id INTEGER NOT NULL,
          addon_name TEXT NOT NULL,
          unit_price INTEGER NOT NULL CHECK (unit_price >= 0),
          quantity INTEGER NOT NULL CHECK (quantity > 0),
          FOREIGN KEY(transaction_item_id)
            REFERENCES transaction_items(id) ON DELETE CASCADE
        )
      ''');
      await transaction.execute('''
        CREATE TABLE pos_order_item_add_ons (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          order_item_id INTEGER NOT NULL,
          addon_id INTEGER NOT NULL,
          addon_name TEXT NOT NULL,
          unit_price INTEGER NOT NULL CHECK (unit_price >= 0),
          quantity INTEGER NOT NULL CHECK (quantity > 0),
          FOREIGN KEY(order_item_id)
            REFERENCES pos_order_items(id) ON DELETE CASCADE
        )
      ''');
      await transaction.execute('''
        CREATE TABLE pos_order_items_v6 (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          order_id INTEGER NOT NULL,
          product_id INTEGER NOT NULL,
          quantity REAL NOT NULL CHECK (quantity > 0),
          unit_price INTEGER NOT NULL,
          FOREIGN KEY(order_id) REFERENCES pos_orders(id) ON DELETE CASCADE,
          FOREIGN KEY(product_id) REFERENCES products(id)
        )
      ''');
      await transaction.execute('''
        INSERT INTO pos_order_items_v6 (id, order_id, product_id, quantity, unit_price)
        SELECT id, order_id, product_id, quantity, unit_price
        FROM pos_order_items
      ''');
      await transaction.execute('DROP TABLE pos_order_items');
      await transaction.execute(
        'ALTER TABLE pos_order_items_v6 RENAME TO pos_order_items',
      );
      await transaction.execute(
        'CREATE INDEX idx_pos_order_items_order_id ON pos_order_items(order_id)',
      );
      await transaction.execute('PRAGMA user_version = 6');
    });
  }
  if (version < 7) {
    await database.transaction((transaction) async {
      await transaction.execute('''
        CREATE TABLE pending_checkout_attempts (
          user_id INTEGER PRIMARY KEY,
          client_tx_id TEXT NOT NULL UNIQUE,
          fingerprint TEXT NOT NULL,
          created_at TEXT NOT NULL,
          FOREIGN KEY(user_id) REFERENCES users(id) ON DELETE CASCADE
        )
      ''');
      await transaction.execute(
        'ALTER TABLE handovers ADD COLUMN reconciliation_note TEXT',
      );
      await transaction.execute('PRAGMA user_version = 7');
    });
  }
}
