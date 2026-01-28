import 'package:flutter/material.dart';
import '../database/db_helper.dart';
import '../theme/app_theme.dart';
import '../config/merchant_config.dart';
import '../services/sync_service.dart';
import '../services/upload_service.dart';
import 'reading_page.dart';
import 'reports_page.dart';
import 'login_page.dart';

class MainMenuPage extends StatefulWidget {
  final String merchant;
  final String userId;
  final String loggedUserEmail;
  final String userPassword;
  final List<String> allowedZones;

  const MainMenuPage({
    super.key,
    required this.merchant,
    required this.userId,
    required this.loggedUserEmail,
    required this.userPassword,
    required this.allowedZones,
  });

  @override
  State<MainMenuPage> createState() => _MainMenuPageState();
}

class _MainMenuPageState extends State<MainMenuPage> {
  int unreadCount = 0;
  int readCount = 0;
  int totalCount = 0;
  int pendingSyncCount = 0;

  bool _syncing = false;
  double _syncProgress = 0.0;

  bool _uploading = false;
  double _uploadProgress = 0.0;

  late MerchantConfig merchantConfig;

  @override
  void initState() {
    super.initState();
    merchantConfig = MerchantRegistry.get(widget.merchant);
    MerchantContext.set(widget.merchant);
    _loadCounts();
  }

  Future<void> _loadCounts() async {
    final db = await DBHelper.db;

    final unreadRows = await db
        .rawQuery("SELECT COUNT(*) AS total FROM accounts WHERE is_read = 0");
    final readRows = await db.rawQuery(
        "SELECT COUNT(*) AS total FROM accounts WHERE is_read = 1 AND is_reread = 0");
    final totalRows =
        await db.rawQuery("SELECT COUNT(*) AS total FROM accounts");
    final pendingRows = await db
        .rawQuery("SELECT COUNT(*) AS total FROM readings WHERE synced = 0");

    if (mounted) {
      setState(() {
        unreadCount = unreadRows.first["total"] as int;
        readCount = readRows.first["total"] as int;
        totalCount = totalRows.first["total"] as int;
        pendingSyncCount = pendingRows.first["total"] as int;
      });
    }
  }

