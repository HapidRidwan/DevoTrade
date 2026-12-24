package com.example.devotrade

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build

/** Nyalakan kembali pemantau sinyal setelah restart HP / update aplikasi,
 *  hanya bila Mode Pemantau Latar Belakang memang diaktifkan pengguna. */
class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        val action = intent?.action ?: return
        if (action != Intent.ACTION_BOOT_COMPLETED &&
            action != Intent.ACTION_MY_PACKAGE_REPLACED
        ) return
        val fp = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
        if (!fp.getBoolean("flutter.background_monitor", false)) return
        try {
            val svc = Intent(context, AlertPollService::class.java)
            if (Build.VERSION.SDK_INT >= 26) context.startForegroundService(svc)
            else context.startService(svc)
        } catch (_: Exception) {
            // Android dapat menolak FGS dari background pada kondisi tertentu;
            // service menyala lagi saat aplikasi dibuka berikutnya.
        }
    }
}
