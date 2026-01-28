import 'dart:convert';
import 'package:flutter/services.dart' show rootBundle;
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

class DBHelper {
  static Database? _db;

  static const int _version = 18;
  static const String DB_NAME = 'novustream_offline_v2.db';

  static Future<Database> get db async {
    if (_db != null) return _db!;
    _db = await initDb();
    return _db!;
  }

  static Future<Database> initDb() async {
    final databasesPath = await getDatabasesPath();
    final path = join(databasesPath, DB_NAME);

    return await openDatabase(
      path,
      version: _version,
      onCreate: onCreate,
      onUpgrade: onUpgrade,
    );
  }

  /// Close the database connection
  static Future<void> closeDb() async {
    if (_db != null) {
      await _db!.close();
      _db = null;
    }
  }

  // -------------------------------------------------------
  // CREATE TABLES
  // -------------------------------------------------------
  static Future<void> onCreate(Database db, int version) async {
    await _createTables(db);
    await _seedFromJson(db);
  }

  // -------------------------------------------------------
  // ON UPGRADE (SAFE PATCHES)
  // -------------------------------------------------------
  static Future<void> onUpgrade(
      Database db, int oldVersion, int newVersion) async {
    print("DB upgrade from $oldVersion → $newVersion");

    // ALWAYS ensure tables exist (fixes missing-table errors)
    await _createTables(db);

    // ADD COLUMNS SAFELY
    if (oldVersion < 8) {
      await _addColumnIfMissing(db, "accounts", "is_read", "INTEGER DEFAULT 0");
    }

    if (oldVersion < 9) {
      await _addColumnIfMissing(
          db, "accounts", "is_reread", "INTEGER DEFAULT 0");
    }

    if (oldVersion < 20) {
      await _addColumnIfMissing(db, "accounts", "created_at", "TEXT");
    }

    if (oldVersion < 17) {
      await _addColumnIfMissing(db, "accounts", "sequence_no", "INTEGER DEFAULT 0");
    }

    if (oldVersion < 18) {
      await _addColumnIfMissing(db, "readings", "merchant", "TEXT DEFAULT 'starita'");
    }
  }

  // -------------------------------------------------------
  // CREATE ALL TABLES IF NOT EXIST
  // -------------------------------------------------------
  static Future<void> _createTables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS accounts (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        account_no TEXT UNIQUE,
        name TEXT,
        address TEXT,
        meter_serial_no TEXT,
        zone TEXT,
        property_types_id INTEGER,
        discount_type TEXT,
        previous_reading INTEGER DEFAULT 0,
        unpaid_amount REAL DEFAULT 0,
        is_read INTEGER DEFAULT 0,
        is_reread INTEGER DEFAULT 0,
        created_at TEXT,
        sequence_no INTEGER DEFAULT 0
      );
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS rates (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        property_types_id INTEGER,
        cu_m INTEGER,
        amount REAL
      );
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS property_types (
        id INTEGER PRIMARY KEY,
        name TEXT
      );
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS discounts (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        eligible TEXT,
        type TEXT,
        amount REAL,
        percentage_of TEXT
      );
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS penalties (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        due_from INTEGER,
        due_to INTEGER,
        amount_type TEXT,
        amount REAL
      );
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS readings (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        reference_no TEXT,
        account_no TEXT,
        previous_reading INTEGER,
        present_reading INTEGER,
        consumption INTEGER,
        is_high_consumption INTEGER,
        high_consumption_note TEXT,
        amount REAL,
        amount_after_due REAL,
        timestamp TEXT,
        soa_json TEXT,
        synced INTEGER DEFAULT 0,
        merchant TEXT DEFAULT 'starita'
      );
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS offline_queue (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        endpoint TEXT,
        payload TEXT,
        timestamp TEXT
      );
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS offline_readings_local (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        account_no TEXT,
        reference_no TEXT,
        previous_reading INTEGER,
        present_reading INTEGER,
        reading_created_at TEXT,
        device_id TEXT,
        technician_id INTEGER,
        photo_path TEXT,
        is_reread INTEGER DEFAULT 0,
        synced INTEGER DEFAULT 0,
        server_offline_id INTEGER, -- id returned by server's offline_readings
        last_attempt_at TEXT
      );

    ''');
  }

  // -------------------------------------------------------
  // ADD COLUMN ONLY IF MISSING
  // -------------------------------------------------------
  static Future<void> _addColumnIfMissing(
      Database db, String table, String column, String type) async {
    final result = await db.rawQuery("PRAGMA table_info($table)");
    final exists = result.any((col) => col['name'] == column);

    if (!exists) {
      print("Adding missing column $column to $table");
      await db.execute("ALTER TABLE $table ADD COLUMN $column $type;");
    }
  }

  // -------------------------------------------------------
  // SEED
  // -------------------------------------------------------
  static Future<void> _seedFromJson(Database db) async {
    try {
      final raw = await rootBundle
          .loadString('assets/json/starita_offline_data_v2.json');
      final Map<String, dynamic> data = jsonDecode(raw);

      // ACCOUNTS
      if (data['accounts'] is List) {
        for (final a in data['accounts']) {
          await db.insert(
            'accounts',
            {
              'account_no': a['account_no'],
              'name': a['name'],
              'address': a['address'],
              'meter_serial_no': a['meter_serial_no'],
              'zone': a['zone'],
              'property_types_id': a['property_type_id'],
              'discount_type': a['discount_type'],
              'previous_reading':
                  int.tryParse(a['previous_reading']?.toString() ?? '') ?? 0,
              'unpaid_amount': (a['unpaid_amount'] ?? 0).toDouble(),
              'is_read': 0,
              'is_reread': 0,
              'created_at': a['created_at'],
              'sequence_no': int.tryParse(a['sequence_no']?.toString() ?? '') ?? 0,
            },
            conflictAlgorithm: ConflictAlgorithm.ignore,
          );
        }
      }

      // RATES
      if (data['rates'] is List) {
        for (final r in data['rates']) {
          await db.insert("rates", {
            'property_types_id': r['property_types_id'],
            'cu_m': r['cu_m'],
            'amount': (r['amount'] ?? 0).toDouble(),
          });
        }
      }

      // PROPERTY TYPES
      if (data['property_types'] is List) {
        for (final p in data['property_types']) {
          await db.insert(
            "property_types",
            {
              'id': p['id'],
              'name': p['name'],
            },
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
      }

      // DISCOUNTS
      if (data['discounts'] is List) {
        for (final d in data['discounts']) {
          await db.insert("discounts", {
            'eligible': d['eligible'],
            'type': d['type'],
            'amount': (d['amount'] ?? 0).toDouble(),
            'percentage_of': d['percentage_of'],
          });
        }
      }

      // PENALTIES
      if (data['penalties'] is List) {
        for (final p in data['penalties']) {
          await db.insert("penalties", {
            'due_from': int.tryParse(p['due_from'].toString()) ?? 0,
            'due_to': int.tryParse(p['due_to'].toString()) ?? 0,
            'amount_type': p['amount_type'],
            'amount': (p['amount'] ?? 0).toDouble(),
          });
        }
      }
    } catch (e) {
      print("Seed error: $e");
    }
  }

  // -------------------------------------------------------
  // RAW SQL HELPER
  // -------------------------------------------------------
  static Future<List<Map<String, dynamic>>> query(String sql,
      [List<dynamic>? args]) async {
    final database = await db;
    return database.rawQuery(sql, args);
  }
}
