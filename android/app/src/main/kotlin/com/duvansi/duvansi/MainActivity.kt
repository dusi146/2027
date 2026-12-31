package com.duvansi.duvansi

import android.Manifest
import android.app.AlarmManager
import android.app.PendingIntent
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.location.Geocoder
import android.location.Location
import android.location.LocationManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.Calendar
import java.util.Locale

class MainActivity : FlutterFragmentActivity() {
    private val deviceChannel = "com.duvansi.app/device"
    private val vaultChannel = "com.duvansi.app/vault"
    private val cameraChannel = "com.duvansi.app/camera"
    private val notifChannel = "com.duvansi.app/notifications"
    private val permChannel = "com.duvansi.app/permissions"
    private val locationChannel = "com.duvansi.app/location"

    private val permReqCode = 20270
    private var pendingPermResult: MethodChannel.Result? = null
    private val mainHandler = Handler(Looper.getMainLooper())

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        // Register real CameraX PlatformView
        flutterEngine.platformViewsController.registry.registerViewFactory(
            "com.duvansi.app/camera_view",
            DuvansiCameraViewFactory(this),
        )

        // 1. Device Capability Detection (silent under-the-hood optimization)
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

        // 2. Permissions Hub (request all once + live status for Tôi tab)
        MethodChannel(messenger, permChannel).setMethodCallHandler { call, result ->
            when (call.method) {
                "getStatus" -> result.success(permissionStatusMap())
                "requestAll" -> {
                    val missing = mutableListOf<String>()
                    if (!hasPerm(Manifest.permission.CAMERA)) missing.add(Manifest.permission.CAMERA)
                    if (!hasPerm(Manifest.permission.ACCESS_FINE_LOCATION)) {
                        missing.add(Manifest.permission.ACCESS_FINE_LOCATION)
                        missing.add(Manifest.permission.ACCESS_COARSE_LOCATION)
                    }
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
                        !hasPerm(Manifest.permission.POST_NOTIFICATIONS)
                    ) {
                        missing.add(Manifest.permission.POST_NOTIFICATIONS)
                    }
                    if (missing.isEmpty()) {
                        result.success(permissionStatusMap())
                    } else {
                        pendingPermResult = result
                        ActivityCompat.requestPermissions(this, missing.toTypedArray(), permReqCode)
                    }
                }
                "requestSingle" -> {
                    val key = call.argument<String>("key") ?: ""
                    val perms = when (key) {
                        "camera" -> arrayOf(Manifest.permission.CAMERA)
                        "location" -> arrayOf(
                            Manifest.permission.ACCESS_FINE_LOCATION,
                            Manifest.permission.ACCESS_COARSE_LOCATION,
                        )
                        "notifications" -> if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                            arrayOf(Manifest.permission.POST_NOTIFICATIONS)
                        } else emptyArray()
                        else -> emptyArray()
                    }
                    if (perms.isEmpty()) {
                        result.success(permissionStatusMap())
                    } else {
                        pendingPermResult = result
                        ActivityCompat.requestPermissions(this, perms, permReqCode)
                    }
                }
                "openAppSettings" -> {
                    val intent = Intent(
                        Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                        Uri.fromParts("package", packageName, null),
                    )
                    startActivity(intent)
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }

        // 3. Location lookup (saves coordinates + readable label with each photo)
        MethodChannel(messenger, locationChannel).setMethodCallHandler { call, result ->
            when (call.method) {
                "getCurrentLocation" -> {
                    Thread {
                        val locMap = fetchBestLocation()
                        mainHandler.post { result.success(locMap) }
                    }.start()
                }
                else -> result.notImplemented()
            }
        }

