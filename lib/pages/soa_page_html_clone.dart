// lib/pages/soa_page_html_clone.dart

import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../services/noryox_printer.dart';
import '../database/db_helper.dart';
import '../theme/app_theme.dart';
import 'package:flutter/rendering.dart';

class SOAPageHtmlClone extends StatefulWidget {
  final Map<String, dynamic> bill;
  final String qrUrl;
  final String meterReaderName;
  final String referenceNo;

  const SOAPageHtmlClone({
    Key? key,
    required this.bill,
    required this.qrUrl,
    required this.referenceNo,
    this.meterReaderName = 'Novustream Reader',
  }) : super(key: key);

  @override
  State<SOAPageHtmlClone> createState() => _SOAPageHtmlCloneState();
}

class _SOAPageHtmlCloneState extends State<SOAPageHtmlClone> {
  final GlobalKey printKey = GlobalKey();

  static final DateFormat _fmtDate = DateFormat('MM/dd/yyyy');
  static final DateFormat _fmtTimeStamp = DateFormat(
    'EEE MMM dd HH:mm:ss \'GMT+08\'Z yyyy',
  );
  static final NumberFormat _nf = NumberFormat('#,##0.00');

  double _toDouble(dynamic v) =>
      v == null ? 0.0 : double.tryParse(v.toString()) ?? 0.0;

  int _toInt(dynamic v) => v == null ? 0 : int.tryParse(v.toString()) ?? 0;

  DateTime? _parseDate(dynamic iso) {
    try {
      return DateTime.parse(iso.toString());
    } catch (_) {
      return null;
    }
  }

  // Get merchant config from bill or fallback
  Map<String, dynamic> get merchantInfo {
    return widget.bill['merchant_config'] ??
        {
          'name': 'Sta. Rita Water District',
          'short_name': 'SRWD',
          'tagline': 'Republic of the Philippines',
          'address': 'Zone 6 Dila-Dila, Santa Rita, Pampanga',
          'facebook_page': 'Sta. Rita Water District',
          'cell_numbers': '0917-103-2421 | 0917-104-7196',
          'tin': '261-304-832-000 Non VAT',
          'logo_asset': 'assets/images/client-sta.png',
        };
  }

  Future<Uint8List?> exportToImage() async {
    try {
      RenderRepaintBoundary boundary =
          printKey.currentContext!.findRenderObject() as RenderRepaintBoundary;

      ui.Image image = await boundary.toImage(pixelRatio: 2.0);

      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      return byteData?.buffer.asUint8List();
    } catch (e) {
      print("❌ exportToImage error: $e");
      return null;
    }
  }

