package com.duvansi.duvansi

import android.content.Context
import android.graphics.SurfaceTexture
import android.media.MediaPlayer
import android.view.Surface
import android.view.TextureView
import android.view.View
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory
import java.io.File

class DuvansiVideoPlayerFactory(
    private val messenger: BinaryMessenger,
) : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
    override fun create(context: Context, viewId: Int, args: Any?): PlatformView {
        @Suppress("UNCHECKED_CAST")
        val params = args as? Map<String, Any?> ?: emptyMap()
        return DuvansiVideoPlayerView(context, messenger, viewId, params)
    }
}

class DuvansiVideoPlayerView(
    context: Context,
    messenger: BinaryMessenger,
    viewId: Int,
    params: Map<String, Any?>,
) : PlatformView, TextureView.SurfaceTextureListener {
    private val textureView = TextureView(context)
    private val channel = MethodChannel(messenger, "com.duvansi.app/video_view_$viewId")
    private val videoPath = params["path"] as? String ?: ""
    private val autoplay = params["autoplay"] as? Boolean ?: false
    private val loop = params["loop"] as? Boolean ?: false
    private var muted = params["muted"] as? Boolean ?: false

    private var mediaPlayer: MediaPlayer? = null
    private var surface: Surface? = null
    private var prepared = false
    private var wantPlay = autoplay

    init {
        textureView.surfaceTextureListener = this
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "play" -> {
                    wantPlay = true
                    if (prepared) {
                        try {
                            mediaPlayer?.start()
                        } catch (_: Exception) {
                        }
                    }
                    result.success(true)
                }
                "pause" -> {
                    wantPlay = false
                    try {
                        mediaPlayer?.pause()
                    } catch (_: Exception) {
                    }
                    result.success(true)
                }
                "seekTo" -> {
                    val ms = (call.argument<Number>("ms") ?: 0).toInt()
                    if (prepared) {
                        try {
                            mediaPlayer?.seekTo(ms)
                        } catch (_: Exception) {
                        }
                    }
                    result.success(true)
                }
                "setMuted" -> {
                    muted = call.argument<Boolean>("muted") ?: false
                    val vol = if (muted) 0f else 1f
                    try {
                        mediaPlayer?.setVolume(vol, vol)
                    } catch (_: Exception) {
                    }
                    result.success(true)
                }
                "getPosition" -> {
                    val pos = try {
                        if (prepared) mediaPlayer?.currentPosition ?: 0 else 0
                    } catch (_: Exception) {
                        0
                    }
                    val dur = try {
                        if (prepared) mediaPlayer?.duration ?: 0 else 0
                    } catch (_: Exception) {
                        0
                    }
                    result.success(mapOf("positionMs" to pos, "durationMs" to dur))
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun getView(): View = textureView

    override fun dispose() {
        channel.setMethodCallHandler(null)
        releasePlayer()
    }

    private fun releasePlayer() {
        prepared = false
        try {
            mediaPlayer?.stop()
        } catch (_: Exception) {
        }
        try {
            mediaPlayer?.release()
        } catch (_: Exception) {
        }
        mediaPlayer = null
        try {
            surface?.release()
        } catch (_: Exception) {
        }
        surface = null
    }

    override fun onSurfaceTextureAvailable(st: SurfaceTexture, width: Int, height: Int) {
        if (videoPath.isEmpty() || !File(videoPath).exists()) return
        releasePlayer()
        try {
            val s = Surface(st)
            surface = s
            val mp = MediaPlayer().apply {
                setSurface(s)
                setDataSource(videoPath)
                isLooping = loop
                val vol = if (muted) 0f else 1f
                setVolume(vol, vol)
                setOnPreparedListener {
                    prepared = true
                    adjustAspect(it.videoWidth, it.videoHeight)
                    if (wantPlay) {
                        it.start()
                    } else {
                        it.seekTo(1)
                    }
                    channel.invokeMethod("onReady", mapOf("durationMs" to it.duration))
                }
                setOnCompletionListener {
                    if (!loop) {
                        wantPlay = false
                        channel.invokeMethod("onCompleted", null)
                    }
                }
                setOnVideoSizeChangedListener { _, vw, vh ->
                    adjustAspect(vw, vh)
                }
                prepareAsync()
            }
            mediaPlayer = mp
        } catch (_: Exception) {
        }
    }

    private fun adjustAspect(videoW: Int, videoH: Int) {
        val viewW = textureView.width.toFloat()
        val viewH = textureView.height.toFloat()
        if (viewW <= 0f || viewH <= 0f || videoW <= 0 || videoH <= 0) return
        val videoRatio = videoW.toFloat() / videoH.toFloat()
        val viewRatio = viewW / viewH
        var scaleX = 1f
        var scaleY = 1f
        if (videoRatio > viewRatio) {
            scaleX = videoRatio / viewRatio
        } else {
            scaleY = viewRatio / videoRatio
        }
        val m = android.graphics.Matrix()
        m.setScale(scaleX, scaleY, viewW / 2f, viewH / 2f)
        textureView.setTransform(m)
    }

    override fun onSurfaceTextureSizeChanged(st: SurfaceTexture, width: Int, height: Int) {
        mediaPlayer?.let { adjustAspect(it.videoWidth, it.videoHeight) }
    }

    override fun onSurfaceTextureDestroyed(st: SurfaceTexture): Boolean {
        releasePlayer()
        return true
    }

    override fun onSurfaceTextureUpdated(st: SurfaceTexture) {}
}