        // 4. Private App Vault (`context.filesDir/vault/`)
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
                else -> result.notImplemented()
            }
        }

        // 5. Real CameraX controls & capture straight into Vault (+ optional Album 2027)
        MethodChannel(messenger, cameraChannel).setMethodCallHandler { call, result ->
            val camView = CameraControllerHolder.activeView
            when (call.method) {
                "setZoom" -> {
                    val z = (call.argument<Double>("zoomRatio") ?: 1.0).toFloat()
                    camView?.setZoomRatio(z)
                    result.success(true)
                }
                "setEv" -> {
                    val ev = (call.argument<Double>("evBias") ?: 0.0).toFloat()
                    camView?.setEvBias(ev)
                    result.success(true)
                }
                "setFlash" -> {
                    camView?.setFlash(call.argument<String>("flashMode") ?: "auto")
                    result.success(true)
                }
                "setConfig" -> {
                    val aspect = call.argument<String>("aspectRatio") ?: "4:3"
                    val high = call.argument<Boolean>("qualityHigh") ?: true
                    camView?.setAspectAndQuality(aspect, high)
                    result.success(true)
                }
                "switchFacing" -> {
                    camView?.switchLensFacing()
                    result.success(true)
                }
                "focusAt" -> {
                    val nx = (call.argument<Double>("nx") ?: 0.5).toFloat()
                    val ny = (call.argument<Double>("ny") ?: 0.5).toFloat()
                    val lock = call.argument<Boolean>("lock") ?: false
                    camView?.focusAt(nx, ny, lock)
                    result.success(true)
                }
                "restartCamera" -> {
                    camView?.startCamera()
                    result.success(true)
                }
                "capturePhoto" -> {
                    if (camView == null) {
                        result.error("NO_CAMERA", "Camera preview not attached", null)
                        return@setMethodCallHandler
                    }
                    val photoId = call.argument<String>("photoId") ?: "ph_${System.currentTimeMillis()}"
                    val dayKey = call.argument<String>("dayKey") ?: "2027-01-01"
                    val mirrorToAlbum = call.argument<Boolean>("mirrorToAlbum") ?: false
                    val parts = dayKey.split("-")
                    val year = parts.getOrNull(0) ?: "2027"
                    val month = parts.getOrNull(1) ?: "01"
                    val outFile = File(vaultDir(), "originals/$year/$month/${dayKey}_${photoId}.jpg")
                    val thumbFile = File(vaultDir(), "thumbs/$year/$month/${dayKey}_${photoId}_sm.jpg")

                    camView.captureToFile(
                        outFile = outFile,
                        thumbFile = thumbFile,
                        onSuccess = { meta ->
                            if (mirrorToAlbum) {
                                try {
                                    mirrorToAlbum2027(outFile.name, outFile.readBytes())
                                } catch (_: Exception) {
                                }
                            }
                            mainHandler.post { result.success(meta) }
                        },
                        onError = { err ->
                            mainHandler.post { result.error("CAPTURE_ERR", err, null) }
                        },
                    )
                }
                else -> result.notImplemented()
            }
        }

        // 6. Dynamic customizable daily reminders
        MethodChannel(messenger, notifChannel).setMethodCallHandler { call, result ->
            when (call.method) {
                "scheduleCustomReminders" -> {
                    val items = call.argument<List<Map<String, Any>>>("items") ?: emptyList()
                    val skipToday = call.argument<Boolean>("skipToday") ?: false
                    // Clear previous range of alarms
                    for (code in 20270..20299) {
                        cancelAlarm(code)
                    }
                    items.take(20).forEachIndexed { idx, item ->
                        val enabled = item["enabled"] as? Boolean ?: true
                        if (enabled) {
                            val hour = (item["hour"] as? Number)?.toInt() ?: 20
                            val minute = (item["minute"] as? Number)?.toInt() ?: 0
                            val message = item["message"] as? String ?: "Lưu 1 khoảnh khắc hôm nay nhé."
                            scheduleAlarm(
                                requestCode = 20271 + idx,
                                hour = hour,
                                minute = minute,
                                skipToday = skipToday,
                                body = message,
                            )
                        }
                    }
                    result.success(true)
                }
                "cancelTodayReminders" -> {
                    for (code in 20270..20299) {
                        cancelAlarm(code)
                    }
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == permReqCode) {
            pendingPermResult?.success(permissionStatusMap())
            pendingPermResult = null
            // Rebind CameraX immediately once CAMERA is granted
            if (hasPerm(Manifest.permission.CAMERA)) {
                CameraControllerHolder.activeView?.startCamera()
            }
        }
    }

    private fun hasPerm(p: String): Boolean =
        ContextCompat.checkSelfPermission(this, p) == PackageManager.PERMISSION_GRANTED

    private fun permissionStatusMap(): Map<String, Boolean> {
        val notifOk = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            hasPerm(Manifest.permission.POST_NOTIFICATIONS)
        } else true
        return mapOf(
            "camera" to hasPerm(Manifest.permission.CAMERA),
            "location" to (hasPerm(Manifest.permission.ACCESS_FINE_LOCATION) ||
                hasPerm(Manifest.permission.ACCESS_COARSE_LOCATION)),
            "notifications" to notifOk,
        )
    }

    private fun fetchBestLocation(): Map<String, Any?>? {
        if (!hasPerm(Manifest.permission.ACCESS_FINE_LOCATION) &&
            !hasPerm(Manifest.permission.ACCESS_COARSE_LOCATION)
        ) return null
        return try {
            val lm = getSystemService(Context.LOCATION_SERVICE) as LocationManager
            val providers = lm.getProviders(true)
            var best: Location? = null
            for (p in providers) {
                val l = lm.getLastKnownLocation(p) ?: continue
                if (best == null || l.accuracy < best.accuracy) {
                    best = l
                }
            }
            if (best == null && Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                val targetProvider = when {
                    Build.VERSION.SDK_INT >= Build.VERSION_CODES.S &&
                        lm.isProviderEnabled(LocationManager.FUSED_PROVIDER) -> LocationManager.FUSED_PROVIDER
                    lm.isProviderEnabled(LocationManager.NETWORK_PROVIDER) -> LocationManager.NETWORK_PROVIDER
                    lm.isProviderEnabled(LocationManager.GPS_PROVIDER) -> LocationManager.GPS_PROVIDER
                    else -> null
                }
                if (targetProvider != null) {
                    val latch = java.util.concurrent.CountDownLatch(1)
                    try {
                        lm.getCurrentLocation(
                            targetProvider,
                            null,
                            ContextCompat.getMainExecutor(this),
                        ) { loc ->
                            best = loc
                            latch.countDown()
                        }
                        latch.await(2500, java.util.concurrent.TimeUnit.MILLISECONDS)
                    } catch (_: Exception) {
                    }
                }
            }
            best?.let { loc ->
                var label: String? = null
                try {
                    val geo = Geocoder(this, Locale.forLanguageTag("vi-VN"))
                    @Suppress("DEPRECATION")
                    val list = geo.getFromLocation(loc.latitude, loc.longitude, 1)
                    val addr = list?.firstOrNull()
                    if (addr != null) {
                        val parts = listOfNotNull(
                            addr.subLocality ?: addr.thoroughfare,
                            addr.subAdminArea ?: addr.locality,
                        ).distinct()
                        if (parts.isNotEmpty()) label = parts.joinToString(", ")
                    }
                } catch (_: Exception) {
                }
                mapOf(
                    "lat" to loc.latitude,
                    "lng" to loc.longitude,
                    "label" to (label ?: "${"%.4f".format(loc.latitude)}, ${"%.4f".format(loc.longitude)}"),
                )
            }
        } catch (_: Exception) {
            null
        }
    }

    private fun vaultDir(): File = File(filesDir, "vault").apply { mkdirs() }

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
