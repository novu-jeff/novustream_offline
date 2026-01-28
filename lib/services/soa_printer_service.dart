// lib/services/soa_printer_service.dart

import 'package:intl/intl.dart';
import 'noryox_printer.dart';

class SOAPrinterService {
  static final df = DateFormat('MM/dd/yyyy');
  static final nf = NumberFormat('#,##0.00');

  static double _d(v) => v == null ? 0.0 : double.tryParse(v.toString()) ?? 0.0;

  /// Print the official SOA bill with merchant-specific branding
  static Future<bool> printBillOfficial({
    required Map<String, dynamic> bill,
    required String meterReaderName,
    required String referenceNo,
    required String qrUrl,
  }) async {
    final ok = await NoryoxPrinter.isConnected();
    if (!ok) return false;

    final current = bill['current_bill'] ?? {};
    final client = bill['client'] ?? {};
    final reading = current['reading'] ?? {};

    // Get merchant info from bill or fallback
    final merchantInfo = bill['merchant_config'] ?? {};
    final merchantName = merchantInfo['name'] ?? 'Sta. Rita Water District';
    final merchantAddress =
        merchantInfo['address'] ?? 'Zone 6 Dila-Dila, Santa Rita, Pampanga';
    final merchantFacebook = merchantInfo['facebook_page'] ?? 'Water District';
    final merchantCells = merchantInfo['cell_numbers'] ?? '0917-XXX-XXXX';
    final merchantTin = merchantInfo['tin'] ?? 'XXX-XXX-XXX-000 Non VAT';
    final merchantLogo =
        merchantInfo['logo_asset'] ?? 'assets/images/client-sta.png';

    const maxWidth = 576;

    Future space([int pad = 4]) async =>
        await NoryoxPrinter.printText("", format: {'topPadding': pad});

    // Header logo (merchant-specific)
    await NoryoxPrinter.printImageFromAsset(
      merchantLogo,
      align: 1,
      maxWidth: maxWidth,
    );

    await space(6);

    // Header text (merchant-specific)
    await NoryoxPrinter.printText(
      "REPUBLIC OF THE PHILIPPINES",
      format: {'ali': 1, 'textSize': 22, 'style': 0},
    );
    await NoryoxPrinter.printText(
      merchantName.toUpperCase(),
      format: {'ali': 1, 'textSize': 26, 'style': 1},
    );
    await NoryoxPrinter.printText(
      merchantAddress,
      format: {'ali': 1, 'textSize': 20, 'style': 0},
    );
    await NoryoxPrinter.printText(
      "Facebook Page: $merchantFacebook",
      format: {'ali': 1, 'textSize': 20, 'style': 0},
    );
    await NoryoxPrinter.printText(
      "Cell No. $merchantCells",
      format: {'ali': 1, 'textSize': 20, 'style': 0},
    );
    await NoryoxPrinter.printText(
      "TIN $merchantTin",
      format: {'ali': 1, 'textSize': 20, 'style': 0},
    );

    await space(4);

    // Title
    await NoryoxPrinter.printText(
      "STATEMENT OF ACCOUNT",
      format: {'ali': 1, 'textSize': 28, 'style': 1},
    );

    await _printDash();

    // Account Info
    await NoryoxPrinter.printText(
      "Account No. ${client['account_no']}",
      format: {'ali': 0, 'textSize': 26, 'style': 1},
    );
    await NoryoxPrinter.printText(
      "${client['name']}".toUpperCase(),
      format: {'ali': 0, 'textSize': 26, 'style': 1},
    );
    await NoryoxPrinter.printText(
      "${client['address']}",
      format: {'ali': 0, 'textSize': 22, 'style': 0},
    );
    await NoryoxPrinter.printText(
      "Meter No: ${client['meter_serial_no']}",
      format: {'ali': 0, 'textSize': 24, 'style': 0},
    );

    await _printDash();

    // Current Billing Info
    await NoryoxPrinter.printText(
      "CURRENT BILLING INFO",
      format: {'ali': 1, 'textSize': 24, 'style': 1},
    );

    await _printDash();

    DateTime created =
        DateTime.tryParse(current['created_at'] ?? "") ?? DateTime.now();
    final periodFrom = created.subtract(const Duration(days: 30));
    final dueDate = created.add(const Duration(days: 15));
    final penaltyDate = dueDate.add(const Duration(days: 1));
    final disconnectionDate = dueDate.add(const Duration(days: 7));

    await _printRow("Bill Date", df.format(created));
    await _printRow(
        "Period", "${df.format(periodFrom)} TO ${df.format(created)}");
    await _printRow("Due Date", df.format(dueDate));
    await _printRow("Disconnection Date", df.format(disconnectionDate));

    await _printDash();

    // Readings
    await _printRow("Previous Reading", "${reading['previous_reading']}");
    await _printRow("Present Reading", "${reading['present_reading']}");
    await _printRow("Cub. M Used", "${reading['consumption']}", bold: true);

    await _printDash();

    // Charges
    final basic = _d(current['basic_charge']);
    final arrears = _d(current['previous_unpaid']);
    final penalty = _d(current['penalty']);
    final franchiseTax = _d(current['tax']);

    await _printRow("Basic Charge", nf.format(basic));

    // Handle discounts
    double totalDiscount = 0;
    if (current['discount'] is List) {
      for (var d in current['discount']) {
        totalDiscount += _d(d['amount']);
        await _printRow("${d['name']}", "- (${nf.format(_d(d['amount']))})");
      }
    } else {
      totalDiscount = _d(current['discount']);
      if (totalDiscount > 0) {
        await _printRow("Discount", "- (${nf.format(totalDiscount)})");
      }
    }

    // Franchise Tax (Morong specific)
    if (franchiseTax > 0) {
      await _printRow("Franchise Tax", "+ (${nf.format(franchiseTax)})");
    }

    if (arrears > 0) {
      await _printRow("Arrears:", nf.format(arrears));
    }

    await _printDash();

    // Current Billing
    final currentBilling = basic - totalDiscount + franchiseTax;
    await _printRow("Current Billing:", nf.format(currentBilling), bold: true);

    await _printDash();

    // Amount Due
    final amountDue = currentBilling + arrears;
    await _printRow("Amount Due:", nf.format(amountDue), bold: true);

    await space(2);
    await _printRow("Payment After Due Date", "");
    await _printRow("Penalty Date:", df.format(penaltyDate));
    await _printRow("Penalty Amt:", nf.format(penalty));
    await _printRow("Amount After Due:", nf.format(amountDue + penalty),
        bold: true);

    await _printDash();

    // 6 Months Consumption History
    await NoryoxPrinter.printText(
      "6 MONTHS CONSUMPTION HISTORY",
      format: {'ali': 1, 'textSize': 22, 'style': 1},
    );

    final List<dynamic> prevConsumption = bill['previousConsumption'] ?? [];
    if (prevConsumption.isNotEmpty) {
      String monthsLine = prevConsumption
          .take(6)
          .map((e) => e['month']?.toString().padRight(5) ?? '')
          .join(' ');
      String valuesLine = prevConsumption
          .take(6)
          .map((e) => (e['value']?.toString() ?? 'NA').padRight(5))
          .join(' ');

      await NoryoxPrinter.printText(
        monthsLine,
        format: {'ali': 1, 'textSize': 22},
      );
      await NoryoxPrinter.printText(
        valuesLine,
        format: {'ali': 1, 'textSize': 22},
      );
    } else {
      await NoryoxPrinter.printText(
        "DEC   NOV   OCT   SEP   AUG   JUL",
        format: {'ali': 1, 'textSize': 22},
      );
      await NoryoxPrinter.printText(
        "NA    NA    NA    NA    NA    NA",
        format: {'ali': 1, 'textSize': 22},
      );
    }

    await _printDash();

    // Warning
    await NoryoxPrinter.printText(
      "Two (2) months of non-payment of bills mean AUTOMATIC DISCONNECTION",
      format: {'ali': 1, 'textSize': 20, 'style': 1},
    );

    await _printDash();

    // Bill Info
    await _printRow("Bill No:", referenceNo);
    await _printRow("Meter Reader", meterReaderName);
    await _printRow("Time Stamp:", _getTimestamp());

    await _printDash();

    // QR Code
    await NoryoxPrinter.printQr(
      qrUrl.isNotEmpty ? qrUrl : "OFFLINE_$referenceNo",
      width: 200,
      height: 200,
      align: 1,
    );

    await space(4);

    // Pay Now instructions
    await NoryoxPrinter.printText(
      "PAY NOW",
      format: {'ali': 1, 'textSize': 24, 'style': 1},
    );
    await NoryoxPrinter.printText(
      "1. Scan the QR code.",
      format: {'ali': 1, 'textSize': 20},
    );
    await NoryoxPrinter.printText(
      "2. Choose a merchant on NovuPay.",
      format: {'ali': 1, 'textSize': 20},
    );
    await NoryoxPrinter.printText(
      "3. Pay the total amount due.",
      format: {'ali': 1, 'textSize': 20},
    );
    await NoryoxPrinter.printText(
      "4. Keep your receipt.",
      format: {'ali': 1, 'textSize': 20},
    );

    // High consumption remarks
    final isHighConsumption = current['isHighConsumption'] == true ||
        reading['isHighConsumption'] == true;
    if (isHighConsumption) {
      await _printDash();
      await NoryoxPrinter.printText(
        "REMARKS: HIGH CONSUMPTION",
        format: {'ali': 1, 'textSize': 22, 'style': 1},
      );
      final note = current['high_consumption_note']?.toString() ?? '';
      if (note.isNotEmpty) {
        await NoryoxPrinter.printText(
          "Note: $note",
          format: {'ali': 1, 'textSize': 20, 'style': 1},
        );
      }
    }

    await _printDash();

    // Footer
    await NoryoxPrinter.printText(
      "THIS IS NOT VALID AS OFFICIAL RECEIPT",
      format: {'ali': 1, 'textSize': 24, 'style': 1},
    );

    await _printDash();

    // Feed paper
    await space(20);

    return true;
  }

  static String _getTimestamp() {
    final now = DateTime.now();
    final formatter = DateFormat('EEE MMM dd HH:mm:ss \'GMT+08\' yyyy');
    return formatter.format(now);
  }

  static Future<void> _printDash() async {
    await NoryoxPrinter.printText(
      "----------------------------------------",
      format: {'ali': 0, 'textSize': 20},
    );
  }

  static Future<void> _printRow(String label, String value,
      {bool bold = false}) async {
    final style = bold ? 1 : 0;
    final size = bold ? 26 : 22;

    if (value.isEmpty) {
      await NoryoxPrinter.printText(
        label.toUpperCase(),
        format: {'ali': 0, 'textSize': size, 'style': style},
      );
    } else {
      final text = "${label.toUpperCase()}: ${value.toUpperCase()}";
      await NoryoxPrinter.printText(
        text,
        format: {'ali': 0, 'textSize': size, 'style': style},
      );
    }
  }
}
