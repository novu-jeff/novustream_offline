import 'dart:convert';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import 'package:novustream_offline/services/api_service.dart';
import 'package:novustream_offline/services/upload_service.dart';

class OfflineService {
  static Database? _db;

  static Future<void> init() async {
    final path = join(await getDatabasesPath(), 'novustream_offline.db');
    _db = await openDatabase(
      path,
      version: 1,
      onCreate: (db, version) {
        return db.execute('''
        CREATE TABLE queued(
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          reference TEXT,
          endpoint TEXT,
          payload TEXT,
          created_at TEXT
        )
      ''');
      },
    );
  }

  static Future<void> queue(
    String reference,
    String endpoint,
    Map payload,
  ) async {
    await _db?.insert('queued', {
      'reference': reference,
      'endpoint': endpoint,
      'payload': jsonEncode(payload),
      'created_at': DateTime.now().toIso8601String(),
    });
  }

  static Future<List<Map<String, dynamic>>> getAll() async {
    return await _db!.query('queued');
  }

  static Future<void> remove(int id) async {
    await _db!.delete('queued', where: 'id = ?', whereArgs: [id]);
  }

  /// Sync all queued items when online
  static Future<void> syncAllQueued() async {
    print("🔄 Starting sync of all queued items...");

    // First, sync from the new upload service (DBHelper offline_queue)
    try {
      final uploadService = UploadService();
      await uploadService.uploadPendingQueue();
      print("✅ Upload service queue synced.");
    } catch (e) {
      print("⚠️ Upload service sync error: $e");
    }

    // Then sync legacy queued items
    final items = await getAll();
    print("📋 Found ${items.length} legacy queued items to sync.");

    for (var item in items) {
      try {
        final payload =
            jsonDecode(item['payload'] as String) as Map<String, dynamic>;

        if (item['endpoint'] == 'starita') {
          final res = await ApiService.generateStaritaQR(payload);
          if (res != null) {
            await remove(item['id'] as int);
            print("✅ Synced starita item: ${item['reference']}");
          }
        } else if (item['endpoint'] == 'reading.create' ||
            item['endpoint'] == 'reading.store') {
          final res = await ApiService.createReading(payload);
          if (res != null) {
            await remove(item['id'] as int);
            print("✅ Synced reading item: ${item['reference']}");
          }
        }
      } catch (e) {
        print("⚠️ Failed to sync item ${item['id']}: $e");
        // keep for retry on next sync
      }
    }

    print("🎉 Sync complete.");
  }

  /// Get count of pending sync items
  static Future<int> getPendingCount() async {
    final legacyItems = await getAll();
    final uploadService = UploadService();
    final uploadCount = await uploadService.getPendingCount();
    return legacyItems.length + uploadCount;
  }
}
