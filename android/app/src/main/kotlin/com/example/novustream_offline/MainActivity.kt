package com.example.novustream_offline

import android.os.Bundle
import androidx.annotation.NonNull
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import android.util.Base64
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import net.nyx.printerservice.print.IPrinterService
import net.nyx.printerservice.print.PrintTextFormat




class MainActivity: FlutterActivity() {
  private val CHANNEL = "novu/printer"
  private lateinit var bridge: PrinterBridge

  override fun configureFlutterEngine(@NonNull flutterEngine: FlutterEngine) {
    super.configureFlutterEngine(flutterEngine)

    bridge = PrinterBridge(this)
    bridge.bind()

    MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
      when (call.method) {
        "isConnected" -> {
          result.success(bridge.isConnected())
        }
        "printText" -> {
          val text = call.argument<String>("text") ?: ""
          val format = call.argument<Map<String, Any>>("format")
          val resCode = bridge.printText(text, format)
          result.success(resCode) // integer status code
        }
        "printQr" -> {
          val data = call.argument<String>("data") ?: ""
          val w = (call.argument<Int>("width") ?: 200)
          val h = (call.argument<Int>("height") ?: w)
          val align = (call.argument<Int>("align") ?: 1)
          val rc = bridge.printQr(data, w, h, align)
          result.success(rc)
        }
        "printRaster" -> {
          val b64 = call.argument<String>("bytes") ?: ""
          try {
            val raw = Base64.decode(b64, Base64.DEFAULT)
            val rc = bridge.printRaster(raw)
            result.success(rc)
          } catch (t: Throwable) {
            result.error("decode_error", t.localizedMessage, null)
          }
        }
        "printImage" -> {
          val base64 = call.argument<String>("imageBase64") ?: ""
          val align = call.argument<Int>("align") ?: 0
          val maxWidth = call.argument<Int>("maxWidth") ?: 300

          try {
            val bytes = Base64.decode(base64, Base64.DEFAULT)
            val bmp = BitmapFactory.decodeByteArray(bytes, 0, bytes.size)
            val scaled = scaleBitmapToWidth(bmp, maxWidth)
            // print the bitmap (Sunmi AIDL / your native printer API)
            printBitmapToPrinter(scaled, align)
            result.success(null)
          } catch (e: Exception) {
            e.printStackTrace()
            result.error("PRINT_IMAGE_ERR", e.message, null)
          }
        }
        else -> result.notImplemented()
      }
    }
  }

  override fun onDestroy() {
    try { bridge.unbind() } catch(_: Exception) {}
    super.onDestroy()
  }

  private fun scaleBitmapToWidth(src: Bitmap, maxWidth: Int): Bitmap {
      if (src.width == maxWidth) return src
      val ratio = maxWidth.toFloat() / src.width
      val newH = (src.height * ratio).toInt()
      return Bitmap.createScaledBitmap(src, maxWidth, newH, true)
  }

  private fun printBitmapToPrinter(bitmap: Bitmap, align: Int) {
      try {
          // Use type = 0 (default) — change if your printer docs specify otherwise
          val type = 0
          val rc = bridge.printBitmap(bitmap, type, align)
          println("✔ printBitmapToPrinter sent, result: $rc")
      } catch (e: Exception) {
          e.printStackTrace()
          println("❌ printBitmapToPrinter error: ${e.message}")
      }
  }




}
