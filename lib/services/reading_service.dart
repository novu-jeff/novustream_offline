import 'package:intl/intl.dart';
import '../database/db_helper.dart';
import '../config/merchant_config.dart';

double _toDouble(dynamic v) {
  if (v == null) return 0.00;
  if (v is double) return v;
  if (v is int) return v.toDouble();
  return double.tryParse(v.toString()) ?? 0.00;
}

int _toInt(dynamic v) {
  if (v == null) return 0;
  if (v is int) return v;
  if (v is double) return v.toInt();
  return int.tryParse(v.toString()) ?? 0;
}

class ReadingService {
  /// Compute bill with merchant-specific policies
  static Future<Map<String, dynamic>> computeBill({
    required String accountNo,
    required int previousReading,
    required int presentReading,
    required int isHighConsumption,
    String? highConsumptionNote,
    required String referenceNo,
    required String merchant,
  }) async {
    // Get merchant configuration
    final config = MerchantRegistry.get(merchant);

    final db = await DBHelper.db;
    final accList = await db.query(
      'accounts',
      where: 'account_no = ?',
      whereArgs: [accountNo],
    );

    final account = accList.isNotEmpty ? accList.first : null;
    final propId = account?['property_types_id'];

    if (propId == null) {
      throw Exception("Property type missing for account $accountNo");
    }

    // ---------------------------
    // RATES SELECTION (ASCENDING)
    // ---------------------------
    final rateRows = await db.rawQuery(
      'SELECT * FROM rates WHERE property_types_id = ? ORDER BY cu_m ASC',
      [propId],
    );

    if (rateRows.isEmpty) {
      throw Exception("Rates not found for property type $propId");
    }

    final consumption = (presentReading - previousReading);
    Map<String, dynamic> selectedRate = rateRows.first;

    for (final r in rateRows) {
      final cuM = _toInt(r['cu_m']);
      if (cuM <= consumption) {
        selectedRate = r;
      } else {
        break;
      }
    }

    final unitPrice = _toDouble(selectedRate['amount']);

    // ---------------------------
    // BASIC CHARGE
    // ---------------------------
    double basicCharge = unitPrice;

    if (consumption == 0 && _toInt(selectedRate['cu_m']) == 0) {
      basicCharge = unitPrice;
    }

    // ---------------------------
    // DISCOUNTS (USING MERCHANT CONFIG)
    // ---------------------------
    double totalDiscount = 0;
    List<Map<String, dynamic>> discountBreakdown = [];

    // 1. Merchant-specific Hardcoded Franchise Discount
    if (config.franchiseDiscounts.containsKey(accountNo)) {
      final discountRate = config.franchiseDiscounts[accountNo]!;
      final hardcodedAmount = (basicCharge * discountRate);
      discountBreakdown.add({
        'name': 'Hardcoded Discount',
        'description': '${(discountRate * 100).toStringAsFixed(0)}%',
        'amount': hardcodedAmount,
      });
      totalDiscount += hardcodedAmount;
    }

    // 2. Senior Citizen Discount (using merchant-specific consumption limit)
    final discountType = account?['discount_type']?.toString();
    final hasSenior = discountType == "1";

    if (hasSenior && consumption <= config.seniorDiscountConsumptionLimit) {
      final discounts = await db.query('discounts');
      for (final d in discounts) {
        if (d['eligible'] == 'senior') {
          final discType = d['type']?.toString() ?? 'percentage';
          final discAmount = _toDouble(d['amount']);
          final percentageOf = d['percentage_of']?.toString() ?? 'basic_charge';

          double seniorAmount;
          if (discType == 'fixed') {
            seniorAmount = discAmount;
          } else {
            final baseAmount =
                percentageOf == 'basic_charge' ? basicCharge : basicCharge;
            seniorAmount = baseAmount * discAmount;
          }

          discountBreakdown.add({
            'name': 'Senior Citizen Discount',
            'description': discType,
            'amount': seniorAmount,
          });
          totalDiscount += seniorAmount;
        }
      }
    }

    // 3. Franchise Discount (discount_type == 2)
    final hasFranchise = discountType == "2";
    if (hasFranchise) {
      final discounts = await db.query('discounts');
      for (final d in discounts) {
        if (d['eligible'] == 'franchise') {
          final discType = d['type']?.toString() ?? 'percentage';
          final discAmount = _toDouble(d['amount']);
          final percentageOf = d['percentage_of']?.toString() ?? 'basic_charge';

          double franchiseAmount;
          if (discType == 'fixed') {
            franchiseAmount = discAmount;
          } else {
            final baseAmount =
                percentageOf == 'basic_charge' ? basicCharge : basicCharge;
            franchiseAmount = baseAmount * discAmount;
          }

          discountBreakdown.add({
            'name': 'Franchise Discount',
            'description': discType,
            'amount': franchiseAmount,
          });
          totalDiscount += franchiseAmount;
        }
      }
    }

    // ---------------------------
    // FRANCHISE TAX (MORONG SPECIFIC)
    // ---------------------------
    double franchiseTax = 0;
    if (config.hasFranchiseTax) {
      // Get franchise tax from discounts table
      final taxDiscounts = await db.query('discounts');
      for (final d in taxDiscounts) {
        if (d['eligible'] == 'franchise') {
          final taxType = d['type']?.toString() ?? 'percentage';
          final taxAmount = _toDouble(d['amount']);
          final percentageOf = d['percentage_of']?.toString() ?? 'basic_charge';

          if (taxType == 'fixed') {
            franchiseTax = taxAmount;
          } else {
            final baseAmount =
                percentageOf == 'basic_charge' ? basicCharge : basicCharge;
            franchiseTax = baseAmount * taxAmount;
          }
          break;
        }
      }
    }

    // ---------------------------
    // PENALTY (USING MERCHANT CONFIG)
    // ---------------------------
    final today = DateTime.now().day;
    final penaltyRows = await db.rawQuery(
      'SELECT * FROM penalties WHERE due_from <= ? AND due_to >= ?',
      [today, today],
    );

    double penalty = 0;

    // Check if account is exempt from penalty (using merchant-specific list)
    final isExempt = config.penaltyExemptAccounts.contains(accountNo);

    if (!isExempt) {
      if (penaltyRows.isNotEmpty) {
        final p = penaltyRows.first;
        final penaltyBase = basicCharge - totalDiscount;

        if (p['amount_type'] == 'percentage') {
          penalty = _toDouble(p['amount']) * penaltyBase;
        } else {
          penalty = _toDouble(p['amount']);
        }
      } else {
        // Use merchant-specific fallback penalty rate
        final penaltyBase = basicCharge - totalDiscount;
        penalty = penaltyBase * config.fallbackPenaltyRate;
      }
    }

    // ---------------------------
    // DATE COMPUTATION (USING MERCHANT CONFIG)
    // ---------------------------
    final now = DateTime.now();
    final billDate = now;
    final periodFrom = billDate.subtract(const Duration(days: 30));
    final periodTo = billDate;
    final dueDate = billDate.add(Duration(days: config.dueDays));
    final penaltyDate = dueDate.add(Duration(days: config.penaltyDays));
    final disconnection = dueDate.add(Duration(days: config.disconnectionDays));

    // ---------------------------
    // ARREARS (PREVIOUS UNPAID)
    // ---------------------------
    final arrears = _toDouble(account?['unpaid_amount']);

    // ---------------------------
    // AMOUNT CALCULATIONS
    // ---------------------------
    final currentBilling = basicCharge - totalDiscount + franchiseTax;
    final amountDue = currentBilling + arrears;
    final amountAfterDue = amountDue + penalty;

    // ---------------------------
    // BREAKDOWN
    // ---------------------------
    List<Map<String, dynamic>> breakdown = [
      {'name': 'Basic Charge', 'amount': basicCharge.toStringAsFixed(2)},
    ];

    if (arrears > 0) {
      breakdown.add({
        'name': 'Previous Balance',
        'amount': arrears.toStringAsFixed(2)
      });
    }

    // ---------------------------
    // FETCH 6 MONTHS CONSUMPTION HISTORY
    // ---------------------------
    final last6Months = await _fetchLast6Months(db, accountNo);

    // ---------------------------
    // BUILD FINAL BILL WITH MERCHANT INFO
    // ---------------------------
    return {
      'reference_no': referenceNo,
      'account_no': accountNo,
      'merchant': merchant,
      'merchant_config': {
        'name': config.name,
        'short_name': config.shortName,
        'tagline': config.tagline,
        'address': config.address,
        'province': config.province,
        'facebook_page': config.facebookPage,
        'cell_numbers': config.cellNumbers,
        'tin': config.tin,
        'logo_asset': config.logoAsset,
      },
      'client': {
        'name': account?['name'] ?? '',
        'account_no': account?['account_no'] ?? '',
        'address': account?['address'] ?? '',
        'meter_serial_no': account?['meter_serial_no'] ?? '',
        'zone': account?['zone'] ?? '',
      },
      'current_bill': {
        'reading': {
          'previous_reading': previousReading,
          'present_reading': presentReading,
          'consumption': consumption < 0 ? 0 : consumption,
          'reader_name': '',
          'isHighConsumption': isHighConsumption == 1,
        },

        // Dates
        'bill_period_from': DateFormat('MM/dd/yyyy').format(periodFrom),
        'bill_period_to': DateFormat('MM/dd/yyyy').format(periodTo),
        'bill_date': DateFormat('MM/dd/yyyy').format(billDate),
        'due_date': DateFormat('MM/dd/yyyy').format(dueDate),
        'penalty_date': DateFormat('MM/dd/yyyy').format(penaltyDate),
        'disconnection_date': DateFormat('MM/dd/yyyy').format(disconnection),

        // Charges
        'unit_price': unitPrice,
        'basic_charge': basicCharge,
        'discount': discountBreakdown,
        'penalty': penalty,
        'tax': franchiseTax, // Franchise tax for Morong

        // Totals
        'previous_unpaid': arrears,
        'current_billing': currentBilling,
        'total': basicCharge + arrears,
        'amount_due': amountDue,
        'amount_after_due': amountAfterDue,

        // Breakdown
        'breakdown': breakdown,

        // Flags
        'isPaid': false,
        'isHighConsumption': isHighConsumption == 1,
        'high_consumption_note': highConsumptionNote ?? '',

        'created_at': DateFormat('yyyy-MM-dd HH:mm:ss').format(billDate),
      },
      'previousConsumption': last6Months,
    };
  }

