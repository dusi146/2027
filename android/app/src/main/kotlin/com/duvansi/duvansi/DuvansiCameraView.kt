package com.duvansi.duvansi

import android.Manifest
import android.annotation.SuppressLint
import android.content.Context
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.hardware.camera2.CaptureRequest
import android.media.MediaMetadataRetriever
import android.os.Handler
import android.os.Looper
import android.view.View
import androidx.annotation.OptIn
import androidx.camera.camera2.interop.Camera2Interop
import androidx.camera.camera2.interop.ExperimentalCamera2Interop
import androidx.camera.core.AspectRatio
import androidx.camera.core.Camera
import androidx.camera.core.CameraSelector
import androidx.camera.core.FocusMeteringAction
import androidx.camera.core.ImageCapture
import androidx.camera.core.ImageCaptureException
import androidx.camera.core.Preview
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.camera.video.FallbackStrategy
import androidx.camera.video.FileOutputOptions
import androidx.camera.video.Quality
import androidx.camera.video.QualitySelector
import androidx.camera.video.Recorder
import androidx.camera.video.Recording
import androidx.camera.video.VideoCapture
import androidx.camera.video.VideoRecordEvent
import androidx.camera.view.PreviewView
import androidx.core.content.ContextCompat
import androidx.exifinterface.media.ExifInterface
import androidx.lifecycle.LifecycleOwner
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory
import java.io.File
import java.io.FileOutputStream
import java.security.MessageDigest
import java.util.concurrent.CountDownLatch
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicReference

object CameraControllerHolder {
    @Volatile
    var activeView: DuvansiCameraView? = null
}

class DuvansiCameraViewFactory(
    private val lifecycleOwner: LifecycleOwner,
) : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
    override fun create(context: Context, viewId: Int, args: Any?): PlatformView {
        val view = DuvansiCameraView(context, lifecycleOwner)
        CameraControllerHolder.activeView = view
        return view
    }
}

