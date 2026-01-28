import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../database/db_helper.dart';

class UploadService {
  // Use the same base URL as web systemhttp://38.226.41.4:8084/
  final String baseUrl = "http://38.226.41.4:8084/api";

  /// Upload unsynced readings from offline_queue table
  Future<void> uploadPendingQueue() async {
    final database = await DBHelper.db;

    // Get pending queue items
    final rows = await database.rawQuery(
      "SELECT * FROM offline_queue ORDER BY timestamp ASC LIMIT 50",
    );

    if (rows.isEmpty) {
      print("No pending offline queue items to upload.");
      return;
    }

    for (final row in rows) {
      final endpoint = row['endpoint']?.toString() ?? '';
      final payloadStr = row['payload']?.toString() ?? '{}';
      final queueId = row['id'];

      if (endpoint == 'reading.store') {
        final success = await _uploadReading(payloadStr);
        if (success) {
          // Remove from queue
          await database.delete(
            'offline_queue',
            where: 'id = ?',
            whereArgs: [queueId],
          );
          print("✅ Queue item $queueId synced and removed.");
        }
      }
    }
  }

  /// Upload a single reading to the server
  Future<bool> _uploadReading(String payloadStr) async {
    try {
      final Map<String, dynamic> payload = jsonDecode(payloadStr);

      // Transform payload to match Laravel controller expectations
      final readingData = {
        'reading_month': payload['reading_month'] ??
            DateTime.now().toIso8601String().substring(0, 10),
        'account_no': payload['account_no'],
        'previous_reading': payload['previous_reading'],
        'present_reading': payload['present_reading'],
        'is_high_consumption': payload['is_high_consumption'] ?? 'no',
        'isReRead': payload['isReRead'] ?? 'false',
        'reference_no': payload['reference_no'],
        'high_consumption_note': payload['high_consumption_note'] ?? '',
        'from_offline': true,
      };

      final uri = Uri.parse("$baseUrl/reading");
      final headers = {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        // Add auth token if available
        // 'Authorization': 'Bearer $token',
      };

      print("📤 Uploading reading: ${payload['reference_no']}");

      final res = await http
          .post(uri, headers: headers, body: jsonEncode(readingData))
          .timeout(const Duration(seconds: 30));

      if (res.statusCode == 200 || res.statusCode == 201) {
        print("✅ Reading uploaded successfully: ${payload['reference_no']}");

        // Mark as synced in readings table
        final database = await DBHelper.db;
        await database.update(
          'readings',
          {'synced': 1},
          where: 'reference_no = ?',
          whereArgs: [payload['reference_no']],
        );

        return true;
      } else {
        print("❌ Upload failed (${res.statusCode}): ${res.body}");

        // Check if it's a duplicate reading error (already exists)
        if (res.statusCode == 409) {
          print("⚠️ Reading already exists on server, marking as synced.");
          final database = await DBHelper.db;
          await database.update(
            'readings',
            {'synced': 1},
            where: 'reference_no = ?',
            whereArgs: [payload['reference_no']],
          );
          return true;
        }

        return false;
      }
    } catch (e) {
      print("❌ Upload error: $e");
      return false;
    }
  }

  /// Upload unsynced rows in batches (legacy method)
  Future<void> uploadPending({int batchSize = 20}) async {
    final database = await DBHelper.db;
    final rows = await database.rawQuery(
      "SELECT * FROM offline_readings_local WHERE synced = 0 ORDER BY id LIMIT ?",
      [batchSize],
    );

    if (rows.isEmpty) {
      print("No pending offline readings to upload.");
      return;
    }

    // Build payload array
    final payload = rows
        .map((r) => {
              'local_id': r['id'],
              'account_no': r['account_no'],
              'reference_no': r['reference_no'],
              'previous_reading': r['previous_reading'],
              'present_reading': r['present_reading'],
              'reading_created_at': r['reading_created_at'],
              'device_id': r['device_id'],
              'technician_id': r['technician_id'],
              'is_reread': (r['is_reread'] ?? 0) == 1,
            })
        .toList();

    final uri = Uri.parse('$baseUrl/offline/readings');
    final headers = {'Content-Type': 'application/json'};

    int attempt = 0;
    const int maxAttempts = 5;
    while (attempt < maxAttempts) {
      try {
        final res = await http.post(uri,
            headers: headers, body: jsonEncode({'readings': payload}));
        if (res.statusCode == 201 || res.statusCode == 200) {
          final data = jsonDecode(res.body) as Map<String, dynamic>;
          final accepted = data['accepted'] as List<dynamic>? ?? [];
          final rejected = data['rejected'] as List<dynamic>? ?? [];

          // Mark accepted rows as synced
          for (final item in accepted) {
            if (item is Map && item.containsKey('data')) {
              final localId =
                  item['data']['local_id'] ?? item['local_id'] ?? null;
              if (localId != null) {
                await database.update(
                  'offline_readings_local',
                  {
                    'synced': 1,
                    'server_offline_id': item['id'] ?? null,
                    'last_attempt_at': DateTime.now().toIso8601String(),
                  },
                  where: 'id = ?',
                  whereArgs: [localId],
                );
              }
            }
          }

          // Log rejected items
          for (final r in rejected) {
            final data = r['data'] ?? r;
            final localId = data['local_id'] ?? null;
            final errors = r['errors'] ?? [];
            if (localId != null) {
              await database.update(
                  'offline_readings_local',
                  {
                    'last_attempt_at': DateTime.now().toIso8601String(),
                    'server_offline_id': null,
                    'synced': 0
                  },
                  where: 'id = ?',
                  whereArgs: [localId]);
              print("Rejected local_id $localId: $errors");
            }
          }

          print(
              "Upload successful. accepted=${accepted.length}, rejected=${rejected.length}");
          return;
        } else {
          print("Upload failed with code ${res.statusCode}: ${res.body}");
          if (res.statusCode >= 500 && attempt < maxAttempts - 1) {
            attempt++;
            await Future.delayed(Duration(milliseconds: 500 * (1 << attempt)));
            continue;
          } else {
            break;
          }
        }
      } catch (e) {
        attempt++;
        print("Upload attempt $attempt failed: $e");
        await Future.delayed(Duration(milliseconds: 500 * (1 << attempt)));
      }
    }

    print("Upload attempts exhausted or permanent failure.");
  }

  /// Get count of pending items to sync
  Future<int> getPendingCount() async {
    final database = await DBHelper.db;
    final result = await database.rawQuery(
      "SELECT COUNT(*) as count FROM offline_queue",
    );
    return result.first['count'] as int? ?? 0;
  }

  /// Get count of unsynced readings
  Future<int> getUnsyncedReadingsCount() async {
    final database = await DBHelper.db;
    final result = await database.rawQuery(
      "SELECT COUNT(*) as count FROM readings WHERE synced = 0",
    );
    return result.first['count'] as int? ?? 0;
  }
}