  static Future<List<Map<String, dynamic>>> _fetchLast6Months(
      dynamic db, String accountNo) async {
    try {
      final rows = await db.rawQuery('''
        SELECT 
          consumption,
          timestamp
        FROM readings
        WHERE account_no = ?
        ORDER BY timestamp DESC
        LIMIT 6
      ''', [accountNo]);

      final List<String> monthNames = [
        'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
        'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
      ];

      final now = DateTime.now();
      List<Map<String, dynamic>> result = [];

      for (int i = 1; i <= 6; i++) {
        final targetMonth = DateTime(now.year, now.month - i, 1);
        final monthName = monthNames[targetMonth.month - 1];

        String value = 'NA';
        for (final row in rows) {
          final timestamp = row['timestamp']?.toString();
          if (timestamp != null) {
            try {
              final readingDate = DateTime.parse(timestamp);
              if (readingDate.year == targetMonth.year &&
                  readingDate.month == targetMonth.month) {
                value = row['consumption']?.toString() ?? 'NA';
                break;
              }
            } catch (_) {}
          }
        }

        result.add({'month': monthName, 'value': value});
      }

      return result;
    } catch (e) {
      return [
        {'month': 'Dec', 'value': 'NA'},
        {'month': 'Nov', 'value': 'NA'},
        {'month': 'Oct', 'value': 'NA'},
        {'month': 'Sep', 'value': 'NA'},
        {'month': 'Aug', 'value': 'NA'},
        {'month': 'Jul', 'value': 'NA'},
      ];
    }
  }

  Future<List<Map<String, dynamic>>> fetchLast6Months(String accountNo) async {
    final db = await DBHelper.db;
    return _fetchLast6Months(db, accountNo);
  }
}