class DuvansiCameraView(
    private val context: Context,
    private val lifecycleOwner: LifecycleOwner,
) : PlatformView {
    private val previewView = PreviewView(context).apply {
        scaleType = PreviewView.ScaleType.FILL_CENTER
        implementationMode = PreviewView.ImplementationMode.COMPATIBLE
    }

    private val captureExecutor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())
    private var cameraProvider: ProcessCameraProvider? = null
    private var camera: Camera? = null
    private var imageCapture: ImageCapture? = null
    private var videoCapture: VideoCapture<Recorder>? = null
    private var activeRecording: Recording? = null
    private var lensFacing: Int = CameraSelector.LENS_FACING_BACK
    private var aspectRatioMode: String = "4:3"
    private var flashModeStr: String = "auto"
    private var qualityHigh: Boolean = true
    private var pendingZoom: Float = 1.0f
    private var activeFilterId: String = "original"
    private var livePhotoEnabled: Boolean = false

    private var pendingVideoOutFile: File? = null
    private var pendingVideoThumbFile: File? = null
    private var pendingVideoFilterId: String = "original"
    private var pendingVideoMirror: Boolean = false
    private var pendingStopCallback: ((Map<String, Any>?) -> Unit)? = null
    private var pendingMirrorHandler: ((File) -> Unit)? = null
    private var videoStartTimeMs: Long = 0L

    init {
        startCamera()
    }

    override fun getView(): View = previewView

    override fun dispose() {
        try {
            activeRecording?.stop()
        } catch (_: Exception) {
        }
        activeRecording = null
        if (CameraControllerHolder.activeView === this) {
            CameraControllerHolder.activeView = null
        }
        try {
            cameraProvider?.unbindAll()
        } catch (_: Exception) {
        }
        captureExecutor.shutdown()
    }

    @OptIn(ExperimentalCamera2Interop::class)
    fun startCamera() {
        val future = ProcessCameraProvider.getInstance(context)
        future.addListener({
            try {
                val provider = future.get()
                cameraProvider = provider
                provider.unbindAll()

                val targetAspect = if (aspectRatioMode == "16:9") {
                    AspectRatio.RATIO_16_9
                } else {
                    AspectRatio.RATIO_4_3
                }

                val previewBuilder = Preview.Builder()
                    .setTargetAspectRatio(targetAspect)
                val preview = previewBuilder.build().also {
                    it.surfaceProvider = previewView.surfaceProvider
                }

                val capBuilder = ImageCapture.Builder()
                    .setCaptureMode(ImageCapture.CAPTURE_MODE_MAXIMIZE_QUALITY)
                    .setTargetAspectRatio(targetAspect)
                    .setFlashMode(mapFlashMode(flashModeStr))
                    .setJpegQuality(if (qualityHigh) 95 else 84)

                // Enable optical image stabilization when hardware supports it (vivo X200 Pro, etc.)
                try {
                    val ext = Camera2Interop.Extender(capBuilder)
                    ext.setCaptureRequestOption(
                        CaptureRequest.LENS_OPTICAL_STABILIZATION_MODE,
                        CaptureRequest.LENS_OPTICAL_STABILIZATION_MODE_ON,
                    )
                    ext.setCaptureRequestOption(
                        CaptureRequest.CONTROL_VIDEO_STABILIZATION_MODE,
                        CaptureRequest.CONTROL_VIDEO_STABILIZATION_MODE_OFF,
                    )
                } catch (_: Exception) {
                }

                val capture = capBuilder.build()
                imageCapture = capture

                val selector = CameraSelector.Builder()
                    .requireLensFacing(lensFacing)
                    .build()

                val qualitySelector = QualitySelector.fromOrderedList(
                    listOf(Quality.FHD, Quality.HD, Quality.SD),
                    FallbackStrategy.lowerQualityOrHigherThan(Quality.HD),
                )
                val recorder = Recorder.Builder()
                    .setQualitySelector(qualitySelector)
                    .build()
                val vidCapture = VideoCapture.withOutput(recorder)

                val bound = try {
                    videoCapture = vidCapture
                    provider.bindToLifecycle(lifecycleOwner, selector, preview, capture, vidCapture)
                } catch (_: Exception) {
                    // Graceful fallback for devices that do not support 3 concurrent surfaces
                    videoCapture = null
                    provider.unbindAll()
                    provider.bindToLifecycle(lifecycleOwner, selector, preview, capture)
                }
                camera = bound
                setZoomRatio(pendingZoom)
            } catch (_: Exception) {
                // Gracefully swallow on devices without camera permission yet
            }
        }, ContextCompat.getMainExecutor(context))
    }

    fun setZoomRatio(requested: Float) {
        pendingZoom = requested
        val cam = camera ?: return
        val state = cam.cameraInfo.zoomState.value ?: return
        val clamped = requested.coerceIn(state.minZoomRatio, state.maxZoomRatio)
        cam.cameraControl.setZoomRatio(clamped)
    }

    fun setEvBias(ev: Float) {
        val cam = camera ?: return
        val exp = cam.cameraInfo.exposureState
        if (!exp.isExposureCompensationSupported) return
        val step = exp.exposureCompensationStep.toFloat()
        if (step <= 0f) return
        val idx = (ev / step).toInt()
            .coerceIn(exp.exposureCompensationRange.lower, exp.exposureCompensationRange.upper)
        cam.cameraControl.setExposureCompensationIndex(idx)
    }

    fun setFlash(mode: String) {
        flashModeStr = mode
        imageCapture?.flashMode = mapFlashMode(mode)
    }

    fun setFilter(filterId: String) {
        activeFilterId = filterId
    }

    fun setLivePhoto(enabled: Boolean) {
        livePhotoEnabled = enabled
    }

    fun setAspectAndQuality(aspect: String, high: Boolean) {
        val needsRebind = aspect != aspectRatioMode || high != qualityHigh
        aspectRatioMode = aspect
        qualityHigh = high
        if (needsRebind) startCamera()
    }

    fun switchLensFacing() {
        lensFacing = if (lensFacing == CameraSelector.LENS_FACING_BACK) {
            CameraSelector.LENS_FACING_FRONT
        } else {
            CameraSelector.LENS_FACING_BACK
        }
        startCamera()
    }

    fun focusAt(nx: Float, ny: Float, lock: Boolean) {
        val cam = camera ?: return
        val factory = previewView.meteringPointFactory
        val point = factory.createPoint(
            (nx * previewView.width).coerceIn(0f, previewView.width.toFloat()),
            (ny * previewView.height).coerceIn(0f, previewView.height.toFloat()),
        )
        val builder = FocusMeteringAction.Builder(
            point,
            FocusMeteringAction.FLAG_AF or FocusMeteringAction.FLAG_AE,
        )
        if (lock) {
            builder.disableAutoCancel()
        } else {
            builder.setAutoCancelDuration(3, TimeUnit.SECONDS)
        }
        cam.cameraControl.startFocusAndMetering(builder.build())
    }

    @SuppressLint("MissingPermission")
    fun captureToFile(
        outFile: File,
        thumbFile: File,
        filterId: String = "original",
        livePhoto: Boolean = false,
        onSuccess: (Map<String, Any>) -> Unit,
        onError: (String) -> Unit,
    ) {
        val capture = imageCapture
        if (capture == null) {
            onError("CAMERA_NOT_READY")
            return
        }
        outFile.parentFile?.mkdirs()
        thumbFile.parentFile?.mkdirs()

        // Optional Motion/Live clip (1.8s MP4 alongside sharp JPEG)
        val shouldRecordLive = (livePhoto || livePhotoEnabled) && videoCapture != null && activeRecording == null
        val liveFile = if (shouldRecordLive) {
            File(outFile.parentFile, outFile.nameWithoutExtension + "_live.mp4")
        } else null
        val liveDoneLatch = if (shouldRecordLive) CountDownLatch(1) else null
        val livePathRef = AtomicReference<String?>(null)
        var liveRecording: Recording? = null

        if (shouldRecordLive && liveFile != null) {
            try {
                val opts = FileOutputOptions.Builder(liveFile).build()
                var pending = videoCapture!!.output.prepareRecording(context, opts)
                if (hasAudioPermission()) {
                    pending = pending.withAudioEnabled()
                }
                liveRecording = pending.start(ContextCompat.getMainExecutor(context)) { event ->
                    if (event is VideoRecordEvent.Finalize) {
                        if (!event.hasError() && liveFile.exists() && liveFile.length() > 1024L) {
                            livePathRef.set(liveFile.absolutePath)
                        } else {
                            liveFile.delete()
                        }
                        liveDoneLatch?.countDown()
                    }
                }
                mainHandler.postDelayed({
                    try {
                        liveRecording?.stop()
                    } catch (_: Exception) {
                        liveDoneLatch?.countDown()
                    }
                }, 1800L)
            } catch (_: Exception) {
                liveDoneLatch?.countDown()
            }
        }

        val outputOptions = ImageCapture.OutputFileOptions.Builder(outFile).build()
        capture.takePicture(
            outputOptions,
            captureExecutor,
            object : ImageCapture.OnImageSavedCallback {
                override fun onImageSaved(outputFileResults: ImageCapture.OutputFileResults) {
                    try {
                        val exif = ExifInterface(outFile.absolutePath)
                        val orientation = exif.getAttributeInt(
                            ExifInterface.TAG_ORIENTATION,
                            ExifInterface.ORIENTATION_NORMAL,
                        )
                        val iso = exif.getAttributeInt(ExifInterface.TAG_PHOTOGRAPHIC_SENSITIVITY, 80)
                        val expTime = exif.getAttribute(ExifInterface.TAG_EXPOSURE_TIME)
                        val shutterStr = formatShutter(expTime)

                        if (filterId != "original") {
                            bakeFilterToFile(outFile, orientation, filterId)
                        }

                        // Decode bounded thumbnail & fix rotation
                        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
                        BitmapFactory.decodeFile(outFile.absolutePath, bounds)
                        var w = bounds.outWidth
                        var h = bounds.outHeight
                        val sample = maxOf(1, maxOf(w, h) / 960)
                        val bmpOpts = BitmapFactory.Options().apply { inSampleSize = sample }
                        var bmp = BitmapFactory.decodeFile(outFile.absolutePath, bmpOpts)
                        if (bmp != null) {
                            val rot = if (filterId != "original") 0f else when (orientation) {
                                ExifInterface.ORIENTATION_ROTATE_90 -> 90f
                                ExifInterface.ORIENTATION_ROTATE_180 -> 180f
                                ExifInterface.ORIENTATION_ROTATE_270 -> 270f
                                else -> 0f
                            }
                            if (rot != 0f) {
                                val m = Matrix().apply { postRotate(rot) }
                                val rotated = Bitmap.createBitmap(bmp, 0, 0, bmp.width, bmp.height, m, true)
                                if (rotated !== bmp) bmp.recycle()
                                bmp = rotated
                                val tmp = w
                                w = h
                                h = tmp
                            }
                            val targetW = 480
                            val targetH = (targetW.toFloat() * bmp.height / maxOf(1, bmp.width)).toInt().coerceAtLeast(1)
                            val thumb = Bitmap.createScaledBitmap(bmp, targetW, targetH, true)
                            FileOutputStream(thumbFile).use { fos ->
                                thumb.compress(Bitmap.CompressFormat.JPEG, 82, fos)
                            }
                            thumb.recycle()
                            bmp.recycle()
                        }

                        // Wait briefly for Live/Motion clip finalization (max 2.6s)
                        liveDoneLatch?.await(2600L, TimeUnit.MILLISECONDS)

                        val bytes = outFile.readBytes()
                        val sha = MessageDigest.getInstance("SHA-256")
                            .digest(bytes)
                            .joinToString("") { "%02x".format(it) }
                            .take(16)

                        val res = mutableMapOf<String, Any>(
                            "path" to outFile.absolutePath,
                            "thumbPath" to thumbFile.absolutePath,
                            "width" to maxOf(1, w),
                            "height" to maxOf(1, h),
                            "sizeBytes" to outFile.length(),
                            "sha256" to sha,
                            "iso" to iso,
                            "shutterSpeed" to shutterStr,
                        )
                        livePathRef.get()?.let { lp ->
                            res["liveVideoPath"] = lp
                        }
                        onSuccess(res)
                    } catch (e: Exception) {
                        onError(e.message ?: "POST_PROCESS_ERROR")
                    }
                }

                override fun onError(exception: ImageCaptureException) {
                    try {
                        liveRecording?.stop()
                    } catch (_: Exception) {
                    }
                    onError(exception.message ?: "CAPTURE_FAILED")
                }
            },
        )
    }

    @SuppressLint("MissingPermission")
    fun startVideoRecording(
        outFile: File,
        thumbFile: File,
        filterId: String,
        mirrorToAlbum: Boolean,
        onMirror: (File) -> Unit,
    ): Boolean {
        val vc = videoCapture ?: return false
        if (activeRecording != null) return false
        outFile.parentFile?.mkdirs()
        thumbFile.parentFile?.mkdirs()

        pendingVideoOutFile = outFile
        pendingVideoThumbFile = thumbFile
        pendingVideoFilterId = filterId
        pendingVideoMirror = mirrorToAlbum
        pendingMirrorHandler = onMirror
        videoStartTimeMs = System.currentTimeMillis()

        return try {
            val opts = FileOutputOptions.Builder(outFile).build()
            var pending = vc.output.prepareRecording(context, opts)
            if (hasAudioPermission()) {
                pending = pending.withAudioEnabled()
            }
            activeRecording = pending.start(ContextCompat.getMainExecutor(context)) { event ->
                if (event is VideoRecordEvent.Finalize) {
                    activeRecording = null
                    val cb = pendingStopCallback
                    pendingStopCallback = null
                    if (event.hasError() || !outFile.exists() || outFile.length() <= 1024L) {
                        cb?.invoke(null)
                    } else {
                        captureExecutor.execute {
                            val meta = buildVideoMetadata(
                                outFile,
                                thumbFile,
                                pendingVideoFilterId,
                                System.currentTimeMillis() - videoStartTimeMs,
                            )
                            if (pendingVideoMirror) {
                                try {
                                    pendingMirrorHandler?.invoke(outFile)
                                } catch (_: Exception) {
                                }
                            }
                            cb?.invoke(meta)
                        }
                    }
                }
            }
            true
        } catch (_: Exception) {
            activeRecording = null
            false
        }
    }

    fun stopVideoRecording(callback: (Map<String, Any>?) -> Unit) {
        val rec = activeRecording
        if (rec == null) {
            callback(null)
            return
        }
        pendingStopCallback = callback
        try {
            rec.stop()
        } catch (_: Exception) {
            activeRecording = null
            pendingStopCallback = null
            callback(null)
        }
    }

    private fun buildVideoMetadata(
        videoFile: File,
        thumbFile: File,
        filterId: String,
        fallbackDurationMs: Long,
    ): Map<String, Any> {
        var width = 1080
        var height = 1920
        var durationMs = fallbackDurationMs
        val retriever = MediaMetadataRetriever()
        try {
            retriever.setDataSource(videoFile.absolutePath)
            durationMs = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)
                ?.toLongOrNull() ?: fallbackDurationMs
            width = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_WIDTH)
                ?.toIntOrNull() ?: width
            height = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_HEIGHT)
                ?.toIntOrNull() ?: height
            val frame = retriever.getFrameAtTime(0, MediaMetadataRetriever.OPTION_CLOSEST_SYNC)
            if (frame != null) {
                val filtered = if (filterId != "original") applyFilterToBitmap(frame, filterId) else frame
                if (filtered !== frame) frame.recycle()
                val targetW = 480
                val targetH = (targetW.toFloat() * filtered.height / maxOf(1, filtered.width))
                    .toInt()
                    .coerceAtLeast(1)
                val thumb = Bitmap.createScaledBitmap(filtered, targetW, targetH, true)
                FileOutputStream(thumbFile).use { fos ->
                    thumb.compress(Bitmap.CompressFormat.JPEG, 84, fos)
                }
                thumb.recycle()
                filtered.recycle()
            }
        } catch (_: Exception) {
        } finally {
            try {
                retriever.release()
            } catch (_: Exception) {
            }
        }
        val sha = try {
            val md = MessageDigest.getInstance("SHA-256")
            videoFile.inputStream().use { input ->
                val buf = ByteArray(8192)
                var n = input.read(buf)
                while (n > 0) {
                    md.update(buf, 0, n)
                    n = input.read(buf)
                }
            }
            md.digest().joinToString("") { "%02x".format(it) }.take(16)
        } catch (_: Exception) {
            ""
        }
        return mapOf(
            "path" to videoFile.absolutePath,
            "thumbPath" to thumbFile.absolutePath,
            "width" to width,
            "height" to height,
            "durationMs" to durationMs,
            "sizeBytes" to videoFile.length(),
            "sha256" to sha,
        )
    }

    private fun hasAudioPermission(): Boolean =
        ContextCompat.checkSelfPermission(context, Manifest.permission.RECORD_AUDIO) ==
            PackageManager.PERMISSION_GRANTED

    private fun applyFilterToBitmap(src: Bitmap, filterId: String): Bitmap {
        val out = Bitmap.createBitmap(src.width, src.height, Bitmap.Config.ARGB_8888)
        val canvas = android.graphics.Canvas(out)
        val paint = android.graphics.Paint().apply {
            colorFilter = android.graphics.ColorMatrixColorFilter(matrixForFilter(filterId))
        }
        canvas.drawBitmap(src, 0f, 0f, paint)
        return out
    }

    private fun bakeFilterToFile(file: File, orientation: Int, filterId: String) {
        val raw = BitmapFactory.decodeFile(file.absolutePath) ?: return
        val rot = when (orientation) {
            ExifInterface.ORIENTATION_ROTATE_90 -> 90f
            ExifInterface.ORIENTATION_ROTATE_180 -> 180f
            ExifInterface.ORIENTATION_ROTATE_270 -> 270f
            else -> 0f
        }
        val oriented = if (rot != 0f) {
            val m = Matrix().apply { postRotate(rot) }
            val r = Bitmap.createBitmap(raw, 0, 0, raw.width, raw.height, m, true)
            if (r !== raw) raw.recycle()
            r
        } else raw

        val out = applyFilterToBitmap(oriented, filterId)
        oriented.recycle()

        FileOutputStream(file).use { fos ->
            out.compress(Bitmap.CompressFormat.JPEG, if (qualityHigh) 95 else 84, fos)
        }
        out.recycle()
    }

    private fun matrixForFilter(filterId: String): FloatArray = when (filterId) {
        "fuji_classic_chrome" -> floatArrayOf(
            0.92f, 0.14f, -0.02f, 0f, 4f,
            0.04f, 0.90f, 0.06f, 0f, 2f,
            -0.02f, 0.12f, 0.86f, 0f, 8f,
            0f, 0f, 0f, 1f, 0f,
        )
        "fuji_velvia" -> floatArrayOf(
            1.26f, -0.08f, -0.04f, 0f, -10f,
            -0.06f, 1.24f, -0.04f, 0f, -8f,
            -0.04f, -0.06f, 1.28f, 0f, -6f,
            0f, 0f, 0f, 1f, 0f,
        )
        "fuji_provia" -> floatArrayOf(
            1.08f, -0.02f, 0.00f, 0f, 2f,
            -0.01f, 1.07f, 0.01f, 0f, 2f,
            0.00f, 0.02f, 1.09f, 0f, 4f,
            0f, 0f, 0f, 1f, 0f,
        )
        "fuji_classic_neg" -> floatArrayOf(
            1.14f, 0.06f, -0.06f, 0f, 2f,
            -0.02f, 1.00f, 0.08f, 0f, -2f,
            -0.08f, 0.14f, 0.90f, 0f, 6f,
            0f, 0f, 0f, 1f, 0f,
        )
        "fuji_astia" -> floatArrayOf(
            1.10f, 0.03f, 0.00f, 0f, 8f,
            0.02f, 1.04f, 0.02f, 0f, 6f,
            0.02f, 0.04f, 1.04f, 0f, 6f,
            0f, 0f, 0f, 1f, 0f,
        )
        "fuji_eterna" -> floatArrayOf(
            0.82f, 0.14f, 0.06f, 0f, 10f,
            0.06f, 0.86f, 0.10f, 0f, 12f,
            0.04f, 0.12f, 0.88f, 0f, 16f,
            0f, 0f, 0f, 1f, 0f,
        )
        "fuji_acros" -> floatArrayOf(
            0.38f, 0.68f, 0.10f, 0f, -14f,
            0.38f, 0.68f, 0.10f, 0f, -14f,
            0.38f, 0.68f, 0.10f, 0f, -14f,
            0f, 0f, 0f, 1f, 0f,
        )
        "fuji_nostalgic_neg" -> floatArrayOf(
            1.14f, 0.10f, -0.02f, 0f, 10f,
            0.04f, 0.96f, 0.02f, 0f, 6f,
            -0.04f, 0.06f, 0.82f, 0f, 2f,
            0f, 0f, 0f, 1f, 0f,
        )
        "kodak_gold" -> floatArrayOf(
            1.16f, 0.08f, 0.00f, 0f, 8f,
            0.04f, 1.06f, -0.02f, 0f, 4f,
            -0.02f, 0.04f, 0.80f, 0f, -8f,
            0f, 0f, 0f, 1f, 0f,
        )
        "warm" -> floatArrayOf(
            1.12f, 0.04f, 0f, 0f, 12f,
            0.02f, 1.04f, 0f, 0f, 6f,
            0f, 0f, 0.88f, 0f, -6f,
            0f, 0f, 0f, 1f, 0f,
        )
        "mono" -> floatArrayOf(
            0.33f, 0.59f, 0.11f, 0f, 6f,
            0.33f, 0.59f, 0.11f, 0f, 6f,
            0.33f, 0.59f, 0.11f, 0f, 6f,
            0f, 0f, 0f, 1f, 0f,
        )
        "cool" -> floatArrayOf(
            0.90f, 0f, 0.04f, 0f, -4f,
            0f, 1.02f, 0.06f, 0f, 4f,
            0f, 0.06f, 1.14f, 0f, 12f,
            0f, 0f, 0f, 1f, 0f,
        )
        "vintage" -> floatArrayOf(
            0.95f, 0.12f, 0.05f, 0f, 18f,
            0.06f, 0.90f, 0.04f, 0f, 14f,
            0.02f, 0.08f, 0.78f, 0f, 10f,
            0f, 0f, 0f, 1f, 0f,
        )
        "rosy" -> floatArrayOf(
            1.12f, 0.04f, 0.06f, 0f, 10f,
            0f, 0.96f, 0.04f, 0f, 4f,
            0.04f, 0f, 1.08f, 0f, 10f,
            0f, 0f, 0f, 1f, 0f,
        )
        else -> floatArrayOf(
            1f, 0f, 0f, 0f, 0f,
            0f, 1f, 0f, 0f, 0f,
            0f, 0f, 1f, 0f, 0f,
            0f, 0f, 0f, 1f, 0f,
        )
    }

    private fun mapFlashMode(mode: String): Int = when (mode.lowercase()) {
        "on" -> ImageCapture.FLASH_MODE_ON
        "off" -> ImageCapture.FLASH_MODE_OFF
        else -> ImageCapture.FLASH_MODE_AUTO
    }

    private fun formatShutter(exp: String?): String {
        val v = exp?.toDoubleOrNull() ?: return "1/120"
        if (v <= 0) return "1/120"
        return if (v < 1.0) "1/${Math.round(1.0 / v)}" else "${"%.1f".format(v)}s"
    }
}
