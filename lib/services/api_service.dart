// lib/services/api_service.dart
import 'dart:convert';
import 'package:http/http.dart' as http;

class ApiService {
  // Replace with your actual Laravel base URL (no trailing slash)
  static const String laravelBase = "http://136.239.223.234:83/";
  static const String novuPayBase = "https://novupay.ph";

  // URL helpers (names end with Url)
  static String billShowUrl(String reference) =>
      "$laravelBase/reading/$reference";
  static String createReadingUrl() => "$laravelBase/reading";
  static String staritaPaymentUrl() =>
      "$novuPayBase/api/novustream-starita/payment-request";

  // Fetch single bill (GET)
  static Future<Map<String, dynamic>?> fetchBill(String reference) async {
    try {
      final res = await http.get(Uri.parse(billShowUrl(reference)));
      if (res.statusCode == 200) {
        return jsonDecode(res.body) as Map<String, dynamic>;
      }
      return null;
    } catch (e) {
      return null;
    }
  }

  // Create a reading (POST)
  static Future<Map<String, dynamic>?> createReading(
      Map<String, dynamic> payload) async {
    try {
      final res = await http.post(
        Uri.parse(createReadingUrl()),
        headers: {"Content-Type": "application/json"},
        body: jsonEncode(payload),
      );
      if (res.statusCode == 200 || res.statusCode == 201) {
        return jsonDecode(res.body) as Map<String, dynamic>;
      }
      return null;
    } catch (e) {
      return null;
    }
  }

  // Generate Starita QR (POST)
  static Future<Map<String, dynamic>?> generateStaritaQR(
      Map<String, dynamic> payload) async {
    try {
      final res = await http.post(
        Uri.parse(staritaPaymentUrl()),
        headers: {"Content-Type": "application/json"},
        body: jsonEncode(payload),
      );
      if (res.statusCode == 200 || res.statusCode == 201) {
        return jsonDecode(res.body) as Map<String, dynamic>;
      }
      return null;
    } catch (e) {
      return null;
    }
  }
}
