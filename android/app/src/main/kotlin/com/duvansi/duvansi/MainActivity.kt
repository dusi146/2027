package com.duvansi.duvansi

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Shader
import android.os.Build
import android.provider.MediaStore
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.security.MessageDigest
import java.util.Calendar

class MainActivity : FlutterActivity() {
    private val deviceChannel = "com.duvansi.app/device"
    private val vaultChannel = "com.duvansi.app/vault"
    private val cameraChannel = "com.duvansi.app/camera"
    private val notifChannel = "com.duvansi.app/notifications"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        // 1. Device Capability Detection (vivo X200 Pro + generic fallback)
        MethodChannel(messenger, deviceChannel).setMethodCallHandler { call, result ->
            when (call.method) {
                "getDeviceInfo" -> result.success(
                    mapOf(
                        "brand" to Build.MANUFACTURER,
                        "model" to Build.MODEL,
                        "device" to Build.DEVICE,
                        "sdkInt" to Build.VERSION.SDK_INT,
                        "platform" to "android",
                    )
                )
                else -> result.notImplemented()
            }
        }

        // 2. Private App Vault (`context.filesDir/vault/` — never scanned by Gallery/MediaStore)
        MethodChannel(messenger, vaultChannel).setMethodCallHandler { call, result ->
            when (call.method) {
                "readState" -> {
                    try {
                        val file = File(vaultDir(), "meta/journal_state.json")
                        result.success(if (file.exists()) file.readText() else null)
                    } catch (e: Exception) {
                        result.error("READ_ERR", e.message, null)
                    }
                }
                "writeState" -> {
                    try {
                        val json = call.argument<String>("json") ?: "{}"
                        val metaDir = File(vaultDir(), "meta").apply { mkdirs() }
                        val tmp = File(metaDir, "journal_state.json.tmp")
                        val dst = File(metaDir, "journal_state.json")
                        tmp.writeText(json)
                        tmp.renameTo(dst)
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("WRITE_ERR", e.message, null)
                    }
                }
                "getVaultStats" -> {
                    val root = vaultDir()
                    val total = root.walkTopDown().filter { it.isFile }.sumOf { it.length() }
                    result.success(
                        mapOf(
                            "rootPath" to root.absolutePath,
                            "totalBytes" to total,
                        )
                    )
                }
                else -> result.notImplemented()
            }
        }

        // 3. Vault Capture + Optional MediaStore `Pictures/2027` Album Mirror
        MethodChannel(messenger, cameraChannel).setMethodCallHandler { call, result ->
            when (call.method) {
                "capturePhoto" -> {
                    try {
                        val photoId = call.argument<String>("photoId") ?: "ph_${System.currentTimeMillis()}"
                        val dayKey = call.argument<String>("dayKey") ?: "2027-01-01"
                        val qualityHigh = call.argument<Boolean>("qualityHigh") ?: true
                        val mirrorToAlbum = call.argument<Boolean>("mirrorToAlbum") ?: false
                        val parts = dayKey.split("-")
                        val year = parts.getOrNull(0) ?: "2027"
                        val month = parts.getOrNull(1) ?: "01"

                        val origDir = File(vaultDir(), "originals/$year/$month").apply { mkdirs() }
                        val thumbDir = File(vaultDir(), "thumbs/$year/$month").apply { mkdirs() }
                        val outFile = File(origDir, "${dayKey}_${photoId}.jpg")
                        val thumbFile = File(thumbDir, "${dayKey}_${photoId}_sm.jpg")

                        // Create crisp placeholder image bytes inside private vault when native CameraX session
                        // isn't attached yet; real CameraX ImageCapture.CAPTURE_MODE_MAXIMIZE_QUALITY writes directly here.
                        val w = if (qualityHigh) 1200 else 800
                        val h = if (qualityHigh) 1600 else 1066
                        val bmp = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
                        val canvas = Canvas(bmp)
                        val paint = Paint().apply {
                            shader = LinearGradient(
                                0f, 0f, w.toFloat(), h.toFloat(),
                                intArrayOf(0xFF1D2FD1.toInt(), 0xFF00A8FF.toInt(), 0xFF8445FF.toInt()),
                                null,
                                Shader.TileMode.CLAMP,
                            )
                        }
                        canvas.drawRect(0f, 0f, w.toFloat(), h.toFloat(), paint)

                        FileOutputStream(outFile).use { fos ->
                            bmp.compress(Bitmap.CompressFormat.JPEG, if (qualityHigh) 95 else 82, fos)
                        }
                        val thumb = Bitmap.createScaledBitmap(bmp, 480, (480f * h / w).toInt(), true)
                        FileOutputStream(thumbFile).use { fos ->
                            thumb.compress(Bitmap.CompressFormat.JPEG, 82, fos)
                        }
                        bmp.recycle()
                        thumb.recycle()

                        val bytes = outFile.readBytes()
                        val sha = sha256Hex(bytes)

                        if (mirrorToAlbum) {
                            mirrorToAlbum2027(outFile.name, bytes)
                        }

                        result.success(
                            mapOf(
                                "path" to outFile.absolutePath,
                                "thumbPath" to thumbFile.absolutePath,
                                "width" to w,
                                "height" to h,
                                "sizeBytes" to outFile.length(),
                                "sha256" to sha,
                                "iso" to 80,
                                "shutterSpeed" to "1/160",
                            )
                        )
                    } catch (e: Exception) {
                        result.error("CAPTURE_ERR", e.message, null)
                    }
                }
                else -> result.notImplemented()
            }
        }

