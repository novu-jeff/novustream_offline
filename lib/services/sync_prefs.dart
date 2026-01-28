import 'package:shared_preferences/shared_preferences.dart';

class SyncPrefs {
  static const _key = 'last_sync';

  // Get last sync time
  static Future<String?> getLastSync() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_key);
  }

  // Save last sync time
  static Future<void> saveLastSync(String timestamp) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, timestamp);
  }

  // Clear last sync (if needed for debugging)
  static Future<void> clearLastSync() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key);
  }
}
