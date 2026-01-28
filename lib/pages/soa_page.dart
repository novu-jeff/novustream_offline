import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:qr_flutter/qr_flutter.dart';

class SOAPage extends StatefulWidget {
  final Map<String, dynamic> bill; // FULL bill object
  final String qrUrl; // QR URL (plain or encrypted)
  final String referenceNo;

  const SOAPage({
    super.key,
    required this.bill,
    required this.qrUrl,
    required this.referenceNo,
  });

  @override
  _SOAPageState createState() => _SOAPageState();
}

class _SOAPageState extends State<SOAPage> {
  late Map cur; // current_bill
  late Map client; // client
  late String qrValue;
  bool isPaid = false;

  final nf = NumberFormat('#,##0.00'); // Global formatter

  @override
  void initState() {
    super.initState();
    _prepare();
  }

  void _prepare() {
    final bill = widget.bill;

    cur = bill['current_bill'] ?? {};
    client = bill['client'] ?? {};

    qrValue = widget.qrUrl;
    isPaid = cur['isPaid'] == true;
  }

  // ============================================================
  // ✔ SAFE Number Converter
  // ============================================================

  double toDouble(dynamic value) {
    if (value == null) return 0;
    if (value is num) return value.toDouble();
    return double.tryParse(value.toString().replaceAll(",", "")) ?? 0;
  }

  // ============================================================
  // TOP BUTTONS
  // ============================================================

