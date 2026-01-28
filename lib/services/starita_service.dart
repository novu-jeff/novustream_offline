import 'dart:convert';
import '../database/db_helper.dart';
import '../config/merchant_config.dart';
import 'reference_generator.dart';
import 'reading_service.dart';

// Safe converter for ANY dynamic → double
double _toDouble(dynamic v) {
  if (v == null) return 0.0;
  if (v is double) return v;
  if (v is int) return v.toDouble();
  return double.tryParse(v.toString()) ?? 0.0;
}

class StaritaService {
  /// Create an offline reading and compute the bill matching web logic
  static Future<Map<String, dynamic>> createOfflineReading({
    required String merchant,
    required String userId,
    required String accountNo,
    required int previousReading,
    required int presentReading,
    required int isHighConsumption,
    String? highConsumptionNote,
    required String payorName,
    required String payorEmail,
  }) async {
    // Get merchant config for payment URL
    final config = MerchantRegistry.get(merchant);

    // Generate reference number
    final rn = makeReference(merchant: merchant, userId: userId);

    // Compute bill using the updated ReadingService
    final bill = await ReadingService.computeBill(
      accountNo: accountNo,
      previousReading: previousReading,
      presentReading: presentReading,
      isHighConsumption: isHighConsumption,
      highConsumptionNote: highConsumptionNote,
      referenceNo: rn,
      merchant: merchant,
    );

    // Calculate amount for payment URL
    final double amount = _toDouble(bill['current_bill']['amount_due']);
    final double amountAfterDue =
        _toDouble(bill['current_bill']['amount_after_due']);

    // Payment URL (merchant-specific) - properly encode all parameters
    final url = Uri.parse(config.paymentUrl).replace(queryParameters: {
      'rn': rn,
      'an': accountNo,
      'am': amountAfterDue.toStringAsFixed(2),
      'pr': presentReading.toString(),
      'hc': isHighConsumption == 1 ? 'yes' : 'no',
      'name': payorName,
      'email': payorEmail,
    }).toString();

    // Save reading to local database
    final db = await DBHelper.db;
    final now = DateTime.now().toIso8601String();

    await db.insert('readings', {
      'reference_no': rn,
      'account_no': accountNo,
      'previous_reading': previousReading,
      'present_reading': presentReading,
      'consumption': presentReading - previousReading,
      'is_high_consumption': isHighConsumption,
      'high_consumption_note': highConsumptionNote ?? '',
      'amount': amount,
      'amount_after_due': amountAfterDue,
      'timestamp': now,
      'soa_json': jsonEncode(bill),
      'synced': 0,
      'merchant': merchant,
    });

    // Queue for sync when online
    await db.insert('offline_queue', {
      'endpoint': 'reading.store',
      'payload': jsonEncode({
        'reference_no': rn,
        'account_no': accountNo,
        'previous_reading': previousReading,
        'present_reading': presentReading,
        'consumption': presentReading - previousReading,
        'is_high_consumption': isHighConsumption == 1 ? 'yes' : 'no',
        'high_consumption_note': highConsumptionNote ?? '',
        'isReRead': 'false',
        'from_offline': true,
        'name': payorName,
        'email': payorEmail,
        'merchant': merchant,
      }),
      'timestamp': now,
    });

    return {
      'reference_no': rn,
      'amount': amount,
      'amount_after_due': amountAfterDue,
      'qr_url': url,
      'bill': bill,
    };
  }

