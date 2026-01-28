import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../database/db_helper.dart';
import '../services/starita_service.dart';
import '../theme/app_theme.dart';
import 'soa_page_html_clone.dart';

class ReadingPage extends StatefulWidget {
  final String merchant;
  final String userId;
  final List<String> allowedZones;

  const ReadingPage({
    super.key,
    required this.merchant,
    required this.userId,
    required this.allowedZones,
  });

  @override
  State<ReadingPage> createState() => _ReadingPageState();
}

class _ReadingPageState extends State<ReadingPage> {
  final TextEditingController _searchCtrl = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final FocusNode _searchFocus = FocusNode();

  List<Map<String, dynamic>> accounts = [];
  List<Map<String, dynamic>> filtered = [];
  bool loading = true;
  String? selectedZone;
  List<String> zones = [];
  String filterRead = "unread";

  // Stats
  int totalAccounts = 0;
  int readCount = 0;
  int unreadCount = 0;
  int rereadCount = 0;

  @override
  void initState() {
    super.initState();
    loadAccounts();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _scrollController.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  Future<void> loadAccounts() async {
    setState(() => loading = true);

    final db = await DBHelper.db;
    final allowedZones = widget.allowedZones;

    final rows = await db.query(
      "accounts",
      where: allowedZones.contains("ALL")
          ? null
          : "zone IN (${List.filled(allowedZones.length, '?').join(',')})",
      whereArgs: allowedZones.contains("ALL") ? [] : allowedZones,
      orderBy: "sequence_no ASC, account_no ASC",
    );

    // Extract unique zones
    final zoneSet = rows.map((e) => e['zone'].toString()).toSet().toList();
    zoneSet.sort();

    // Calculate stats
    final read = rows.where((a) => a['is_read'] == 1 && a['is_reread'] == 0);
    final unread = rows.where((a) => a['is_read'] == 0);
    final reread = rows.where((a) => a['is_reread'] == 1);

    setState(() {
      accounts = rows;
      zones = zoneSet;
      totalAccounts = rows.length;
      readCount = read.length;
      unreadCount = unread.length;
      rereadCount = reread.length;
      loading = false;
    });

    _applyFilter();
  }

  void _applyFilter() {
    final query = _searchCtrl.text.toLowerCase();

    setState(() {
      filtered = accounts.where((acc) {
        // Search filter
        final matchesSearch = query.isEmpty ||
            acc['name'].toString().toLowerCase().contains(query) ||
            acc['account_no'].toString().toLowerCase().contains(query) ||
            acc['meter_serial_no'].toString().toLowerCase().contains(query);

        // Zone filter
        final matchesZone =
            selectedZone == null || acc['zone'] == selectedZone;

        // Read status filter
        final isRead = acc['is_read'] == 1 && acc['is_reread'] == 0;
        final isReread = acc['is_reread'] == 1;
        final isUnread = acc['is_read'] == 0;

        bool matchesReadStatus;
        switch (filterRead) {
          case "read":
            matchesReadStatus = isRead;
            break;
          case "unread":
            matchesReadStatus = isUnread || isReread; // Show reread with unread
            break;
          case "reread":
            matchesReadStatus = isReread;
            break;
          default:
            matchesReadStatus = true;
        }

        return matchesSearch && matchesZone && matchesReadStatus;
      }).toList();

      // Sort: sequence_no first (primary priority), then read status, then account_no
      filtered.sort((a, b) {
        // First priority: sequence_no
        final aSeq = a['sequence_no'] as int? ?? 0;
        final bSeq = b['sequence_no'] as int? ?? 0;
        if (aSeq != bSeq) return aSeq.compareTo(bSeq);

        // Second priority: Reread status (reread first)
        final aReread = a['is_reread'] == 1 ? 0 : 1;
        final bReread = b['is_reread'] == 1 ? 0 : 1;
        if (aReread != bReread) return aReread - bReread;

        // Third priority: Read status (unread first)
        final aRead = a['is_read'] == 1 ? 1 : 0;
        final bRead = b['is_read'] == 1 ? 1 : 0;
        if (aRead != bRead) return aRead - bRead;

        // Final fallback: account_no
        final aAcc = a['account_no']?.toString() ?? '';
        final bAcc = b['account_no']?.toString() ?? '';
        return aAcc.compareTo(bAcc);
      });
    });
  }

  void _openReadingModal(Map<String, dynamic> acc) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ReadingModal(
        acc: acc,
        merchant: widget.merchant,
        userId: widget.userId,
        onComplete: (accountNo) {
          loadAccounts();
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.primary,
        title: const Text("Meter Reading"),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: loadAccounts,
          ),
        ],
      ),
      body: loading
          ? const Center(
              child: CircularProgressIndicator(color: AppColors.primary))
          : Column(
              children: [
                // Stats Bar
                _buildStatsBar(),

                // Quick Filters
                _buildQuickFilters(),

                // Search & Zone Filter
                _buildSearchBar(),

                // Results count
                _buildResultsHeader(),

                // Accounts List
                Expanded(
                  child: filtered.isEmpty
                      ? _buildEmptyState()
                      : _buildAccountsList(),
                ),
              ],
            ),
    );
  }

  Widget _buildStatsBar() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(
          bottom: BorderSide(color: AppColors.divider),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          _statItem("Total", totalAccounts, AppColors.primary),
          _statItem("Read", readCount, AppColors.success),
          _statItem("Unread", unreadCount, AppColors.error),
          _statItem("Re-read", rereadCount, AppColors.warning),
        ],
      ),
    );
  }

  Widget _statItem(String label, int count, Color color) {
    final percentage =
        totalAccounts > 0 ? ((count / totalAccounts) * 100).toInt() : 0;

    return Expanded(
      child: InkWell(
        onTap: () {
          setState(() {
            if (label == "Read") {
              filterRead = "read";
            } else if (label == "Unread") {
              filterRead = "unread";
            } else if (label == "Re-read") {
              filterRead = "reread";
            } else {
              filterRead = "all";
            }
          });
          _applyFilter();
        },
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 4),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: color.withOpacity(
                filterRead == label.toLowerCase() ? 0.15 : 0.05),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: filterRead == label.toLowerCase()
                  ? color
                  : color.withOpacity(0.2),
              width: filterRead == label.toLowerCase() ? 2 : 1,
            ),
          ),
          child: Column(
            children: [
              Text(
                count.toString(),
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: color,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  color: color,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (label != "Total")
                Text(
                  "$percentage%",
                  style: TextStyle(
                    fontSize: 10,
                    color: color.withOpacity(0.7),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildQuickFilters() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            _filterChip("All", "all"),
            _filterChip("Unread", "unread"),
            _filterChip("Read", "read"),
            _filterChip("Re-read", "reread"),
          ],
        ),
      ),
    );
  }

  Widget _filterChip(String label, String value) {
    final isSelected = filterRead == value;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: FilterChip(
        label: Text(label),
        selected: isSelected,
        onSelected: (_) {
          setState(() => filterRead = value);
          _applyFilter();
        },
        backgroundColor: AppColors.surface,
        selectedColor: AppColors.primary.withOpacity(0.15),
        checkmarkColor: AppColors.primary,
        labelStyle: TextStyle(
          color: isSelected ? AppColors.primary : AppColors.textSecondary,
          fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(
            color: isSelected ? AppColors.primary : AppColors.divider,
          ),
        ),
      ),
    );
  }

  Widget _buildSearchBar() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        children: [
          // Search field
          Expanded(
            flex: 3,
            child: TextField(
              controller: _searchCtrl,
              focusNode: _searchFocus,
              onChanged: (_) => _applyFilter(),
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: "Search name, account, meter...",
                prefixIcon:
                    const Icon(Icons.search, color: AppColors.textSecondary),
                suffixIcon: _searchCtrl.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear, size: 20),
                        onPressed: () {
                          _searchCtrl.clear();
                          _applyFilter();
                        },
                      )
                    : null,
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
              ),
            ),
          ),

          const SizedBox(width: 10),

          // Zone dropdown
          Expanded(
            flex: 2,
            child: DropdownButtonFormField<String>(
              value: selectedZone,
              isExpanded: true,
              decoration: const InputDecoration(
                contentPadding: EdgeInsets.symmetric(horizontal: 12),
              ),
              hint: const Text("Zone", style: TextStyle(fontSize: 14)),
              items: [
                const DropdownMenuItem(value: null, child: Text("All Zones")),
                ...zones.map(
                    (z) => DropdownMenuItem(value: z, child: Text("Zone $z"))),
              ],
              onChanged: (v) {
                setState(() => selectedZone = v);
                _applyFilter();
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildResultsHeader() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      color: AppColors.primaryLight.withOpacity(0.05),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            "${filtered.length} accounts found",
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.textSecondary,
              fontWeight: FontWeight.w500,
            ),
          ),
          Text(
            "Tap to record reading",
            style: TextStyle(
              fontSize: 11,
              color: AppColors.textMuted,
              fontStyle: FontStyle.italic,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAccountsList() {
    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      itemCount: filtered.length,
      itemBuilder: (_, i) => _buildAccountCard(filtered[i]),
    );
  }

  Widget _buildAccountCard(Map<String, dynamic> acc) {
    final isRead = acc['is_read'] == 1 && acc['is_reread'] == 0;
    final isReread = acc['is_reread'] == 1;

    Color statusColor;
    String statusLabel;
    IconData statusIcon;

    if (isReread) {
      statusColor = AppColors.warning;
      statusLabel = "Re-read";
      statusIcon = Icons.refresh;
    } else if (isRead) {
      statusColor = AppColors.success;
      statusLabel = "Completed";
      statusIcon = Icons.check_circle;
    } else {
      statusColor = AppColors.error;
      statusLabel = "Pending";
      statusIcon = Icons.pending;
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        onTap: isRead ? null : () => _openReadingModal(acc),
        borderRadius: BorderRadius.circular(12),
        child: Opacity(
          opacity: isRead ? 0.6 : 1.0,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                // Status indicator
                Container(
                  width: 50,
                  height: 50,
                  decoration: BoxDecoration(
                    color: statusColor.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    statusIcon,
                    color: statusColor,
                    size: 24,
                  ),
                ),

                const SizedBox(width: 14),

                // Account details
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        acc['name'] ?? 'N/A',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color:
                              isRead ? AppColors.textMuted : AppColors.textPrimary,
                          decoration: isRead ? TextDecoration.lineThrough : null,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      // Account number
                      Row(
                        children: [
                          Icon(
                            Icons.tag,
                            size: 12,
                            color: AppColors.textMuted,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            acc['account_no'] ?? '',
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      // Meter serial number
                      Row(
                        children: [
                          Icon(
                            Icons.speed,
                            size: 12,
                            color: AppColors.textMuted,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            acc['meter_serial_no'] ?? '',
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: AppColors.primary.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              "Zone ${acc['zone']}",
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                color: AppColors.primary,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            "Prev: ${acc['previous_reading'] ?? 0}",
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.textMuted,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                // Status badge & arrow
                Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: statusColor.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        statusLabel,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: statusColor,
                        ),
                      ),
                    ),
                    if (!isRead) ...[
                      const SizedBox(height: 8),
                      Icon(
                        Icons.chevron_right,
                        color: AppColors.textMuted,
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.search_off,
            size: 64,
            color: AppColors.textMuted.withOpacity(0.5),
          ),
          const SizedBox(height: 16),
          const Text(
            "No accounts found",
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            "Try adjusting your search or filters",
            style: TextStyle(
              fontSize: 13,
              color: AppColors.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// READING MODAL - Streamlined for fast input
// =============================================================================

class ReadingModal extends StatefulWidget {
  final Map acc;
  final String merchant;
  final String userId;
  final Function(String) onComplete;

  const ReadingModal({
    super.key,
    required this.acc,
    required this.merchant,
    required this.userId,
    required this.onComplete,
  });

  @override
  State<ReadingModal> createState() => _ReadingModalState();
}

class _ReadingModalState extends State<ReadingModal> {
  late TextEditingController presentCtrl;
  late TextEditingController noteCtrl;
  late FocusNode presentFocus;

  int previousReading = 0;
  int presentReading = 0;
  int consumption = 0;
  bool highConsumption = false;
  bool processing = false;

  @override
  void initState() {
    super.initState();
    previousReading =
        int.tryParse(widget.acc['previous_reading'].toString()) ?? 0;
    presentCtrl = TextEditingController();
    noteCtrl = TextEditingController();
    presentFocus = FocusNode();

    // Auto-focus the input field for quick entry
    WidgetsBinding.instance.addPostFrameCallback((_) {
      presentFocus.requestFocus();
    });
  }

  @override
  void dispose() {
    presentCtrl.dispose();
    noteCtrl.dispose();
    presentFocus.dispose();
    super.dispose();
  }

  void computeConsumption() {
    final pr = int.tryParse(presentCtrl.text) ?? 0;
    setState(() {
      presentReading = pr;
      consumption = (pr - previousReading).clamp(0, 999999);
    });
  }

  Future<void> _proceed() async {
    if (processing) return;

    final isReread = widget.acc['is_reread'] == 1;

    // Validation
    if (presentCtrl.text.isEmpty) {
      _showError("Please enter the present reading");
      return;
    }

    if (!isReread && presentReading < previousReading) {
      _showError("Present reading must be >= previous reading ($previousReading)");
      return;
    }

    setState(() => processing = true);

    try {
      final result = await StaritaService.createOfflineReading(
        merchant: widget.merchant,
        userId: widget.userId,
        accountNo: widget.acc['account_no'],
        previousReading: previousReading,
        presentReading: presentReading,
        isHighConsumption: highConsumption ? 1 : 0,
        highConsumptionNote: noteCtrl.text,
        payorName: widget.acc['name'] ?? '',
        payorEmail: "",
      );

      // Update account status
      final db = await DBHelper.db;
      await db.update(
        "accounts",
        {
          "is_read": 1,
          "is_reread": 0, // Reset reread flag
          "previous_reading": presentReading, // Update for next reading
        },
        where: "account_no = ?",
        whereArgs: [widget.acc['account_no']],
      );

      // Close modal
      Navigator.pop(context);

      // Callback to refresh list
      widget.onComplete(widget.acc['account_no']);

      // Open SOA page
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => SOAPageHtmlClone(
            bill: result['bill'],
            qrUrl: result['qr_url'],
            referenceNo: result['reference_no'],
          ),
        ),
      );
    } catch (e) {
      _showError("Error saving reading: $e");
      setState(() => processing = false);
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: AppColors.error,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isReread = widget.acc['is_reread'] == 1;

    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Drag handle
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.divider,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),

              const SizedBox(height: 16),

              // Header with reread badge
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.acc['name'] ?? 'N/A',
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          widget.acc['account_no'] ?? '',
                          style: const TextStyle(
                            fontSize: 14,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (isReread)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: AppColors.warning.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: AppColors.warning),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: const [
                          Icon(Icons.refresh,
                              size: 16, color: AppColors.warning),
                          SizedBox(width: 4),
                          Text(
                            "RE-READ",
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: AppColors.warning,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),

              const SizedBox(height: 20),

              // Readings display
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.background,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  children: [
                    // Previous reading (read-only)
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          "Previous Reading",
                          style: TextStyle(
                            fontSize: 14,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 8),
                          decoration: BoxDecoration(
                            color: AppColors.surface,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: AppColors.divider),
                          ),
                          child: Text(
                            previousReading.toString(),
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 16),

                    // Present reading input (large, focused)
                    TextField(
                      controller: presentCtrl,
                      focusNode: presentFocus,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      style: const TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.bold,
                        color: AppColors.primary,
                      ),
                      textAlign: TextAlign.center,
                      decoration: InputDecoration(
                        labelText: "PRESENT READING",
                        labelStyle: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textSecondary,
                        ),
                        filled: true,
                        fillColor: AppColors.primary.withOpacity(0.05),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(
                              color: AppColors.primary, width: 2),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(
                              color: AppColors.primary.withOpacity(0.3)),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(
                              color: AppColors.primary, width: 2),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                            vertical: 20, horizontal: 16),
                      ),
                      onChanged: (_) => computeConsumption(),
                      onSubmitted: (_) => _proceed(),
                    ),

                    const SizedBox(height: 16),

                    // Consumption display (prominent)
                    Container(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      decoration: BoxDecoration(
                        color: consumption > 0
                            ? AppColors.secondary.withOpacity(0.1)
                            : AppColors.surface,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: consumption > 0
                              ? AppColors.secondary
                              : AppColors.divider,
                          width: consumption > 0 ? 2 : 1,
                        ),
                      ),
                      child: Column(
                        children: [
                          const Text(
                            "CONSUMPTION",
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            "$consumption m³",
                            style: TextStyle(
                              fontSize: 32,
                              fontWeight: FontWeight.bold,
                              color: consumption > 0
                                  ? AppColors.secondary
                                  : AppColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 16),

              // High consumption toggle
              Container(
                decoration: BoxDecoration(
                  color: highConsumption
                      ? AppColors.warning.withOpacity(0.1)
                      : AppColors.background,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color:
                        highConsumption ? AppColors.warning : AppColors.divider,
                  ),
                ),
                child: SwitchListTile(
                  title: Text(
                    "Mark as High Consumption",
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: highConsumption
                          ? AppColors.warning
                          : AppColors.textSecondary,
                    ),
                  ),
                  value: highConsumption,
                  activeColor: AppColors.warning,
                  onChanged: (v) => setState(() => highConsumption = v),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                ),
              ),

              // Note field (if high consumption)
              if (highConsumption) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: noteCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: "Remarks / Notes",
                    hintText: "Enter reason for high consumption...",
                  ),
                ),
              ],

              const SizedBox(height: 24),

              // Submit button (prominent)
              SizedBox(
                height: 56,
                child: ElevatedButton(
                  onPressed: processing ? null : _proceed,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: processing
                      ? const SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        )
                      : const Text(
                          "SAVE & PRINT SOA",
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1,
                          ),
                        ),
                ),
              ),

              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
    );
  }
}
