import 'package:flutter/material.dart';
import 'services/starita_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final res = await StaritaService.createOfflineReading(
      merchant: 'starita',
      userId: 'UserID', // replace with actual user id
      accountNo: '011-12-00450',
      previousReading: 25,
      presentReading: 32,
      isHighConsumption: 0,
      payorName: 'John Doe',
      payorEmail: '');

  print('Reference: ${res['reference_no']}');
  print('QR URL: ${res['qr_url']}');
  print('Bill: ${res['bill']}');

  // you can show the returned qr_url as a QR widget in the SOA page
}
