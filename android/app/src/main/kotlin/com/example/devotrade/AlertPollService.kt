package com.example.devotrade

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import androidx.core.app.NotificationCompat
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import kotlin.concurrent.thread

/**
 * Pemantau sinyal XAUUSD latar belakang (native, bukan isolate UI Flutter).
 * Polling GET {quant}/alerts/recent?limit=30&dedupe=false tiap 15 detik dan
 * menampilkan notifikasi sistem untuk sinyal, momentum, dan lifecycle baru,
 * walau aplikasi ditutup dari recent apps. Dedupe per id event.
 */
class AlertPollService : Service() {

    @Volatile private var running = false

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        createChannels()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val notif = persistentNotification()
        if (Build.VERSION.SDK_INT >= 34) {
            startForeground(PERSISTENT_ID, notif, ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC)
        } else {
            startForeground(PERSISTENT_ID, notif)
        }
        if (!running) {
            running = true
            thread(name = "devotrade-alert-poll", isDaemon = true) { pollLoop() }
        }
        return START_STICKY
    }

    override fun onDestroy() {
        running = false
        super.onDestroy()
    }

    private fun createChannels() {
        if (Build.VERSION.SDK_INT < 26) return
        val nm = getSystemService(NotificationManager::class.java)
        nm.createNotificationChannel(
            NotificationChannel(CHANNEL_SIGNALS, "Sinyal XAUUSD DevoTrade", NotificationManager.IMPORTANCE_HIGH).apply {
                description = "Notifikasi sinyal BUY/SELL, momentum, dan update TP/SL DevoTrade"
                enableVibration(true)
            }
        )
        nm.createNotificationChannel(
            NotificationChannel(CHANNEL_SERVICE, "Pemantau Sinyal", NotificationManager.IMPORTANCE_LOW).apply {
                description = "Menjaga notifikasi trading tetap berjalan di latar belakang"
            }
        )
    }

    private fun openAppIntent(): PendingIntent {
        val intent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            putExtra("open_tab", "sinyal")
        }
        return PendingIntent.getActivity(
            this, 7, intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
    }

    private fun persistentNotification(): Notification =
        NotificationCompat.Builder(this, CHANNEL_SERVICE)
            .setSmallIcon(R.drawable.ic_notif)
            .setContentTitle("DevoTrade memantau XAUUSD")
            .setContentText("Sinyal, momentum & TP/SL akan dinotifikasi otomatis")
            .setOngoing(true)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .setContentIntent(openAppIntent())
            .build()

    private fun flutterPrefs() = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)

    private fun pollLoop() {
        val prefs = getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        while (running) {
            try {
                pollOnce(prefs)
            } catch (_: Exception) {
                // jaringan/server sesaat gagal: coba lagi siklus berikutnya
            }
            try { Thread.sleep(POLL_MS) } catch (_: InterruptedException) { break }
        }
    }

    private fun pollOnce(prefs: android.content.SharedPreferences) {
        val fp = flutterPrefs()
        if (!fp.getBoolean("flutter.background_monitor", false)) return
        if (!fp.getBoolean("flutter.notify_signals", true)) return
        val quant = (fp.getString("flutter.quant_url", null) ?: DEFAULT_QUANT).trimEnd('/')
        val onlyHigh = fp.getBoolean("flutter.devotrade_notif_only_high_grade", false)
        val lifecycle = fp.getBoolean("flutter.devotrade_notif_lifecycle", true)
        val uiForegroundUntil = try {
            fp.getLong("flutter.ui_foreground_until", 0L)
        } catch (_: ClassCastException) {
            fp.getInt("flutter.ui_foreground_until", 0).toLong()
        }
        val uiForeground = System.currentTimeMillis() < uiForegroundUntil

        val alerts = fetchAlerts("$quant/alerts/recent?limit=30&dedupe=false")
        val seen = prefs.getStringSet(KEY_SEEN, emptySet())!!.toMutableSet()
        val firstRun = !prefs.getBoolean(KEY_SEEDED, false)
        val fresh = alerts.filter { it.optString("id").isNotEmpty() && it.optString("id") !in seen }
            .reversed() // terlama dulu agar urutan lifecycle benar
        if (!firstRun && !uiForeground) {
            for (a in fresh) {
                if (shouldNotify(a, onlyHigh, lifecycle)) notifyAlert(a)
            }
        }
        // Tandai terlihat hanya setelah keputusan notifikasi diambil siklus ini.
        seen.addAll(alerts.map { it.optString("id") }.filter { it.isNotEmpty() })
        prefs.edit()
            .putStringSet(KEY_SEEN, seen.toList().takeLast(300).toSet())
            .putBoolean(KEY_SEEDED, true)
            .putLong(KEY_LAST_POLL, System.currentTimeMillis())
            .apply()
    }

    private fun shouldNotify(a: JSONObject, onlyHigh: Boolean, lifecycle: Boolean): Boolean {
        val event = a.optString("event").uppercase()
        val status = a.optString("status").uppercase()
        if (event == "SUPERSEDED" || status == "SUPERSEDED") return false
        if (event == "MOMENTUM") return true
        val isNew = event == "NEW_SIGNAL" || event == "ENTRY_FILLED" || status == "ACTIVE"
        if (isNew) {
            val decision = a.optString("decision").ifEmpty { a.optString("direction") }.uppercase()
            if (decision != "BUY" && decision != "SELL") return false
            if (onlyHigh) {
                val grade = a.optString("quality_grade").uppercase()
                // B+ scalping tetap dinotifikasi: itu sinyal valid dari server.
                if (grade.isNotEmpty() && grade !in setOf("A+", "A", "B+")) return false
            }
            return true
        }
        return lifecycle
    }

    private fun fetchAlerts(url: String): List<JSONObject> {
        val conn = URL(url).openConnection() as HttpURLConnection
        conn.connectTimeout = 8000
        conn.readTimeout = 12000
        conn.setRequestProperty("Accept", "application/json")
        conn.setRequestProperty("User-Agent", "DevoTradeAndroid AlertPoll")
        val text = conn.inputStream.bufferedReader().use { it.readText() }
        val arr = JSONObject(text).optJSONArray("alerts") ?: return emptyList()
        return (0 until arr.length()).mapNotNull { arr.optJSONObject(it) }
    }

    private fun titleOf(a: JSONObject): String {
        val event = a.optString("event").uppercase()
        val dir = a.optString("direction").ifEmpty { a.optString("decision") }.uppercase()
        val mode = a.optString("mode").uppercase()
        val grade = a.optString("quality_grade")
        val label = when (event) {
            "NEW_SIGNAL" -> "Sinyal baru"
            "MOMENTUM" -> "Momentum kuat — pantau entry"
            "ENTRY_FILLED" -> "Entry terisi"
            "HIT_TP1", "TP1_HIT" -> "TP1 tercapai — geser BEP"
            "HIT_TP2", "TP2_HIT" -> "TP2 tercapai"
            "HIT_SL", "SL_HIT" -> "Stop loss kena"
            "HIT_BEP", "BEP_HIT" -> "Break-even kena"
            "MISSED_ENTRY" -> "Entry terlewat — harga sudah jalan"
            "EXPIRED" -> "Setup kedaluwarsa"
            else -> event.ifEmpty { "Update sinyal" }
        }
        val g = if (grade.isNotEmpty()) " [$grade]" else ""
        return "XAUUSD $dir $mode — $label$g".replace("  ", " ").trim()
    }

    private fun bodyOf(a: JSONObject): String {
        val parts = mutableListOf<String>()
        fun add(label: String, key: String) {
            if (a.has(key) && !a.isNull(key)) {
                val v = a.optDouble(key, Double.NaN)
                parts.add(if (v.isNaN()) "$label ${a.opt(key)}" else "$label ${"%.2f".format(v)}")
            }
        }
        add("Entry", "entry_ref"); add("SL", "sl"); add("TP1", "tp1"); add("TP2", "tp2")
        add("Harga", "live_price")
        if (a.has("confidence") && !a.isNull("confidence")) {
            val c = a.optDouble("confidence", -1.0)
            if (c >= 0) parts.add("Conf ${if (c <= 1) (c * 100).toInt() else c.toInt()}%")
        }
        val reason = a.optString("reason").ifEmpty { a.optString("setup_name") }
        if (reason.isNotEmpty()) parts.add(reason.take(90))
        return if (parts.isEmpty()) "Lihat detail di DevoTrade." else parts.joinToString(" | ")
    }

    private fun notifyAlert(a: JSONObject) {
        val id = a.optString("id")
        val body = bodyOf(a)
        val notif = NotificationCompat.Builder(this, CHANNEL_SIGNALS)
            .setSmallIcon(R.drawable.ic_notif)
            .setContentTitle(titleOf(a))
            .setContentText(body)
            .setStyle(NotificationCompat.BigTextStyle().bigText(body))
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setCategory(NotificationCompat.CATEGORY_MESSAGE)
            .setAutoCancel(true)
            .setContentIntent(openAppIntent())
            .build()
        getSystemService(NotificationManager::class.java).notify(id.hashCode(), notif)
    }

    companion object {
        private const val DEFAULT_QUANT = "https://devochat.go.altare.global/quant"
        private const val POLL_MS = 15_000L
        private const val PERSISTENT_ID = 4301
        private const val CHANNEL_SIGNALS = "devotrade_signals_v2"
        private const val CHANNEL_SERVICE = "devotrade_monitor"
        private const val PREFS = "devotrade_bg_alerts"
        private const val KEY_SEEN = "seen_ids"
        private const val KEY_SEEDED = "seeded"
        private const val KEY_LAST_POLL = "last_poll_ms"
    }
}