  Widget _topButtons() {
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      alignment: WrapAlignment.center,
      children: [
        _btn(
            label: "Go Back",
            onTap: () => Navigator.pop(context),
            outlined: true),
        if (!isPaid) _btn(label: "Download", onTap: _downloadPdf),
        if (!isPaid) _btn(label: "Re-Read", onTap: _reRead),
        if (!isPaid) _btn(label: "Print Bill", onTap: _printBill),
      ],
    );
  }

  Widget _btn({
    required String label,
    required VoidCallback onTap,
    bool outlined = false,
  }) {
    return ElevatedButton(
      onPressed: onTap,
      style: ElevatedButton.styleFrom(
        backgroundColor: outlined ? Colors.white : const Color(0xFF32667e),
        foregroundColor: outlined ? const Color(0xFF32667e) : Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 12),
        side: outlined
            ? const BorderSide(color: Color(0xFF32667e), width: 1.6)
            : BorderSide.none,
      ),
      child: Text(label.toUpperCase(),
          style: const TextStyle(fontWeight: FontWeight.bold)),
    );
  }

  // ============================================================
  // ACTIONS
  // ============================================================

  void _downloadPdf() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text("PDF generation soon")),
    );
  }

  void _reRead() {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text("Re-read triggered for ${widget.referenceNo}")),
    );
  }

  void _printBill() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text("Thermal printing coming next")),
    );
  }

  // ============================================================
  // MAIN BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[100],
      appBar: AppBar(
        backgroundColor: const Color(0xFF32667e),
        title: Text("Print Bill ${widget.referenceNo}"),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: 20),
        child: Column(
          children: [
            _topButtons(),
            const SizedBox(height: 20),

            // =====================================================
            // MAIN BILL CARD
            // =====================================================
            Center(
              child: Container(
                width: 450,
                padding: const EdgeInsets.all(25),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(6),
                  boxShadow: const [
                    BoxShadow(
                        blurRadius: 6, spreadRadius: 2, color: Colors.black12)
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    _header(),
                    const SizedBox(height: 14),
                    const Text("STATEMENT OF ACCOUNT",
                        style: TextStyle(
                            fontSize: 22, fontWeight: FontWeight.w700)),
                    const Divider(height: 30),
                    _accountInfo(),
                    const SizedBox(height: 20),
                    _currentBillingInfo(),
                    const Divider(height: 30),
                    _readingsSection(),
                    const Divider(height: 30),
                    _totalsSection(),
                    const Divider(height: 30),
                    _qrAndPayNow(),
                    const SizedBox(height: 25),
                    _footerBar(),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // SECTIONS
  // ============================================================

  Widget _header() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Image.asset('assets/images/client-sta.png', width: 90),
        const SizedBox(width: 12),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: const [
            Text('Republic of the Philippines',
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
            Text('Morong Bataan Water District',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
            Text('Poblacion, Morong, Bataan', style: TextStyle(fontSize: 12)),
            Text('Cell: 0917-103-2421 | 0917-104-7196',
                style: TextStyle(fontSize: 12)),
            Text('TIN 261-304-832-000 Non VAT', style: TextStyle(fontSize: 12)),
          ],
        ),
      ],
    );
  }

  Widget _accountInfo() {
    return Align(
      alignment: Alignment.centerLeft,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text("Account No.",
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
          Text(client['account_no'] ?? '',
              style:
                  const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
          Text(client['name'] ?? '',
              style:
                  const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
          Text(client['address'] ?? '', style: const TextStyle(fontSize: 15)),
        ],
      ),
    );
  }

  Widget _currentBillingInfo() {
    return Column(
      children: [
        const Text("Current Billing Info",
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
        const SizedBox(height: 6),
        _row("Bill Date", _fmt(cur['created_at'])),
        _row("Period",
            "${_fmt(cur['bill_period_from'])} TO ${_fmt(cur['bill_period_to'])}"),
        _row("Due Date", _fmt(cur['due_date'])),
        _row("Disconnection Date", _fmtDatePlus(cur['due_date'], days: 7)),
      ],
    );
  }

  Widget _readingsSection() {
    final r = cur['reading'] ?? {};
    return Column(
      children: [
        _row("Previous Reading", r['previous_reading']?.toString() ?? "N/A"),
        _row("Present Reading", r['present_reading']?.toString() ?? "0"),
        const SizedBox(height: 8),
        _rowBig("Cub. M Used", r['consumption']?.toString() ?? "0"),
      ],
    );
  }

  Widget _totalsSection() {
    return Column(
      children: [
        _rowBig("Current Billing:", nf.format(toDouble(cur['total']))),
        if (toDouble(cur['previous_unpaid']) != 0)
          _row("Arrears:", nf.format(toDouble(cur['previous_unpaid']))),
      ],
    );
  }

  Widget _qrAndPayNow() {
    return Row(
      children: [
        Expanded(
          child: Center(
            child: QrImageView(
              data: qrValue,
              version: QrVersions.auto,
              size: 140,
            ),
          ),
        ),
        const SizedBox(width: 18),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: const [
              Text("Pay Now", style: TextStyle(fontWeight: FontWeight.bold)),
              Text("1. Scan the QR code."),
              Text("2. Choose merchant on NovuPay."),
              Text("3. Pay total amount due."),
              Text("4. Keep your receipt."),
            ],
          ),
        ),
      ],
    );
  }

  Widget _footerBar() {
    return Container(
      width: double.infinity,
      color: Colors.black,
      padding: const EdgeInsets.all(8),
      child: const Center(
        child: Text(
          "This is NOT valid as Official Receipt",
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
      ),
    );
  }

  // ============================================================
  // HELPERS
  // ============================================================

  Widget _row(String left, String right) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(left),
          Text(right),
        ],
      ),
    );
  }

  Widget _rowBig(String left, String right) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(left,
              style:
                  const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          Text(right,
              style:
                  const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
        ],
      ),
    );
  }

  String _fmt(dynamic iso) {
    if (iso == null) return "";
    try {
      return DateFormat("MM/dd/yyyy").format(DateTime.parse(iso.toString()));
    } catch (_) {
      return "";
    }
  }

  String _fmtDatePlus(dynamic iso, {int days = 1}) {
    if (iso == null) return "";
    try {
      final dt = DateTime.parse(iso.toString()).add(Duration(days: days));
      return DateFormat("MM/dd/yyyy").format(dt);
    } catch (_) {
      return "";
    }
  }
}
