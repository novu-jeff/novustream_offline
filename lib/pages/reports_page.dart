import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../database/db_helper.dart';
import '../theme/app_theme.dart';
import 'soa_page_html_clone.dart';
import 'dart:convert';

class ReportsPage extends StatefulWidget {
  final List<String> allowedZones;
  final String merchant;

  const ReportsPage({
    super.key,
    required this.allowedZones,
    required this.merchant,
  });

  @override
  State<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends State<ReportsPage> {
  List<Map<String, dynamic>> readings = [];
  List<Map<String, dynamic>> filtered = [];
  List<Map<String, dynamic>> zoneStats = [];
  bool loading = true;

  // Filters
  String? selectedZone;
  String selectedMonth = DateFormat('yyyy-MM').format(DateTime.now());
  String searchQuery = '';
  int entriesPerPage = 50;
  int currentPage = 1;

  final TextEditingController _searchCtrl = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() => loading = true);

    final db = await DBHelper.db;

    // Parse selected month
    final parts = selectedMonth.split('-');
    final year = int.parse(parts[0]);
    final month = int.parse(parts[1]);

    // Build zone filter
    String? zoneFilter;
    List<dynamic> zoneArgs = [];
    if (selectedZone != null && selectedZone != 'all') {
      zoneFilter = "a.zone = ?";
      zoneArgs.add(selectedZone);
    } else if (!widget.allowedZones.contains("ALL")) {
      zoneFilter =
          "a.zone IN (${List.filled(widget.allowedZones.length, '?').join(',')})";
      zoneArgs = widget.allowedZones;
    }

    // Load readings for the selected month
    String sql = '''
      SELECT 
        r.id,
        r.reference_no,
        r.account_no,
        r.previous_reading,
        r.present_reading,
        r.consumption,
        r.is_high_consumption,
        r.high_consumption_note,
        r.amount,
        r.amount_after_due,
        r.timestamp,
        r.soa_json,
        r.synced,
        a.name,
        a.address,
        a.zone,
        a.meter_serial_no
      FROM readings r
      LEFT JOIN accounts a ON r.account_no = a.account_no
      WHERE strftime('%Y', r.timestamp) = ? 
        AND strftime('%m', r.timestamp) = ?
    ''';

    List<dynamic> args = [year.toString(), month.toString().padLeft(2, '0')];

    if (zoneFilter != null) {
      sql += " AND $zoneFilter";
      args.addAll(zoneArgs);
    }

    sql += " ORDER BY r.timestamp DESC";

    final rows = await db.rawQuery(sql, args);

    // Load zone statistics
    final statsSql = '''
      SELECT 
        a.zone,
        COUNT(*) as total_accounts,
        SUM(CASE WHEN a.is_read = 1 THEN 1 ELSE 0 END) as read_count
      FROM accounts a
      ${!widget.allowedZones.contains("ALL") ? "WHERE a.zone IN (${List.filled(widget.allowedZones.length, '?').join(',')})" : ""}
      GROUP BY a.zone
      ORDER BY a.zone
    ''';

    final statsRows = await db.rawQuery(
      statsSql,
      widget.allowedZones.contains("ALL") ? [] : widget.allowedZones,
    );

    setState(() {
      readings = rows;
      zoneStats = statsRows;
      loading = false;
      currentPage = 1;
    });

