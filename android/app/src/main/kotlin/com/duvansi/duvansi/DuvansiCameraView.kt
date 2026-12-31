package com.duvansi.duvansi

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.hardware.camera2.CaptureRequest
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
import androidx.camera.view.PreviewView
import androidx.core.content.ContextCompat
import androidx.exifinterface.media.ExifInterface
import androidx.lifecycle.LifecycleOwner
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory
import java.io.File
import java.io.FileOutputStream
import java.security.MessageDigest
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit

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
    private var cameraProvider: ProcessCameraProvider? = null
    private var camera: Camera? = null
    private var imageCapture: ImageCapture? = null
    private var lensFacing: Int = CameraSelector.LENS_FACING_BACK
    private var aspectRatioMode: String = "4:3"
    private var flashModeStr: String = "auto"
    private var qualityHigh: Boolean = true
    private var pendingZoom: Float = 1.0f

    init {
        startCamera()
    }

    override fun getView(): View = previewView

    override fun dispose() {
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

                val bound = provider.bindToLifecycle(lifecycleOwner, selector, preview, capture)
                camera = bound
                setZoomRatio(pendingZoom)
            } catch (_: Exception) {
                // Gracefully swallow on devices without camera permission yet; UI shows clean retry button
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

    fun captureToFile(
        outFile: File,
        thumbFile: File,
        filterId: String = "original",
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

                        val bytes = outFile.readBytes()
                        val sha = MessageDigest.getInstance("SHA-256")
                            .digest(bytes)
                            .joinToString("") { "%02x".format(it) }
                            .take(16)

                        onSuccess(
                            mapOf(
                                "path" to outFile.absolutePath,
                                "thumbPath" to thumbFile.absolutePath,
                                "width" to maxOf(1, w),
                                "height" to maxOf(1, h),
                                "sizeBytes" to outFile.length(),
                                "sha256" to sha,
                                "iso" to iso,
                                "shutterSpeed" to shutterStr,
                            )
                        )
                    } catch (e: Exception) {
                        onError(e.message ?: "POST_PROCESS_ERROR")
                    }
                }

                override fun onError(exception: ImageCaptureException) {
                    onError(exception.message ?: "CAPTURE_FAILED")
                }
            },
        )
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

        val out = Bitmap.createBitmap(oriented.width, oriented.height, Bitmap.Config.ARGB_8888)
        val canvas = android.graphics.Canvas(out)
        val paint = android.graphics.Paint().apply {
            colorFilter = android.graphics.ColorMatrixColorFilter(matrixForFilter(filterId))
        }
        canvas.drawBitmap(oriented, 0f, 0f, paint)
        oriented.recycle()

        FileOutputStream(file).use { fos ->
            out.compress(Bitmap.CompressFormat.JPEG, if (qualityHigh) 95 else 84, fos)
        }
        out.recycle()
    }

    private fun matrixForFilter(filterId: String): FloatArray = when (filterId) {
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
