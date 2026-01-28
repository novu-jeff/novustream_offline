// lib/services/noryox_printer.dart
import 'dart:typed_data';
import 'dart:convert';
import 'package:flutter/services.dart';

class NoryoxPrinter {
  static const MethodChannel _channel = MethodChannel('novu/printer');

  // existing methods you already have
  static Future<bool> isConnected() async {
    final r = await _channel.invokeMethod<bool>('isConnected');
    return r ?? false;
  }

  static Future<void> printText(String text,
      {Map<String, dynamic>? format}) async {
    await _channel.invokeMethod('printText', {
      'text': text,
      'format': format ?? {},
    });
  }

  static Future<void> printQr(String data,
      {int width = 250, int height = 250, int align = 1}) async {
    await _channel.invokeMethod('printQr', {
      'data': data,
      'width': width,
      'height': height,
      'align': align,
    });
  }

  // --- NEW: printImageFromAsset ---
  // Provide the asset path (e.g. 'assets/images/client-sta.png').
  // This reads the asset bytes (via rootBundle) and calls printImageFromBytes.
  static Future<void> printImageFromAsset(
    String assetPath, {
    int align = 0,
    int maxWidth = 300,
  }) async {
    final bytes = await rootBundle.load(assetPath);
    return printImageFromBytes(bytes.buffer.asUint8List(),
        align: align, maxWidth: maxWidth);
  }

  // --- NEW: printImageFromBytes ---
  // Sends raw PNG/JPEG bytes to native for raster printing.
  static Future<void> printImageFromBytes(
    Uint8List bytes, {
    int align = 0,
    int maxWidth = 300,
  }) async {
    final base64Img = base64Encode(bytes);
    await _channel.invokeMethod('printImage', {
      'imageBase64': base64Img,
      'align': align,
      'maxWidth': maxWidth,
    });
  }

  // Optionally add a generic printRaster if your native expects ESC/POS bytes
  static Future<void> printRasterData(Uint8List escposBytes) async {
    final base64B = base64Encode(escposBytes);
    await _channel.invokeMethod('printRasterData', {'data': base64B});
  }
}