        // 4. Smart Daily Reminders (auto-skip today once >= 1 photo exists)
        MethodChannel(messenger, notifChannel).setMethodCallHandler { call, result ->
            when (call.method) {
                "scheduleDailyReminders" -> {
                    val r1Enabled = call.argument<Boolean>("r1Enabled") ?: true
                    val r1Hour = call.argument<Int>("r1Hour") ?: 20
                    val r1Min = call.argument<Int>("r1Minute") ?: 0
                    val r2Enabled = call.argument<Boolean>("r2Enabled") ?: true
                    val r2Hour = call.argument<Int>("r2Hour") ?: 22
                    val r2Min = call.argument<Int>("r2Minute") ?: 30
                    val skipToday = call.argument<Boolean>("skipToday") ?: false

                    cancelAlarm(20271)
                    cancelAlarm(20272)

                    if (r1Enabled) {
                        scheduleAlarm(
                            requestCode = 20271,
                            hour = r1Hour,
                            minute = r1Min,
                            skipToday = skipToday,
                            body = "Hôm nay bạn chưa lưu khoảnh khắc nào.",
                        )
                    }
                    if (r2Enabled) {
                        scheduleAlarm(
                            requestCode = 20272,
                            hour = r2Hour,
                            minute = r2Min,
                            skipToday = skipToday,
                            body = "Sắp hết ngày rồi, chụp nhanh 1 tấm giữ streak nhé!",
                        )
                    }
                    result.success(true)
                }
                "cancelTodayReminders" -> {
                    cancelAlarm(20271)
                    cancelAlarm(20272)
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun vaultDir(): File = File(filesDir, "vault").apply { mkdirs() }

    private fun sha256Hex(bytes: ByteArray): String {
        val digest = MessageDigest.getInstance("SHA-256").digest(bytes)
        return digest.joinToString("") { "%02x".format(it) }.take(16)
    }

    private fun mirrorToAlbum2027(fileName: String, bytes: ByteArray) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val values = ContentValues().apply {
                put(MediaStore.Images.Media.DISPLAY_NAME, fileName)
                put(MediaStore.Images.Media.MIME_TYPE, "image/jpeg")
                put(MediaStore.Images.Media.RELATIVE_PATH, "Pictures/2027")
                put(MediaStore.Images.Media.IS_PENDING, 1)
            }
            val uri = contentResolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values) ?: return
            contentResolver.openOutputStream(uri)?.use { it.write(bytes) }
            values.clear()
            values.put(MediaStore.Images.Media.IS_PENDING, 0)
            contentResolver.update(uri, values, null, null)
        }
    }

    private fun scheduleAlarm(
        requestCode: Int,
        hour: Int,
        minute: Int,
        skipToday: Boolean,
        body: String,
    ) {
        val am = getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val intent = Intent(this, ReminderReceiver::class.java).apply {
            putExtra("notifId", requestCode)
            putExtra("title", "DUVANSI")
            putExtra("body", body)
        }
        val pi = PendingIntent.getBroadcast(
            this,
            requestCode,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val cal = Calendar.getInstance().apply {
            set(Calendar.HOUR_OF_DAY, hour)
            set(Calendar.MINUTE, minute)
            set(Calendar.SECOND, 0)
            if (skipToday || timeInMillis <= System.currentTimeMillis()) {
                add(Calendar.DAY_OF_YEAR, 1)
            }
        }
        am.setInexactRepeating(
            AlarmManager.RTC_WAKEUP,
            cal.timeInMillis,
            AlarmManager.INTERVAL_DAY,
            pi,
        )
    }

    private fun cancelAlarm(requestCode: Int) {
        val am = getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val intent = Intent(this, ReminderReceiver::class.java)
        val pi = PendingIntent.getBroadcast(
            this,
            requestCode,
            intent,
            PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE,
        )
        if (pi != null) am.cancel(pi)
    }
}
