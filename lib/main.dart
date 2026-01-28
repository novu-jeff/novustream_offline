import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:connectivity_plus/connectivity_plus.dart';

import 'database/db_helper.dart';
import 'services/offline_service.dart';
import 'services/sync_service.dart';
import 'config/merchant_config.dart';
import 'theme/app_theme.dart';
import 'pages/login_page.dart';
import 'pages/main_menu_page.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Set preferred orientations
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);

  // Set system UI overlay style
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
    ),
  );

  // Initialize DB
  await DBHelper.db;

  // Initialize offline queue storage
  await OfflineService.init();

  runApp(const NovuStreamApp());
}

class NovuStreamApp extends StatelessWidget {
  const NovuStreamApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: "NovuStream Offline",
      theme: AppTheme.lightTheme,
      home: const HomeWrapper(),
    );
  }
}

class HomeWrapper extends StatefulWidget {
  const HomeWrapper({super.key});

  @override
  State<HomeWrapper> createState() => _HomeWrapperState();
}

class _HomeWrapperState extends State<HomeWrapper> {
  bool _isLoading = true;
  Widget _initialRoute = const LoginPage();

  @override
  void initState() {
    super.initState();
    _checkLoginState();

    // When phone goes online, sync pending tasks
    Connectivity().onConnectivityChanged.listen((results) async {
      // Improved connectivity check - check for WiFi, mobile data, or ethernet
      final isConnected = results.any((r) =>
          r == ConnectivityResult.wifi ||
          r == ConnectivityResult.mobile ||
          r == ConnectivityResult.ethernet);

      if (isConnected) {
        try {
          await OfflineService.syncAllQueued();
        } catch (e) {
          // Silently fail - network might be connected but server unreachable
          print("Background sync failed: $e");
        }
      }
    });
  }

  Future<void> _checkLoginState() async {
    final loginState = await AuthService.getLoginState();

    if (mounted) {
      setState(() {
        if (loginState != null) {
          // User is logged in, restore session
          MerchantContext.set(loginState['merchant'] as String);
          _initialRoute = MainMenuPage(
            merchant: loginState['merchant'] as String,
            userId: loginState['userId'] as String,
            loggedUserEmail: loginState['userEmail'] as String,
            userPassword: loginState['userPassword'] as String,
            allowedZones: List<String>.from(loginState['allowedZones'] as List),
          );
        } else {
          _initialRoute = const LoginPage();
        }
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        body: Center(
          child: CircularProgressIndicator(),
        ),
      );
    }
    return _initialRoute;
  }
}
