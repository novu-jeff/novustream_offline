package com.example.novustream_offline

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.ServiceConnection
import android.graphics.Bitmap
import android.os.IBinder
import android.os.RemoteException
import android.util.Log
import net.nyx.printerservice.print.IPrinterService
import net.nyx.printerservice.print.PrintTextFormat

class PrinterBridge(private val ctx: Context) {

    private val TAG = "PrinterBridge"
    private var printerService: IPrinterService? = null

    private val conn = object : ServiceConnection {
        override fun onServiceConnected(name: ComponentName?, service: IBinder?) {
            printerService = IPrinterService.Stub.asInterface(service)
            Log.i(TAG, "Printer service connected")
        }

        override fun onServiceDisconnected(name: ComponentName?) {
            printerService = null
            Log.i(TAG, "Printer service disconnected")
        }
    }

    fun bind(): Boolean {
        return try {
            val intent = Intent("net.nyx.printerservice.IPrinterService")
            intent.setPackage("net.nyx.printerservice")
            val ok = ctx.bindService(intent, conn, Context.BIND_AUTO_CREATE)
            Log.i(TAG, "bindService requested: $ok")
            ok
        } catch (t: Throwable) {
            Log.e(TAG, "bind error", t)
            false
        }
    }

    fun unbind() {
        try {
            ctx.unbindService(conn)
        } catch (_: Exception) {}
    }

    fun isConnected(): Boolean {
        return printerService != null
    }

    // Print text (existing)
    fun printText(text: String, formatMap: Map<String, Any>? = null): Int {
        val svc = printerService ?: return -1
        return try {
            val fmt = PrintTextFormat()
            if (formatMap != null) {
                formatMap["textSize"]?.let { fmt.setTextSize((it as Number).toInt()) }
                formatMap["underline"]?.let { fmt.setUnderline(it as Boolean) }
                formatMap["ali"]?.let { fmt.setAli((it as Number).toInt()) }
                formatMap["style"]?.let { fmt.setStyle((it as Number).toInt()) }
            }
            svc.printText(text, fmt)
        } catch (e: RemoteException) {
            Log.e(TAG, "printText remote", e)
            -1
        }
    }

    // Print QR (existing)
    fun printQr(content: String, width: Int, height: Int, align: Int): Int {
        val svc = printerService ?: return -1
        return try {
            svc.printQrCode(content, width, height, align)
        } catch (e: RemoteException) {
            Log.e(TAG, "printQr remote", e)
            -1
        }
    }

    // Print raster data (existing)
    fun printRaster(bytes: ByteArray): Int {
        val svc = printerService ?: return -1
        return try {
            svc.printRasterData(bytes)
        } catch (e: RemoteException) {
            Log.e(TAG, "printRaster remote", e)
            -1
        }
    }

    // ESC/POS raw (existing)
    fun printEscpos(bytes: ByteArray): Int? {
        val svc = printerService ?: return null
        return try {
            svc.printEscposData(bytes)
        } catch (e: RemoteException) {
            Log.e(TAG, "printEscpos remote", e)
            null
        }
    }

    // -------------------------------------------------------------------------
    // CORRECTED: printBitmap using the actual AIDL signature:
    // int printBitmap(in Bitmap bitmap, int type, int align);
    // -------------------------------------------------------------------------
    /**
     * Print a bitmap.
     * @param bitmap bitmap to print
     * @param type printing type / mode (0 = default). Vendor may define other modes.
     * @param align 0=left,1=center,2=right
     * @return status code (device-specific), -1 on error / service not available
     */
    fun printBitmap(bitmap: Bitmap, type: Int = 0, align: Int = 1): Int {
        val svc = printerService ?: return -1
        return try {
            svc.printBitmap(bitmap, type, align)
        } catch (e: RemoteException) {
            Log.e(TAG, "printBitmap remote", e)
            -1
        } catch (t: Throwable) {
            Log.e(TAG, "printBitmap error", t)
            -1
        }
    }
}
