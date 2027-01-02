package com.duvansi.duvansi

import android.Manifest
import android.app.Activity
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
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
import java.io.FileOutputStream
import java.util.Locale

class MainActivity : FlutterFragmentActivity() {
    private val deviceChannel = "com.duvansi.app/device"
    private val vaultChannel = "com.duvansi.app/vault"
    private val cameraChannel = "com.duvansi.app/camera"
    private val notifChannel = "com.duvansi.app/notifications"
    private val permChannel = "com.duvansi.app/permissions"
    private val locationChannel = "com.duvansi.app/location"

    private val permReqCode = 20270
    private val pickAvatarReqCode = 20275
    private var pendingPermResult: MethodChannel.Result? = null
    private var pendingAvatarResult: MethodChannel.Result? = null
    private val mainHandler = Handler(Looper.getMainLooper())

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Always ensure high-importance notification channel exists right at startup
        ReminderReceiver.ensureChannel(this)

        val messenger = flutterEngine.dartExecutor.binaryMessenger

        flutterEngine.platformViewsController.registry.registerViewFactory(
            "com.duvansi.app/camera_view",
            DuvansiCameraViewFactory(this),
        )
        flutterEngine.platformViewsController.registry.registerViewFactory(
            "com.duvansi.app/video_view",
            DuvansiVideoPlayerFactory(messenger),
        )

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