  Future<bool> _showPasswordConfirmation(
      {String title = "Confirm",
      String description = "Please enter your password to proceed:"}) async {
    final passwordController = TextEditingController();
    bool obscurePassword = true;
    String? errorMessage;

    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              title: Row(
                children: [
                  Icon(
                    Icons.lock_outline,
                    color: AppColors.primary,
                    size: 24,
                  ),
                  const SizedBox(width: 12),
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    description,
                    style: const TextStyle(fontSize: 14),
                  ),
                  const SizedBox(height: 20),
                  TextField(
                    controller: passwordController,
                    obscureText: obscurePassword,
                    autofocus: true,
                    decoration: InputDecoration(
                      labelText: "Password",
                      hintText: "Enter your password",
                      prefixIcon: const Icon(Icons.lock),
                      suffixIcon: IconButton(
                        icon: Icon(
                          obscurePassword
                              ? Icons.visibility_off
                              : Icons.visibility,
                        ),
                        onPressed: () {
                          setState(() {
                            obscurePassword = !obscurePassword;
                          });
                        },
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      errorText: errorMessage,
                    ),
                    onChanged: (value) {
                      if (errorMessage != null) {
                        setState(() {
                          errorMessage = null;
                        });
                      }
                    },
                    onSubmitted: (value) {
                      if (value == widget.userPassword) {
                        Navigator.of(context).pop(true);
                      } else {
                        setState(() {
                          errorMessage = "Incorrect password";
                        });
                      }
                    },
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: Text(
                    "Cancel",
                    style: TextStyle(color: AppColors.textSecondary),
                  ),
                ),
                ElevatedButton(
                  onPressed: () {
                    if (passwordController.text == widget.userPassword) {
                      Navigator.of(context).pop(true);
                    } else {
                      setState(() {
                        errorMessage = "Incorrect password";
                      });
                    }
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  child: const Text("Confirm"),
                ),
              ],
            );
          },
        );
      },
    );

    passwordController.dispose();
    return result ?? false;
  }

  Future<void> _syncData() async {
    if (!mounted) return;

    setState(() {
      _syncing = true;
      _syncProgress = 0.0;
    });

    try {
      await SyncService().syncAll(
        onProgress: (p) {
          if (mounted) {
            setState(() => _syncProgress = p);
          }
        },
      );

      if (!mounted) return;
      await _loadCounts();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Sync complete!"),
            backgroundColor: AppColors.success,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Sync failed: $e"),
            backgroundColor: AppColors.error,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _syncing = false);
      }
    }
  }

  Future<void> _uploadData() async {
    // Show password confirmation first
    final confirmed = await _showPasswordConfirmation(
      title: "Confirm Upload",
      description: "Please enter your password to proceed with upload:",
    );
    if (!confirmed) {
      return; // User cancelled or entered wrong password
    }

    if (!mounted) return;

    setState(() {
      _uploading = true;
      _uploadProgress = 0;
    });

    try {
      final uploadService = UploadService();
      await uploadService.uploadPendingQueue();

      // Simulate progress for UI feedback
      for (int i = 0; i <= 100; i += 20) {
        await Future.delayed(const Duration(milliseconds: 100));
        if (mounted) {
          setState(() => _uploadProgress = i / 100);
        }
      }

      if (!mounted) return;
      await _loadCounts();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Upload completed!"),
            backgroundColor: AppColors.success,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Upload failed: $e"),
            backgroundColor: AppColors.error,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _uploading = false);
      }
    }
  }

  void _logout() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Confirm Logout"),
        content: const Text("Are you sure you want to log out?"),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text("Cancel"),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(ctx);
              // Clear login state
              await AuthService.clearLoginState();
              if (mounted) {
                Navigator.pushAndRemoveUntil(
                  context,
                  MaterialPageRoute(builder: (_) => const LoginPage()),
                  (route) => false,
                );
              }
            },
            child:
                const Text("Logout", style: TextStyle(color: AppColors.error)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final progressPercentage =
        totalCount > 0 ? ((readCount / totalCount) * 100).toInt() : 0;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            // Header Section with Merchant Branding
            Container(
              padding: const EdgeInsets.all(24),
              decoration: const BoxDecoration(
                color: AppColors.primary,
                borderRadius: BorderRadius.only(
                  bottomLeft: Radius.circular(32),
                  bottomRight: Radius.circular(32),
                ),
              ),
              child: Column(
                children: [
                  // Logo Row (Merchant-specific)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Image.asset(
                        'assets/images/novulutions.png',
                        height: 45,
                        fit: BoxFit.contain,
                        errorBuilder: (_, __, ___) => const Icon(
                          Icons.water_drop,
                          size: 45,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(width: 16),
                      Container(
                        width: 1,
                        height: 30,
                        color: Colors.white.withOpacity(0.3),
                      ),
                      const SizedBox(width: 16),
                      Image.asset(
                        merchantConfig.logoAsset,
                        height: 45,
                        fit: BoxFit.contain,
                        errorBuilder: (_, __, ___) => const Icon(
                          Icons.water_drop,
                          size: 45,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 16),

                  // Merchant Name
                  Text(
                    merchantConfig.shortName,
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),

                  const SizedBox(height: 2),

                  Text(
                    merchantConfig.name,
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.white.withOpacity(0.8),
                    ),
                    textAlign: TextAlign.center,
                  ),

                  const SizedBox(height: 4),

                  Text(
                    widget.loggedUserEmail,
                    style: TextStyle(
                      fontSize: 13,
                      color: Colors.white.withOpacity(0.7),
                    ),
                  ),

                  const SizedBox(height: 20),

                  // Progress Card
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              "Today's Progress",
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: Colors.white,
                              ),
                            ),
                            Text(
                              "$progressPercentage%",
                              style: const TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: LinearProgressIndicator(
                            value: progressPercentage / 100,
                            minHeight: 8,
                            backgroundColor: Colors.white.withOpacity(0.2),
                            valueColor: AlwaysStoppedAnimation<Color>(
                              progressPercentage >= 80
                                  ? AppColors.success
                                  : progressPercentage >= 50
                                      ? AppColors.warning
                                      : Colors.white,
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceAround,
                          children: [
                            _statBadge("Read", readCount, AppColors.success),
                            _statBadge(
                                "Unread", unreadCount, AppColors.warning),
                            _statBadge("Total", totalCount, Colors.white),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 24),

            // Menu Items
            Flexible(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  return SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: constraints.maxHeight,
                      ),
                      child: Column(
                        children: [
                          // Meter Reading - Primary Action
                          _menuCard(
                            title: "Meter Reading",
                            subtitle: "Record new meter readings",
                            icon: Icons.edit_note_rounded,
                            color: AppColors.primary,
                            badge:
                                unreadCount > 0 ? "$unreadCount pending" : null,
                            badgeColor: AppColors.warning,
                            onTap: () async {
                              await Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => ReadingPage(
                                    merchant: widget.merchant,
                                    userId: widget.userId,
                                    allowedZones: widget.allowedZones,
                                  ),
                                ),
                              );
                              _loadCounts();
                            },
                          ),

                          const SizedBox(height: 12),

                          // Reading Reports
                          _menuCard(
                            title: "Reading Reports",
                            subtitle: "View completed readings",
                            icon: Icons.receipt_long_rounded,
                            color: AppColors.secondary,
                            badge:
                                readCount > 0 ? "$readCount completed" : null,
                            badgeColor: AppColors.success,
                            onTap: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => ReportsPage(
                                    allowedZones: widget.allowedZones,
                                    merchant: widget.merchant,
                                  ),
                                ),
                              );
                            },
                          ),

                          const SizedBox(height: 12),

                          // Upload & Sync Row
                          Row(
                            children: [
                              Expanded(
                                child: _actionCard(
                                  title: _uploading
                                      ? "Uploading ${(_uploadProgress * 100).toInt()}%"
                                      : "Upload",
                                  subtitle: "$pendingSyncCount pending",
                                  icon: Icons.cloud_upload_rounded,
                                  color: AppColors.info,
                                  disabled: _syncing,
                                  onTap: _uploading || _syncing
                                      ? null
                                      : _uploadData,
                                  progress: _uploading ? _uploadProgress : null,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: _actionCard(
                                  title: _syncing
                                      ? "Syncing ${(_syncProgress * 100).toInt()}%"
                                      : "Sync Now",
                                  subtitle: "Download data",
                                  icon: Icons.sync_rounded,
                                  color: AppColors.secondary,
                                  disabled: _uploading,
                                  onTap:
                                      _syncing || _uploading ? null : _syncData,
                                  progress: _syncing ? _syncProgress : null,
                                ),
                              ),
                            ],
                          ),

                          const SizedBox(height: 24),

                          // Logout Button
                          SizedBox(
                            width: double.infinity,
                            child: OutlinedButton.icon(
                              onPressed: _logout,
                              icon: const Icon(Icons.logout_rounded),
                              label: const Text("LOG OUT"),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.error,
                                side: const BorderSide(color: AppColors.error),
                                padding:
                                    const EdgeInsets.symmetric(vertical: 14),
                              ),
                            ),
                          ),

                          const SizedBox(height: 16),

                          Text(
                            "v1.1.0 (Multi-Branch) – ${merchantConfig.shortName}",
                            style: const TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 12,
                            ),
                          ),

                          const SizedBox(height: 12),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _statBadge(String label, int count, Color color) {
    return Column(
      children: [
        Text(
          count.toString(),
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            color: color.withOpacity(0.9),
          ),
        ),
      ],
    );
  }

  Widget _menuCard({
    required String title,
    required String subtitle,
    required IconData icon,
    required Color color,
    String? badge,
    Color? badgeColor,
    required VoidCallback onTap,
  }) {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: AppColors.divider),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Row(
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: color.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, color: color, size: 28),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 1,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(bottom: 2),
                      child: Text(
                        title,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        subtitle,
                        style: const TextStyle(
                          fontSize: 13,
                          color: AppColors.textSecondary,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              if (badge != null) ...[
                const SizedBox(width: 8),
                Flexible(
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                    decoration: BoxDecoration(
                      color: (badgeColor ?? color).withOpacity(0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      badge,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: badgeColor ?? color,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
              const SizedBox(width: 6),
              Icon(Icons.chevron_right, color: AppColors.textMuted, size: 20),
            ],
          ),
        ),
      ),
    );
  }

  Widget _actionCard({
    required String title,
    required String subtitle,
    required IconData icon,
    required Color color,
    bool disabled = false,
    VoidCallback? onTap,
    double? progress,
  }) {
    return Card(
      elevation: 0,
      color: disabled ? AppColors.background : color.withOpacity(0.1),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
            color: disabled ? AppColors.divider : color.withOpacity(0.3)),
      ),
      child: InkWell(
        onTap: disabled ? null : onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Icon(
                icon,
                color: disabled ? AppColors.textMuted : color,
                size: 32,
              ),
              const SizedBox(height: 10),
              Text(
                title,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: disabled ? AppColors.textMuted : color,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                style: TextStyle(
                  fontSize: 11,
                  color:
                      disabled ? AppColors.textMuted : AppColors.textSecondary,
                ),
              ),
              if (progress != null) ...[
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 4,
                    backgroundColor: color.withOpacity(0.2),
                    valueColor: AlwaysStoppedAnimation<Color>(color),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
