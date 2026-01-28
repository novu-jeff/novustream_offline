import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:sqflite/sqflite.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../database/db_helper.dart';
import '../config/merchant_config.dart';
import 'sync_prefs.dart';

class AuthService {
  static const String _keyIsLoggedIn = 'is_logged_in';
  static const String _keyMerchant = 'logged_merchant';
  static const String _keyUserId = 'logged_user_id';
  static const String _keyUserEmail = 'logged_user_email';
  static const String _keyUserPassword = 'logged_user_password';
  static const String _keyAllowedZones = 'logged_allowed_zones';

  static Future<String?> getToken() async {
    return null; // TODO replace with real token
  }

  /// Save login state
  static Future<void> saveLoginState({
    required String merchant,
    required String userId,
    required String userEmail,
    required String userPassword,
    required List<String> allowedZones,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyIsLoggedIn, true);
    await prefs.setString(_keyMerchant, merchant);
    await prefs.setString(_keyUserId, userId);
    await prefs.setString(_keyUserEmail, userEmail);
    await prefs.setString(_keyUserPassword, userPassword);
    await prefs.setStringList(_keyAllowedZones, allowedZones);
  }

  /// Get saved login state
  static Future<Map<String, dynamic>?> getLoginState() async {
    final prefs = await SharedPreferences.getInstance();
    final isLoggedIn = prefs.getBool(_keyIsLoggedIn) ?? false;

    if (!isLoggedIn) return null;

    return {
      'merchant': prefs.getString(_keyMerchant) ?? '',
      'userId': prefs.getString(_keyUserId) ?? '',
      'userEmail': prefs.getString(_keyUserEmail) ?? '',
      'userPassword': prefs.getString(_keyUserPassword) ?? '',
      'allowedZones': prefs.getStringList(_keyAllowedZones) ?? [],
    };
  }

  /// Clear login state (logout)
  static Future<void> clearLoginState() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyIsLoggedIn);
    await prefs.remove(_keyMerchant);
    await prefs.remove(_keyUserId);
    await prefs.remove(_keyUserEmail);
    await prefs.remove(_keyUserPassword);
    await prefs.remove(_keyAllowedZones);
  }

  /// Check if user is logged in
  static Future<bool> isLoggedIn() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyIsLoggedIn) ?? false;
  }
}

class SyncService {
  final DBHelper dbHelper = DBHelper();

  // Get baseUrl from merchant context
  String get baseUrl => MerchantContext.current.baseUrl;

  /// --------------------------------------------
  /// MAIN SYNC FUNCTION
  /// --------------------------------------------
  Future<void> syncAll({void Function(double progress)? onProgress}) async {
    try {
      if (!MerchantContext.isSet) {
        throw Exception("Merchant context not set. Please login again.");
      }

      final merchant = MerchantContext.current;
      print("🔵 Starting Full Sync...");
      print("🔵 Merchant: ${merchant.name} (${merchant.id})");
      print("🔵 Base URL: ${merchant.baseUrl}");
      print("🔵 Province: ${merchant.province}");

      await downloadOfflineData(onProgress: (p) {
        if (onProgress != null) onProgress(0.4 + p * 0.6);
      });

      await SyncPrefs.saveLastSync(DateTime.now().toUtc().toIso8601String());

      print("🎉 Sync COMPLETE!");
    } catch (e, st) {
      print("❌ Sync error: $e\n$st");
      rethrow;
    }
  }