        MethodChannel(messenger, permChannel).setMethodCallHandler { call, result ->
            when (call.method) {
                "getStatus" -> result.success(permissionStatusMap())
                "requestAll" -> {
                    val missing = mutableListOf<String>()
                    if (!hasPerm(Manifest.permission.CAMERA)) missing.add(Manifest.permission.CAMERA)
                    if (!hasPerm(Manifest.permission.RECORD_AUDIO)) missing.add(Manifest.permission.RECORD_AUDIO)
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
                        "microphone" -> arrayOf(Manifest.permission.RECORD_AUDIO)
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
                "pickAvatar" -> {
                    pendingAvatarResult = result
                    val intent = Intent(Intent.ACTION_GET_CONTENT).apply {
                        type = "image/*"
                        addCategory(Intent.CATEGORY_OPENABLE)
                    }
                    startActivityForResult(
                        Intent.createChooser(intent, "Chọn ảnh đại diện"),
                        pickAvatarReqCode,
                    )
                }
                else -> result.notImplemented()
            }
        }

        MethodChannel(messenger, cameraChannel).setMethodCallHandler { call, result ->
            val camView = CameraControllerHolder.activeView
            when (call.method) {
                "setZoom" -> {
                    camView?.setZoomRatio((call.argument<Double>("zoomRatio") ?: 1.0).toFloat())
                    result.success(true)
                }
                "setEv" -> {
                    camView?.setEvBias((call.argument<Double>("evBias") ?: 0.0).toFloat())
                    result.success(true)
                }
                "setFlash" -> {
                    camView?.setFlash(call.argument<String>("flashMode") ?: "auto")
                    result.success(true)
                }
                "setConfig" -> {
                    camView?.setAspectAndQuality(
                        call.argument<String>("aspectRatio") ?: "4:3",
                        call.argument<Boolean>("qualityHigh") ?: true,
                    )
                    result.success(true)
                }
                "switchFacing" -> {
                    camView?.switchLensFacing()
                    result.success(true)
                }
                "setFacing" -> {
                    val front = call.argument<Boolean>("front") ?: false
                    camView?.setFacing(front)
                    result.success(true)
                }
                "focusAt" -> {
                    camView?.focusAt(
                        (call.argument<Double>("nx") ?: 0.5).toFloat(),
                        (call.argument<Double>("ny") ?: 0.5).toFloat(),
                        call.argument<Boolean>("lock") ?: false,
                    )
                    result.success(true)
                }
                "setFilter" -> {
                    camView?.setFilter(call.argument<String>("filterId") ?: "original")
                    result.success(true)
                }
                "setLivePhoto" -> {
                    camView?.setLivePhoto(call.argument<Boolean>("enabled") ?: false)
                    result.success(true)
                }
                "setMode" -> {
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
                    val filterId = call.argument<String>("filterId") ?: "original"
                    val mirrorToAlbum = call.argument<Boolean>("mirrorToAlbum") ?: false
                    val livePhoto = call.argument<Boolean>("livePhoto") ?: false
                    val parts = dayKey.split("-")
                    val year = parts.getOrNull(0) ?: "2027"
                    val month = parts.getOrNull(1) ?: "01"
                    val outFile = File(vaultDir(), "originals/$year/$month/${dayKey}_${photoId}.jpg")
                    val thumbFile = File(vaultDir(), "thumbs/$year/$month/${dayKey}_${photoId}_sm.jpg")

                    camView.captureToFile(
                        outFile = outFile,
                        thumbFile = thumbFile,
                        filterId = filterId,
                        livePhoto = livePhoto,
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
                "startVideoRecording" -> {
                    if (camView == null) {
                        result.success(false)
                        return@setMethodCallHandler
                    }
                    val videoId = call.argument<String>("videoId") ?: "vid_${System.currentTimeMillis()}"
                    val dayKey = call.argument<String>("dayKey") ?: "2027-01-01"
                    val filterId = call.argument<String>("filterId") ?: "original"
                    val mirrorToAlbum = call.argument<Boolean>("mirrorToAlbum") ?: false
                    val parts = dayKey.split("-")
                    val year = parts.getOrNull(0) ?: "2027"
                    val month = parts.getOrNull(1) ?: "01"
                    val outFile = File(vaultDir(), "originals/$year/$month/${dayKey}_${videoId}.mp4")
                    val thumbFile = File(vaultDir(), "thumbs/$year/$month/${dayKey}_${videoId}_sm.jpg")

                    val ok = camView.startVideoRecording(
                        outFile = outFile,
                        thumbFile = thumbFile,
                        filterId = filterId,
                        mirrorToAlbum = mirrorToAlbum,
                        onMirror = { f -> mirrorVideoToAlbum2027(f) },
                    )
                    result.success(ok)
                }
                "stopVideoRecording" -> {
                    if (camView == null) {
                        result.success(null)
                        return@setMethodCallHandler
                    }
                    camView.stopVideoRecording { meta ->
                        mainHandler.post { result.success(meta) }
                    }
                }
                else -> result.notImplemented()
            }
        }

        MethodChannel(messenger, notifChannel).setMethodCallHandler { call, result ->
            when (call.method) {
                "scheduleCustomReminders" -> {
                    val items = call.argument<List<Map<String, Any>>>("items") ?: emptyList()
                    val skipToday = call.argument<Boolean>("skipToday") ?: false
                    for (code in 20270..20299) {
                        ReminderReceiver.cancelAlarm(this, code)
                    }
                    items.take(20).forEachIndexed { idx, item ->
                        val enabled = item["enabled"] as? Boolean ?: true
                        if (enabled) {
                            val hour = (item["hour"] as? Number)?.toInt() ?: 20
                            val minute = (item["minute"] as? Number)?.toInt() ?: 0
                            val message = item["message"] as? String ?: "Lưu 1 khoảnh khắc hôm nay nhé."
                            ReminderReceiver.scheduleSingleExact(
                                context = this,
                                requestCode = 20271 + idx,
                                hour = hour,
                                minute = minute,
                                body = message,
                                skipToday = skipToday,
                            )
                        }
                    }
                    result.success(true)
                }
                "cancelTodayReminders" -> {
                    // Reschedule all enabled alarms starting tomorrow (do NOT wipe future days!)
                    ReminderReceiver.rescheduleFromDisk(this, skipToday = true)
                    result.success(true)
                }
                "sendTestNotification" -> {
                    ReminderReceiver.showNotification(
                        context = this,
                        notifId = 20299,
                        title = "Rì Cáp",
                        body = "Thông báo đang hoạt động tốt rồi nhé!",
                    )
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == pickAvatarReqCode) {
            val cb = pendingAvatarResult
            pendingAvatarResult = null
            val uri = data?.data
            if (resultCode != Activity.RESULT_OK || uri == null) {
                cb?.success(null)
                return
            }
            Thread {
                try {
                    val savedPath = saveAvatarSquare(uri)
                    mainHandler.post { cb?.success(savedPath) }
                } catch (_: Exception) {
                    mainHandler.post { cb?.success(null) }
                }
            }.start()
        }
    }

    private fun saveAvatarSquare(uri: Uri): String? {
        val stream = contentResolver.openInputStream(uri) ?: return null
        val src = BitmapFactory.decodeStream(stream)
        stream.close()
        if (src == null) return null
        val size = minOf(src.width, src.height)
        val x = (src.width - size) / 2
        val y = (src.height - size) / 2
        val cropped = Bitmap.createBitmap(src, x, y, size, size)
        if (cropped !== src) src.recycle()
        val scaled = Bitmap.createScaledBitmap(cropped, 512, 512, true)
        if (scaled !== cropped) cropped.recycle()

        val metaDir = File(vaultDir(), "meta").apply { mkdirs() }
        val dst = File(metaDir, "avatar_${System.currentTimeMillis()}.jpg")
        // Clean old avatar files
        metaDir.listFiles()?.forEach { f ->
            if (f.name.startsWith("avatar_") && f.name.endsWith(".jpg")) f.delete()
        }
        FileOutputStream(dst).use { fos ->
            scaled.compress(Bitmap.CompressFormat.JPEG, 90, fos)
        }
        scaled.recycle()
        return dst.absolutePath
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
            "microphone" to hasPerm(Manifest.permission.RECORD_AUDIO),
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

    private fun mirrorVideoToAlbum2027(videoFile: File) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q && videoFile.exists()) {
            val values = ContentValues().apply {
                put(MediaStore.Video.Media.DISPLAY_NAME, videoFile.name)
                put(MediaStore.Video.Media.MIME_TYPE, "video/mp4")
                put(MediaStore.Video.Media.RELATIVE_PATH, "Movies/2027")
                put(MediaStore.Video.Media.IS_PENDING, 1)
            }
            val uri = contentResolver.insert(MediaStore.Video.Media.EXTERNAL_CONTENT_URI, values) ?: return
            contentResolver.openOutputStream(uri)?.use { out ->
                videoFile.inputStream().use { inp -> inp.copyTo(out) }
            }
            values.clear()
            values.put(MediaStore.Video.Media.IS_PENDING, 0)
            contentResolver.update(uri, values, null, null)
        }
    }
}