  void _printBill(BuildContext context) async {
    print("🔥 PRINT BUTTON PRESSED");

    bool ok = false;
    try {
      ok = await NoryoxPrinter.isConnected();
    } catch (e) {
      print("⚠️ Printer check failed: $e");
    }

    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            "Printer NOT detected.\nPlease use a Noryox device with printer service.",
          ),
          duration: Duration(seconds: 4),
        ),
      );
      return;
    }

    final bytes = await exportToImage();
    if (bytes == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Failed to generate image for printing")),
      );
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text("Printing…")),
    );

    await NoryoxPrinter.printImageFromBytes(
      bytes,
      maxWidth: 576,
      align: 1,
    );

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text("Print sent")),
    );
  }

  Future<void> _reRead(BuildContext context) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Confirm Re-Read", style: TextStyle(fontSize: 13)),
        content: const Text(
          "Once you proceed, the current bill will be discarded and replaced with an updated version.",
          style: TextStyle(fontSize: 11),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text("Cancel", style: TextStyle(fontSize: 11)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text("Yes, Proceed", style: TextStyle(fontSize: 11)),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    final db = await DBHelper.db;
    final acc = widget.bill['client']?['account_no'];

    if (acc == null) return Navigator.pop(context);

    await db.update(
      "accounts",
      {"is_read": 0, "is_reread": 1},
      where: "account_no = ?",
      whereArgs: [acc],
    );

    Navigator.pop(context, acc);
  }

  @override
  Widget build(BuildContext context) {
    final current = widget.bill['current_bill'] ?? {};
    final client = widget.bill['client'] ?? {};
    final reading = current['reading'] ?? {};
    final merchant = merchantInfo;

    // Readings
    final prev = reading['previous_reading']?.toString() ?? '';
    final pres = reading['present_reading']?.toString() ?? '';
    final cons = _toInt(reading['consumption'] ?? 0);

    // Charges
    final basic = _toDouble(current['basic_charge']);
    final arrears = _toDouble(current['previous_unpaid']);
    final penalty = _toDouble(current['penalty']);

    // Discounts
    double totalDiscount = 0;
    List<Map<String, dynamic>> discounts = [];
    if (current['discount'] is List) {
      for (var d in current['discount']) {
        totalDiscount += _toDouble(d['amount']);
        discounts.add({
          'name': d['name'] ?? 'Discount',
          'amount': _toDouble(d['amount']),
        });
      }
    } else {
      totalDiscount = _toDouble(current['discount']);
      if (totalDiscount > 0) {
        discounts.add({'name': 'Discount', 'amount': totalDiscount});
      }
    }

    // Franchise Tax (Morong specific)
    final franchiseTax = _toDouble(current['tax']);

    // Totals
    final currentBilling = basic - totalDiscount + franchiseTax;
    final amountDue = currentBilling + arrears;
    final amountAfterDue = amountDue + penalty;

    // Dates
    final created = _parseDate(current['created_at']) ?? DateTime.now();
    final periodFrom = created.subtract(const Duration(days: 30));
    final dueDate = created.add(const Duration(days: 15));
    final penaltyDate = dueDate.add(const Duration(days: 1));
    final disconnectionDate = dueDate.add(const Duration(days: 7));

    // 6-month consumption history
    final List<dynamic> prevConsumptionList =
        widget.bill['previousConsumption'] ?? [];

    List<String> months = prevConsumptionList.isNotEmpty
        ? prevConsumptionList.map((e) => e['month']?.toString() ?? '').toList()
        : ["Dec", "Nov", "Oct", "Sep", "Aug", "Jul"];

    Map<String, String> monthValues = {};
    for (var item in prevConsumptionList) {
      final month = item['month']?.toString() ?? '';
      final value = item['value']?.toString() ?? 'NA';
      monthValues[month] = value == '0' || value.isEmpty ? 'NA' : value;
    }

    if (months.length < 6) {
      months = ["Dec", "Nov", "Oct", "Sep", "Aug", "Jul"];
      monthValues = {for (var m in months) m: 'NA'};
    }

    // High consumption
    final isHighConsumption = current['isHighConsumption'] == true ||
        reading['isHighConsumption'] == true;
    final highConsumptionNote = current['high_consumption_note']?.toString() ??
        reading['high_consumption_note']?.toString() ??
        '';

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.primary,
        title: Text(
          'Bill ${widget.referenceNo}',
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
        ),
        centerTitle: true,
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          // Calculate responsive width - use 90% of screen width, max 450, min 300
          final screenWidth = constraints.maxWidth;
          final containerWidth = (screenWidth * 0.9).clamp(300.0, 450.0);

          return SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // --- TOP BUTTONS ---
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  alignment: WrapAlignment.center,
                  children: [
                    _btn("Go Back", () => Navigator.pop(context),
                        outline: true),
                    _btn("Re Read", () => _reRead(context)),
                    _btn("Print Bill", () => _printBill(context)),
                  ],
                ),

                const SizedBox(height: 20),

                // ------------------------------------------------------------------
                // PRINTABLE SOA WITH MERCHANT-SPECIFIC BRANDING
                // ------------------------------------------------------------------
                RepaintBoundary(
                  key: printKey,
                  child: Center(
                    child: Container(
                      width: containerWidth,
                      constraints: BoxConstraints(
                        minWidth: 300,
                        maxWidth: 450,
                      ),
                      padding: EdgeInsets.all(
                        containerWidth < 350 ? 15 : 25,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(5),
                        boxShadow: const [
                          BoxShadow(blurRadius: 10, color: Colors.black12),
                        ],
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // ================ HEADER (MERCHANT-SPECIFIC) ================
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Image.asset(
                                merchant['logo_asset'] ??
                                    'assets/images/client-sta.png',
                                width: containerWidth < 350 ? 70 : 90,
                                errorBuilder: (_, __, ___) => Container(
                                  width: containerWidth < 350 ? 70 : 90,
                                  height: containerWidth < 350 ? 70 : 90,
                                  color: Colors.grey[200],
                                  child: Icon(
                                    Icons.water_drop,
                                    size: containerWidth < 350 ? 35 : 40,
                                  ),
                                ),
                              ),
                              SizedBox(width: containerWidth < 350 ? 10 : 15),
                              Flexible(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      merchant['tagline'] ??
                                          'Republic of the Philippines',
                                      style: TextStyle(
                                        fontSize: containerWidth < 350 ? 9 : 10,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    Text(
                                      merchant['name'] ?? 'Water District',
                                      style: TextStyle(
                                        fontSize:
                                            containerWidth < 350 ? 12 : 14,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    Text(
                                      merchant['address'] ?? '',
                                      style: TextStyle(
                                        fontSize:
                                            containerWidth < 350 ? 10 : 11,
                                      ),
                                    ),
                                    Text(
                                      'Facebook Page: ${merchant['facebook_page'] ?? ''}',
                                      style: TextStyle(
                                        fontSize:
                                            containerWidth < 350 ? 10 : 11,
                                      ),
                                    ),
                                    Text(
                                      'Cell No. ${merchant['cell_numbers'] ?? ''}',
                                      style: TextStyle(
                                        fontSize:
                                            containerWidth < 350 ? 10 : 11,
                                      ),
                                    ),
                                    Text(
                                      'TIN ${merchant['tin'] ?? ''}',
                                      style: TextStyle(
                                        fontSize:
                                            containerWidth < 350 ? 10 : 11,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),

                          const SizedBox(height: 10),

                          // ================ TITLE ================
                          const Text(
                            'Statement of Account',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                            ),
                          ),

                          _dashLine(),

                          // ================ ACCOUNT INFO ================
                          Align(
                            alignment: Alignment.centerLeft,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    const Text(
                                      'Account No. ',
                                      style: TextStyle(
                                          fontSize: 18,
                                          fontWeight: FontWeight.w600),
                                    ),
                                    Text(
                                      client['account_no'] ?? '',
                                      style: const TextStyle(
                                          fontSize: 18,
                                          fontWeight: FontWeight.w600),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  (client['name'] ?? '')
                                      .toString()
                                      .toUpperCase(),
                                  style: const TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w600),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  client['address'] ?? '',
                                  style: const TextStyle(fontSize: 14),
                                ),
                                const SizedBox(height: 4),
                                Row(
                                  children: [
                                    const Text('Meter No: ',
                                        style: TextStyle(fontSize: 17)),
                                    Text(client['meter_serial_no'] ?? '',
                                        style: const TextStyle(fontSize: 17)),
                                  ],
                                ),
                              ],
                            ),
                          ),

                          // ================ CURRENT BILLING INFO ================
                          _sectionTitle("Current Billing Info"),

                          _row("Bill Date", _fmtDate.format(created)),
                          _row("Period",
                              "${_fmtDate.format(periodFrom)} TO ${_fmtDate.format(created)}"),
                          _row("Due Date", _fmtDate.format(dueDate)),
                          _row("Disconnection Date",
                              _fmtDate.format(disconnectionDate)),

                          _dashLine(),

                          // ================ READINGS ================
                          _row("Previous Reading", prev),
                          _row("Present Reading", pres),

                          const SizedBox(height: 5),

                          _rowBold("Cub. M Used", cons.toString()),

                          _dashLine(),

                          // ================ CHARGES ================
                          _row("Basic Charge", _nf.format(basic)),

                          for (var d in discounts)
                            _row(d['name'], "- (${_nf.format(d['amount'])})"),

                          // Franchise Tax (Morong specific)
                          if (franchiseTax > 0)
                            _row("Franchise Tax",
                                "+ (${_nf.format(franchiseTax)})"),

                          if (arrears > 0)
                            _row("Arrears:", _nf.format(arrears)),

                          _dashLine(),

                          // ================ CURRENT BILLING ================
                          _rowBold("Current Billing:",
                              _nf.format(basic - totalDiscount + franchiseTax)),

                          _dashLine(),

                          // ================ AMOUNT DUE ================
                          _rowBold("Amount Due:", _nf.format(amountDue)),

                          const SizedBox(height: 5),
                          _row("Payment After Due Date", ""),
                          _row("Penalty Date:", _fmtDate.format(penaltyDate)),
                          _row("Penalty Amt:", _nf.format(penalty)),

                          _rowBold(
                              "Amount After Due:", _nf.format(amountAfterDue)),

                          _dashLine(),
                          _dashLine(),

                          // ================ 6 MONTHS HISTORY ================
                          const Text(
                            "6 months Consumption History",
                            style: TextStyle(
                                fontSize: 11, fontWeight: FontWeight.bold),
                          ),

                          const SizedBox(height: 6),

                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: months.take(6).map((m) {
                              return Text(m.toString(),
                                  style: const TextStyle(fontSize: 11));
                            }).toList(),
                          ),

                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: months.take(6).map((m) {
                              return Text(
                                monthValues[m] ?? 'NA',
                                style: const TextStyle(fontSize: 11),
                              );
                            }).toList(),
                          ),

                          _dashLine(),

                          // ================ WARNING ================
                          const Text(
                            "Two (2) months of non-payment of bills mean AUTOMATIC DISCONNECTION",
                            style: TextStyle(
                                fontSize: 10, fontWeight: FontWeight.bold),
                            textAlign: TextAlign.center,
                          ),

                          _dashLine(),

                          // ================ BILL INFO ================
                          _row("Bill No:", widget.referenceNo),
                          _row("Meter Reader", widget.meterReaderName),
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text("TIME STAMP:",
                                    style: const TextStyle(fontSize: 12)),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    _fmtTimeStamp
                                        .format(DateTime.now())
                                        .toUpperCase(),
                                    style: const TextStyle(fontSize: 12),
                                    textAlign: TextAlign.right,
                                  ),
                                ),
                              ],
                            ),
                          ),

                          _dashLine(),

                          // ================ QR + PAY NOW ================
                          Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              const Spacer(),
                              QrImageView(
                                data: widget.qrUrl.isNotEmpty
                                    ? widget.qrUrl
                                    : 'OFFLINE_${widget.referenceNo}',
                                size: 108,
                              ),
                              const SizedBox(width: 35),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: const [
                                  Text(
                                    'Pay Now',
                                    style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.bold),
                                  ),
                                  SizedBox(height: 2),
                                  Text("1. Scan the QR code.",
                                      style: TextStyle(fontSize: 9)),
                                  Text("2. Choose a merchant.",
                                      style: TextStyle(fontSize: 9)),
                                  Text("3. Pay the total amount due.",
                                      style: TextStyle(fontSize: 9)),
                                  Text("4. Keep your receipt.",
                                      style: TextStyle(fontSize: 9)),
                                ],
                              ),
                            ],
                          ),

                          // ================ REMARKS ================
                          if (isHighConsumption) ...[
                            const SizedBox(height: 15),
                            Text(
                              "REMARKS: HIGH CONSUMPTION",
                              style: TextStyle(
                                color: Colors.red[700],
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                                fontStyle: FontStyle.italic,
                              ),
                              textAlign: TextAlign.center,
                            ),
                            if (highConsumptionNote.isNotEmpty)
                              Text(
                                "Note: $highConsumptionNote",
                                style: const TextStyle(
                                    fontSize: 11, fontWeight: FontWeight.bold),
                                textAlign: TextAlign.center,
                              ),
                          ],

                          const SizedBox(height: 20),

                          // ================ FOOTER ================
                          Container(
                            width: double.infinity,
                            color: Colors.black,
                            padding: const EdgeInsets.all(8),
                            child: const Center(
                              child: Text(
                                "This is NOT valid as Official Receipt",
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),

                          const SizedBox(height: 20),
                        ],
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 40),
              ],
            ),
          );
        },
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // HELPER WIDGETS
  // ---------------------------------------------------------------------------

  Widget _dashLine() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final dashWidth = 10.0;
          final dashSpace = 5.0;
          final dashCount =
              (constraints.maxWidth / (dashWidth + dashSpace)).floor();

          return Row(
            mainAxisAlignment: MainAxisAlignment.start,
            children: List.generate(dashCount, (_) {
              return Container(
                width: dashWidth,
                height: 1,
                color: Colors.black,
                margin: EdgeInsets.only(right: dashSpace),
              );
            }),
          );
        },
      ),
    );
  }

  Widget _row(String left, String right) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(left.toUpperCase(), style: const TextStyle(fontSize: 12)),
          Text(right.toUpperCase(), style: const TextStyle(fontSize: 12)),
        ],
      ),
    );
  }

  Widget _rowBold(String left, String right) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            left.toUpperCase(),
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          Text(
            right.toUpperCase(),
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
        ],
      ),
    );
  }

  Widget _sectionTitle(String t) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Stack(
          alignment: Alignment.center,
          children: [
            _dashLine(),
            Container(
              color: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Text(
                t,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      );

  Widget _btn(String label, VoidCallback onTap, {bool outline = false}) =>
      ElevatedButton(
        onPressed: onTap,
        style: ElevatedButton.styleFrom(
          backgroundColor: outline ? Colors.white : AppColors.primary,
          foregroundColor: outline ? AppColors.primary : Colors.white,
          side: outline
              ? const BorderSide(color: AppColors.primary, width: 1.6)
              : BorderSide.none,
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 12),
        ),
        child: Text(
          label.toUpperCase(),
          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
        ),
      );
}