  /// --------------------------------------------
  /// DOWNLOAD OFFLINE DATA
  /// --------------------------------------------
  Future<void> downloadOfflineData(
      {void Function(double progress)? onProgress}) async {
    final db = await DBHelper.db;
    final token = await AuthService.getToken();

    // Get merchant ID from context
    final merchantId = MerchantContext.current.id;

    // Build URI with merchant parameter
    final uri = Uri.parse("$baseUrl/offline/download").replace(
      queryParameters: {'merchant': merchantId},
    );

    final headers = {'Content-Type': 'application/json'};
    if (token != null) headers['Authorization'] = 'Bearer $token';

    print("🔵 Calling API: $uri");
    print("🔵 Merchant: $merchantId");
    print("🔵 Headers: $headers");

    try {
      // Use http package for better HTTP/HTTPS handling
      final response = await http
          .get(
        uri,
        headers: headers,
      )
          .timeout(
        const Duration(seconds: 60),
        onTimeout: () {
          throw Exception(
              "Connection timeout - please check your internet connection");
        },
      );

      print("🔵 Response Code: ${response.statusCode}");
      print(
          "🔵 Raw Response (first 300 chars): ${response.body.substring(0, response.body.length > 300 ? 300 : response.body.length)}");

      if (response.statusCode != 200) {
        throw Exception(
            "Offline download failed: ${response.statusCode} - ${response.body}");
      }

      final Map<String, dynamic> body = jsonDecode(response.body);

      print("🟢 JSON parsed successfully.");

      final List accounts = body['accounts'] ?? [];
      final List rates = body['rates'] ?? [];
      final List propertyTypes = body['property_types'] ?? [];
      final List discounts = body['discounts'] ?? [];
      final List penalties = body['penalties'] ?? [];

      print("🟢 Accounts: ${accounts.length}");
      print("🟢 Rates: ${rates.length}");
      print("🟢 Property Types: ${propertyTypes.length}");
      print("🟢 Discounts: ${discounts.length}");
      print("🟢 Penalties: ${penalties.length}");

      if (accounts.isNotEmpty) {
        final sampleAccount = accounts.first;
        print("📌 Sample account: ${jsonEncode(sampleAccount)}");

        // Validate merchant - check if address matches expected merchant
        final address =
            sampleAccount['address']?.toString().toLowerCase() ?? '';
        final expectedMerchant = MerchantContext.current;
        final expectedProvince = expectedMerchant.province.toLowerCase();
        final addressMatches = address.contains(expectedProvince) ||
            address.contains(expectedMerchant.name.toLowerCase());

        if (!addressMatches && accounts.length > 0) {
          print("⚠️ WARNING: Data mismatch detected!");
          print(
              "   Expected merchant: ${expectedMerchant.name} (${expectedProvince})");
          print("   Sample address: ${sampleAccount['address']}");
          print(
              "   This may indicate the API is returning data for the wrong merchant.");
        } else {
          print(
              "✅ Data validation passed - addresses match expected merchant: ${expectedMerchant.name}");
        }
      }

      final int totalRows = accounts.length +
          rates.length +
          propertyTypes.length +
          discounts.length +
          penalties.length;

      int processed = 0;
      double pct() => processed / totalRows;

      // -------------------------------------------
      // ACCOUNTS - Process in batches to avoid long transactions
      // -------------------------------------------
      print("🔧 Inserting Accounts...");
      const int batchSize = 500; // Process 500 accounts per transaction

      for (int i = 0; i < accounts.length; i += batchSize) {
        final batchAccounts = accounts.skip(i).take(batchSize).toList();

        await db.transaction((txn) async {
          for (var raw in batchAccounts) {
            final a = Map<String, dynamic>.from(raw);

            final createdAtStr = a['created_at'];
            DateTime? createdAt =
                createdAtStr != null ? DateTime.tryParse(createdAtStr) : null;

            final int nowMonth = DateTime.now().month;
            final int readingMonth = createdAt?.month ?? 0;

            final isRead = (readingMonth == nowMonth) ? 1 : 0;

            // Parse sequence_no properly - handle both int and string types
            int sequenceNo = 0;
            if (a['sequence_no'] != null) {
              if (a['sequence_no'] is int) {
                sequenceNo = a['sequence_no'] as int;
              } else if (a['sequence_no'] is String) {
                sequenceNo = int.tryParse(a['sequence_no'] as String) ?? 0;
              } else {
                sequenceNo = int.tryParse(a['sequence_no'].toString()) ?? 0;
              }
            }

            // Debug log for first account in batch
            if (processed == 0 && i == 0) {
              print(
                  "🔍 Sample account sync - account_no: ${a['account_no']}, sequence_no from API: ${a['sequence_no']} (type: ${a['sequence_no']?.runtimeType}), parsed: $sequenceNo");
            }

            // Use raw SQL INSERT OR REPLACE to ensure all columns are updated
            await txn.rawInsert('''
            INSERT OR REPLACE INTO accounts (
              account_no, name, address, meter_serial_no, zone, 
              property_types_id, discount_type, previous_reading, 
              unpaid_amount, is_read, created_at, sequence_no
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
          ''', [
              a['account_no'],
              a['name'],
              a['address'],
              a['meter_serial_no'],
              a['zone'],
              a['property_type_id'],
              a['discount_type'],
              a['previous_reading'],
              a['unpaid_amount'],
              isRead,
              createdAtStr,
              sequenceNo,
            ]);

            processed++;
          }
        });

        // Update progress after each batch
        if (onProgress != null) onProgress(pct());

        // Small delay between batches to allow other operations
        if (i + batchSize < accounts.length) {
          await Future.delayed(const Duration(milliseconds: 10));
        }
      }

      print("🟢 Accounts committed.");

      // Verify sequence_no was saved correctly for a sample account
      if (accounts.isNotEmpty) {
        final sampleAccount = accounts.first;
        final accountNo = sampleAccount['account_no'];
        final expectedSeqNo = sampleAccount['sequence_no'] is int
            ? sampleAccount['sequence_no'] as int
            : int.tryParse(sampleAccount['sequence_no']?.toString() ?? '') ?? 0;

        final verifyResult = await db.rawQuery(
          'SELECT sequence_no FROM accounts WHERE account_no = ?',
          [accountNo],
        );

        if (verifyResult.isNotEmpty) {
          final savedSeqNo = verifyResult.first['sequence_no'] as int? ?? 0;
          print(
              "✅ Verification - account_no: $accountNo, expected sequence_no: $expectedSeqNo, saved: $savedSeqNo");
          if (savedSeqNo != expectedSeqNo && expectedSeqNo > 0) {
            print(
                "⚠️ WARNING: sequence_no mismatch! Expected $expectedSeqNo but got $savedSeqNo");
          }
        }
      }

      // -------------------------------------------
      // RATES
      // -------------------------------------------
      print("🔧 Inserting Rates...");
      await db.transaction((txn) async {
        final batch = txn.batch();

        for (var raw in rates) {
          final r = Map<String, dynamic>.from(raw);

          batch.insert(
            'rates',
            {
              'property_types_id': r['property_types_id'],
              'cu_m': r['cu_m'],
              'amount': r['amount'],
            },
            conflictAlgorithm: ConflictAlgorithm.replace,
          );

          processed++;
        }

        await batch.commit(noResult: true);
        if (onProgress != null) onProgress(pct());
        print("🟢 Rates committed.");
      });

      // -------------------------------------------
      // PROPERTY TYPES
      // -------------------------------------------
      print("🔧 Inserting Property Types...");
      await db.transaction((txn) async {
        final batch = txn.batch();

        for (var raw in propertyTypes) {
          final p = Map<String, dynamic>.from(raw);

          batch.insert(
            'property_types',
            {'id': p['id'], 'name': p['name']},
            conflictAlgorithm: ConflictAlgorithm.replace,
          );

          processed++;
        }

        await batch.commit(noResult: true);
        if (onProgress != null) onProgress(pct());
        print("🟢 Property Types committed.");
      });

      // -------------------------------------------
      // DISCOUNTS
      // -------------------------------------------
      print("🔧 Inserting Discounts...");
      await db.transaction((txn) async {
        final batch = txn.batch();

        for (var raw in discounts) {
          final d = Map<String, dynamic>.from(raw);

          batch.insert(
            'discounts',
            {
              'eligible': d['eligible'],
              'type': d['type'],
              'amount': d['amount'],
              'percentage_of': d['percentage_of'],
            },
            conflictAlgorithm: ConflictAlgorithm.replace,
          );

          processed++;
        }

        await batch.commit(noResult: true);
        if (onProgress != null) onProgress(pct());
        print("🟢 Discounts committed.");
      });

      // -------------------------------------------
      // PENALTIES
      // -------------------------------------------
      print("🔧 Inserting Penalties...");
      await db.transaction((txn) async {
        final batch = txn.batch();

        for (var raw in penalties) {
          final p = Map<String, dynamic>.from(raw);

          batch.insert(
            'penalties',
            {
              'due_from': p['due_from'],
              'due_to': p['due_to'],
              'amount_type': p['amount_type'],
              'amount': p['amount'],
            },
            conflictAlgorithm: ConflictAlgorithm.replace,
          );

          processed++;
        }

        await batch.commit(noResult: true);
        if (onProgress != null) onProgress(pct());
        print("🟢 Penalties committed.");
      });

      if (onProgress != null) onProgress(1.0);

      print("🎉 Download + Insert COMPLETE!");
    } on SocketException catch (e) {
      throw Exception(
        "Connection failed: Unable to reach the server. "
        "Please check your internet connection and try again.\n"
        "Error: ${e.message}",
      );
    } on HttpException catch (e) {
      throw Exception(
        "HTTP error: ${e.message}\n"
        "Please check if the server is accessible.",
      );
    } on FormatException catch (e) {
      throw Exception(
        "Invalid response format: ${e.message}\n"
        "The server may have returned invalid data.",
      );
    } catch (e) {
      throw Exception(
        "Sync failed: ${e.toString()}\n"
        "Please try again or contact support if the problem persists.",
      );
    }
  }
}