  /// Re-read an existing account (mark current reading as reread)
  static Future<Map<String, dynamic>> createRereadReading({
    required String merchant,
    required String userId,
    required String accountNo,
    required int previousReading,
    required int presentReading,
    required int isHighConsumption,
    String? highConsumptionNote,
    required String payorName,
    required String payorEmail,
    required String originalReferenceNo,
  }) async {
    // Get merchant config
    final config = MerchantRegistry.get(merchant);

    // Generate new reference number for reread
    final rn = makeReference(merchant: merchant, userId: userId);

    // Compute bill
    final bill = await ReadingService.computeBill(
      accountNo: accountNo,
      previousReading: previousReading,
      presentReading: presentReading,
      isHighConsumption: isHighConsumption,
      highConsumptionNote: highConsumptionNote,
      referenceNo: rn,
      merchant: merchant,
    );

    final double amount = _toDouble(bill['current_bill']['amount_due']);
    final double amountAfterDue =
        _toDouble(bill['current_bill']['amount_after_due']);

    // Payment URL (merchant-specific) - properly encode all parameters
    final url = Uri.parse(config.paymentUrl).replace(queryParameters: {
      'rn': rn,
      'an': accountNo,
      'am': amountAfterDue.toStringAsFixed(2),
      'pr': presentReading.toString(),
      'hc': isHighConsumption == 1 ? 'yes' : 'no',
      'name': payorName,
      'email': payorEmail,
    }).toString();

    final db = await DBHelper.db;
    final now = DateTime.now().toIso8601String();

    // Save new reading
    await db.insert('readings', {
      'reference_no': rn,
      'account_no': accountNo,
      'previous_reading': previousReading,
      'present_reading': presentReading,
      'consumption': presentReading - previousReading,
      'is_high_consumption': isHighConsumption,
      'high_consumption_note': highConsumptionNote ?? '',
      'amount': amount,
      'amount_after_due': amountAfterDue,
      'timestamp': now,
      'soa_json': jsonEncode(bill),
      'synced': 0,
      'merchant': merchant,
    });

    // Queue for sync (as reread)
    await db.insert('offline_queue', {
      'endpoint': 'reading.store',
      'payload': jsonEncode({
        'reference_no': rn,
        'account_no': accountNo,
        'previous_reading': previousReading,
        'present_reading': presentReading,
        'consumption': presentReading - previousReading,
        'is_high_consumption': isHighConsumption == 1 ? 'yes' : 'no',
        'high_consumption_note': highConsumptionNote ?? '',
        'isReRead': 'true',
        'original_reference_no': originalReferenceNo,
        'from_offline': true,
        'name': payorName,
        'email': payorEmail,
        'merchant': merchant,
      }),
      'timestamp': now,
    });

    return {
      'reference_no': rn,
      'amount': amount,
      'amount_after_due': amountAfterDue,
      'qr_url': url,
      'bill': bill,
    };
  }

  /// Get reading by reference number
  static Future<Map<String, dynamic>?> getReadingByRef(
      String referenceNo) async {
    final db = await DBHelper.db;
    final rows = await db.query(
      'readings',
      where: 'reference_no = ?',
      whereArgs: [referenceNo],
    );

    if (rows.isEmpty) return null;

    final row = rows.first;
    final soaJson = row['soa_json']?.toString();

    if (soaJson != null && soaJson.isNotEmpty) {
      return jsonDecode(soaJson) as Map<String, dynamic>;
    }

    return null;
  }

  /// Get all unsynced readings
  static Future<List<Map<String, dynamic>>> getUnsyncedReadings() async {
    final db = await DBHelper.db;
    return await db.query(
      'readings',
      where: 'synced = 0',
      orderBy: 'timestamp ASC',
    );
  }

  /// Get unsynced readings for a specific merchant
  static Future<List<Map<String, dynamic>>> getUnsyncedReadingsForMerchant(
      String merchant) async {
    final db = await DBHelper.db;
    return await db.query(
      'readings',
      where: 'synced = 0 AND merchant = ?',
      whereArgs: [merchant],
      orderBy: 'timestamp ASC',
    );
  }

  /// Mark reading as synced
  static Future<void> markReadingSynced(String referenceNo) async {
    final db = await DBHelper.db;
    await db.update(
      'readings',
      {'synced': 1},
      where: 'reference_no = ?',
      whereArgs: [referenceNo],
    );
  }
}
