// lib/pages/login_page.dart
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../config/merchant_config.dart';
import '../services/sync_service.dart';
import 'main_menu_page.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final TextEditingController emailCtrl = TextEditingController();
  final TextEditingController passCtrl = TextEditingController();
  final FocusNode emailFocus = FocusNode();
  final FocusNode passFocus = FocusNode();

  bool loading = false;
  bool obscurePassword = true;
  String selectedMerchant = 'starita';

  // STATIC USERS FOR BOTH BRANCHES
  static const Map<String, dynamic> users = {
    // === STA. RITA USERS ===
    "leefred@gmail.com": {
      "password": "password",
      "zones": ["101", "021", "051", "061"],
      "userId": "01",
      "merchant": "starita",
      "name": "Leefred",
    },
    "luigi@gmail.com": {
      "password": "password",
      "zones": ["031", "041", "081", "111"],
      "userId": "02",
      "merchant": "starita",
      "name": "Luigi",
    },
    "justine@gmail.com": {
      "password": "password",
      "zones": ["011", "071", "091"],
      "userId": "03",
      "merchant": "starita",
      "name": "Justine",
    },
    "admin@starita.com": {
      "password": "password",
      "zones": ["ALL"],
      "userId": "99",
      "merchant": "starita",
      "name": "Admin (Sta. Rita)",
    },

    // === MORONG USERS (Zone format: ZONE X BOOK Y) ===
    "reader1@morong.com": {
      "password": "password",
      "zones": [
        "ZONE 1 BOOK 1",
        "ZONE 2 BOOK 1",
        "ZONE 3 BOOK 1",
        "ZONE 3 BOOK 2"
      ],
      "userId": "M01",
      "merchant": "morong",
      "name": "Reader 1",
    },
    "reader2@morong.com": {
      "password": "password",
      "zones": [
        "ZONE 4 BOOK 1",
        "ZONE 4 BOOK 2",
        "ZONE 5 BOOK 1",
        "ZONE 6 BOOK 1"
      ],
      "userId": "M02",
      "merchant": "morong",
      "name": "Reader 2",
    },
    "reader3@morong.com": {
      "password": "password",
      "zones": [
        "ZONE 7 BOOK 1",
        "ZONE 7 BOOK 2",
        "ZONE 8 BOOK 1",
        "ZONE 9 BOOK 1",
        "ZONE 10 BOOK 1"
      ],
      "userId": "M03",
      "merchant": "morong",
      "name": "Reader 3",
    },
    "reader4@morong.com": {
      "password": "password",
      "zones": [
        "ZONE 11 BOOK 1",
        "ZONE 11 BOOK 2",
        "ZONE 11 BOOK 3",
        "ZONE 11 BOOK 4"
      ],
      "userId": "M04",
      "merchant": "morong",
      "name": "Reader 4",
    },
    "reader5@morong.com": {
      "password": "password",
      "zones": ["ZONE 12 BOOK 1", "ZONE 12 BOOK 2", "ZONE 13 BOOK 1"],
      "userId": "M05",
      "merchant": "morong",
      "name": "Reader 5",
    },
    "admin@morong.com": {
      "password": "password",
      "zones": ["ALL"],
      "userId": "M99",
      "merchant": "morong",
      "name": "Admin (Morong)",
    },
  };

  @override
  void dispose() {
    emailCtrl.dispose();
    passCtrl.dispose();
    emailFocus.dispose();
    passFocus.dispose();
    super.dispose();
  }

  void _login() async {
    final email = emailCtrl.text.trim().toLowerCase();
    final pass = passCtrl.text.trim();

    if (email.isEmpty || pass.isEmpty) {
      _showError("Please enter email & password");
      return;
    }

    if (!users.containsKey(email)) {
      _showError("User not found");
      return;
    }

    final user = users[email]!;

    // Check if user belongs to selected merchant
    if (user["merchant"] != selectedMerchant) {
      _showError(
          "User not authorized for ${_getMerchantDisplayName(selectedMerchant)}");
      return;
    }

    if (user["password"] != pass) {
      _showError("Incorrect password");
      return;
    }

    setState(() => loading = true);

    // Set merchant context for the session
    MerchantContext.set(selectedMerchant);

    // Save login state to persist session
    await AuthService.saveLoginState(
      merchant: user["merchant"] as String,
      userId: user["userId"] as String,
      userEmail: email,
      userPassword: pass,
      allowedZones: List<String>.from(user["zones"]),
    );

    await Future.delayed(const Duration(milliseconds: 500));

    if (mounted) {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => MainMenuPage(
            merchant: user["merchant"] as String,
            userId: user["userId"] as String,
            loggedUserEmail: email,
            userPassword: pass, // Pass the password for sync confirmation
            allowedZones: List<String>.from(user["zones"]),
          ),
        ),
      );
    }
  }

  String _getMerchantDisplayName(String merchantId) {
    final config = MerchantRegistry.get(merchantId);
    return config.shortName;
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: AppColors.error,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final currentMerchant = MerchantRegistry.get(selectedMerchant);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // Logo Section (Merchant-specific)
                Container(
                  width: 100,
                  height: 100,
                  decoration: BoxDecoration(
                    color: AppColors.primary.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(24),
                    child: Image.asset(
                      currentMerchant.logoAsset,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => const Icon(
                        Icons.water_drop_rounded,
                        size: 50,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 24),

                // Merchant Name
                Text(
                  currentMerchant.shortName,
                  style: const TextStyle(
                    fontSize: 32,
                    fontWeight: FontWeight.w800,
                    color: AppColors.primary,
                    letterSpacing: -0.5,
                  ),
                ),

                const SizedBox(height: 4),

                Text(
                  currentMerchant.name,
                  style: TextStyle(
                    fontSize: 14,
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                  textAlign: TextAlign.center,
                ),

                const SizedBox(height: 8),

                Text(
                  "NovuStream Offline Reading",
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.textMuted,
                    fontWeight: FontWeight.w500,
                  ),
                ),

                const SizedBox(height: 32),

                // Branch Selector
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.divider),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: selectedMerchant,
                      isExpanded: true,
                      icon: const Icon(Icons.arrow_drop_down,
                          color: AppColors.primary),
                      items: MerchantRegistry.getAll().map((config) {
                        return DropdownMenuItem<String>(
                          value: config.id,
                          child: Row(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(6),
                                child: Image.asset(
                                  config.logoAsset,
                                  width: 28,
                                  height: 28,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => Container(
                                    width: 28,
                                    height: 28,
                                    color: AppColors.primary.withOpacity(0.1),
                                    child:
                                        const Icon(Icons.water_drop, size: 16),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Text(
                                "${config.shortName} - ${config.province}",
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                      onChanged: (value) {
                        if (value != null) {
                          setState(() {
                            selectedMerchant = value;
                            emailCtrl.clear();
                            passCtrl.clear();
                          });
                        }
                      },
                    ),
                  ),
                ),

                const SizedBox(height: 24),

                // Login Form Card
                Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.05),
                        blurRadius: 20,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        "Sign In",
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),

                      const SizedBox(height: 8),

                      Text(
                        "Enter your credentials to continue",
                        style: TextStyle(
                          fontSize: 13,
                          color: AppColors.textSecondary,
                        ),
                      ),

                      const SizedBox(height: 24),

                      // Email Field
                      TextField(
                        controller: emailCtrl,
                        focusNode: emailFocus,
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                        onSubmitted: (_) => passFocus.requestFocus(),
                        decoration: InputDecoration(
                          labelText: "Email Address",
                          hintText: "name@example.com",
                          prefixIcon: const Icon(
                            Icons.email_outlined,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),

                      const SizedBox(height: 16),

                      // Password Field
                      TextField(
                        controller: passCtrl,
                        focusNode: passFocus,
                        obscureText: obscurePassword,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => _login(),
                        decoration: InputDecoration(
                          labelText: "Password",
                          hintText: "Enter your password",
                          prefixIcon: const Icon(
                            Icons.lock_outline_rounded,
                            color: AppColors.textSecondary,
                          ),
                          suffixIcon: IconButton(
                            icon: Icon(
                              obscurePassword
                                  ? Icons.visibility_off_outlined
                                  : Icons.visibility_outlined,
                              color: AppColors.textSecondary,
                            ),
                            onPressed: () {
                              setState(
                                  () => obscurePassword = !obscurePassword);
                            },
                          ),
                        ),
                      ),

                      const SizedBox(height: 24),

                      // Login Button
                      SizedBox(
                        height: 52,
                        child: ElevatedButton(
                          onPressed: loading ? null : _login,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: loading
                              ? const SizedBox(
                                  width: 24,
                                  height: 24,
                                  child: CircularProgressIndicator(
                                    color: Colors.white,
                                    strokeWidth: 2.5,
                                  ),
                                )
                              : const Text(
                                  "SIGN IN",
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 32),

                // Footer
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Image.asset(
                      'assets/images/novulutions.png',
                      height: 24,
                      fit: BoxFit.contain,
                      errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      "Powered by Novulutions",
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 8),

                Text(
                  "v1.1.0 (Multi-Branch)",
                  style: TextStyle(
                    fontSize: 11,
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