    _applyFilters();
  }

  void _applyFilters() {
    List<Map<String, dynamic>> result = readings;

    // Apply search filter
    if (searchQuery.isNotEmpty) {
      final query = searchQuery.toLowerCase();
      result = result.where((r) {
        final name = (r['name'] ?? '').toString().toLowerCase();
        final accountNo = (r['account_no'] ?? '').toString().toLowerCase();
        final refNo = (r['reference_no'] ?? '').toString().toLowerCase();
        return name.contains(query) ||
            accountNo.contains(query) ||
            refNo.contains(query);
      }).toList();
    }

    setState(() {
      filtered = result;
    });
  }

  List<Map<String, dynamic>> get paginatedData {
    final start = (currentPage - 1) * entriesPerPage;
    final end = start + entriesPerPage;
    return filtered.sublist(
      start.clamp(0, filtered.length),
      end.clamp(0, filtered.length),
    );
  }

  int get totalPages => (filtered.length / entriesPerPage).ceil();

  void _openReading(Map<String, dynamic> reading) {
    final soaJson = reading['soa_json']?.toString();
    if (soaJson == null || soaJson.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Bill data not available")),
      );
      return;
    }

    try {
      final bill = jsonDecode(soaJson) as Map<String, dynamic>;
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => SOAPageHtmlClone(
            bill: bill,
            qrUrl: '',
            referenceNo: reading['reference_no'] ?? '',
          ),
        ),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Error loading bill: $e")),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.primary,
        title: const Text("Reading Reports"),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadData,
          ),
        ],
      ),
      body: loading
          ? const Center(
              child: CircularProgressIndicator(color: AppColors.primary))
          : Column(
              children: [
                // Zone Stats Cards
                _buildZoneStatsRow(),

                // Filters
                _buildFiltersSection(),

                // Results count
                _buildResultsHeader(),

                // Table/List
                Expanded(
                  child: filtered.isEmpty
                      ? _buildEmptyState()
                      : _buildReadingsList(),
                ),

                // Pagination
                if (filtered.isNotEmpty) _buildPagination(),
              ],
            ),
    );
  }

  Widget _buildZoneStatsRow() {
    return Container(
      color: AppColors.surface,
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(
          children: zoneStats.map((zone) {
            final readCount = zone['read_count'] ?? 0;
            final totalAccounts = zone['total_accounts'] ?? 0;
            final percentage = totalAccounts > 0
                ? ((readCount / totalAccounts) * 100).toInt()
                : 0;

            return Container(
              margin: const EdgeInsets.only(right: 10),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: AppColors.background,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.divider),
              ),
              child: Column(
                children: [
                  Text(
                    "$readCount / $totalAccounts",
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: percentage >= 80
                          ? AppColors.success
                          : percentage >= 50
                              ? AppColors.warning
                              : AppColors.error,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    "Zone ${zone['zone']}",
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.textSecondary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _buildFiltersSection() {
    final uniqueZones =
        zoneStats.map((z) => z['zone'].toString()).toSet().toList();
    uniqueZones.sort();

    return Container(
      color: AppColors.surface,
      padding: const EdgeInsets.all(12),
      child: Column(
        children: [
          Row(
            children: [
              // Entries dropdown
              Expanded(
                flex: 1,
                child: DropdownButtonFormField<int>(
                  value: entriesPerPage,
                  isDense: true,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: "Show",
                    contentPadding:
                        EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    isDense: true,
                  ),
                  style: const TextStyle(fontSize: 12),
                  items: [10, 25, 50, 100, 200]
                      .map((e) =>
                          DropdownMenuItem(value: e, child: Text("$e", style: const TextStyle(fontSize: 12))))
                      .toList(),
                  onChanged: (v) {
                    setState(() {
                      entriesPerPage = v ?? 50;
                      currentPage = 1;
                    });
                  },
                ),
              ),
              const SizedBox(width: 10),

              // Zone dropdown
              Expanded(
                flex: 2,
                child: DropdownButtonFormField<String>(
                  value: selectedZone,
                  isDense: true,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: "Zone",
                    contentPadding:
                        EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    isDense: true,
                  ),
                  style: const TextStyle(fontSize: 12),
                  items: [
                    const DropdownMenuItem(
                        value: null, child: Text("All Zones", style: TextStyle(fontSize: 12))),
                    ...uniqueZones.map((z) =>
                        DropdownMenuItem(value: z, child: Text("Zone $z", style: const TextStyle(fontSize: 12)))),
                  ],
                  onChanged: (v) {
                    setState(() => selectedZone = v);
                    _loadData();
                  },
                ),
              ),
              const SizedBox(width: 10),

              // Month picker
              Expanded(
                flex: 2,
                child: InkWell(
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: DateTime.now(),
                      firstDate: DateTime(2020),
                      lastDate: DateTime.now(),
                      initialDatePickerMode: DatePickerMode.year,
                    );
                    if (picked != null) {
                      setState(() {
                        selectedMonth = DateFormat('yyyy-MM').format(picked);
                      });
                      _loadData();
                    }
                  },
                  child: InputDecorator(
                    decoration: const InputDecoration(
                      labelText: "Month",
                      contentPadding:
                          EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          DateFormat('MMM yyyy').format(
                              DateTime.parse("$selectedMonth-01")),
                          style: const TextStyle(fontSize: 14),
                        ),
                        const Icon(Icons.calendar_month,
                            size: 18, color: AppColors.textSecondary),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Search field
          TextField(
            controller: _searchCtrl,
            onChanged: (v) {
              searchQuery = v;
              _applyFilters();
            },
            decoration: InputDecoration(
              hintText: "Search by name, account no, or reference...",
              prefixIcon:
                  const Icon(Icons.search, color: AppColors.textSecondary),
              suffixIcon: searchQuery.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear, size: 20),
                      onPressed: () {
                        _searchCtrl.clear();
                        searchQuery = '';
                        _applyFilters();
                      },
                    )
                  : null,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildResultsHeader() {
    final start = (currentPage - 1) * entriesPerPage + 1;
    final end = (start + paginatedData.length - 1).clamp(0, filtered.length);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      color: AppColors.primaryLight.withOpacity(0.05),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            "Showing ${filtered.isEmpty ? 0 : start}-$end of ${filtered.length} readings",
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.textSecondary,
              fontWeight: FontWeight.w500,
            ),
          ),
          Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.success.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  "${filtered.where((r) => r['synced'] == 1).length} Synced",
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.success,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.warning.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  "${filtered.where((r) => r['synced'] != 1).length} Pending",
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.warning,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildReadingsList() {
    return ListView.separated(
      controller: _scrollController,
      padding: const EdgeInsets.all(12),
      itemCount: paginatedData.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (_, i) {
        final r = paginatedData[i];
        final synced = r['synced'] == 1;
        final timestamp = DateTime.tryParse(r['timestamp'] ?? '');

        return Card(
          margin: EdgeInsets.zero,
          child: InkWell(
            onTap: () => _openReading(r),
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Header row
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          r['name'] ?? 'N/A',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: synced
                              ? AppColors.success.withOpacity(0.1)
                              : AppColors.warning.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              synced ? Icons.cloud_done : Icons.cloud_off,
                              size: 14,
                              color:
                                  synced ? AppColors.success : AppColors.warning,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              synced ? "Synced" : "Pending",
                              style: TextStyle(
                                fontSize: 11,
                                color: synced
                                    ? AppColors.success
                                    : AppColors.warning,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 8),

                  // Details row
                  Row(
                    children: [
                      _detailChip(Icons.tag, r['account_no'] ?? ''),
                      const SizedBox(width: 10),
                      _detailChip(Icons.receipt_outlined,
                          r['reference_no']?.toString().split('-').last ?? ''),
                    ],
                  ),

                  const SizedBox(height: 10),

                  // Readings row
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.background,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        _readingValue("Previous", r['previous_reading']),
                        Container(
                          width: 1,
                          height: 30,
                          color: AppColors.divider,
                        ),
                        _readingValue("Present", r['present_reading']),
                        Container(
                          width: 1,
                          height: 30,
                          color: AppColors.divider,
                        ),
                        _readingValue(
                          "Consumption",
                          "${r['consumption']} m³",
                          highlight: true,
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 8),

                  // Footer row
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        timestamp != null
                            ? DateFormat('MMM dd, yyyy • h:mm a')
                                .format(timestamp)
                            : '',
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.textMuted,
                        ),
                      ),
                      const Icon(
                        Icons.chevron_right,
                        color: AppColors.textMuted,
                        size: 20,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _detailChip(IconData icon, String text) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: AppColors.textSecondary),
        const SizedBox(width: 4),
        Text(
          text,
          style: const TextStyle(
            fontSize: 12,
            color: AppColors.textSecondary,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }

  Widget _readingValue(String label, dynamic value, {bool highlight = false}) {
    return Column(
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 10,
            color: AppColors.textMuted,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value?.toString() ?? '0',
          style: TextStyle(
            fontSize: highlight ? 16 : 14,
            fontWeight: highlight ? FontWeight.bold : FontWeight.w600,
            color: highlight ? AppColors.primary : AppColors.textPrimary,
          ),
        ),
      ],
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.receipt_long_outlined,
            size: 64,
            color: AppColors.textMuted.withOpacity(0.5),
          ),
          const SizedBox(height: 16),
          const Text(
            "No readings found",
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            "Try adjusting your filters or select a different month",
            style: TextStyle(
              fontSize: 13,
              color: AppColors.textMuted,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPagination() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          IconButton(
            onPressed: currentPage > 1
                ? () => setState(() => currentPage--)
                : null,
            icon: const Icon(Icons.chevron_left),
            color: AppColors.primary,
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              color: AppColors.primary,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              "Page $currentPage of $totalPages",
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
          ),
          IconButton(
            onPressed: currentPage < totalPages
                ? () => setState(() => currentPage++)
                : null,
            icon: const Icon(Icons.chevron_right),
            color: AppColors.primary,
          ),
        ],
      ),
    );
  }
}
