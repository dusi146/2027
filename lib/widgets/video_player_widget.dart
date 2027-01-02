import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../models/journal_models.dart';

/// Cross-platform inline native video & Live Photo player using `TextureView` (Android)
/// and `AVPlayerLayer` (iOS) with zero extra pub dependencies.
class NativeVideoPlayer extends StatefulWidget {
  const NativeVideoPlayer({
    super.key,
    required this.path,
    this.autoplay = false,
    this.loop = false,
    this.muted = false,
    this.filterId = 'original',
    this.onReady,
    this.onCompleted,
    this.onControllerReady,
  });

  final String path;
  final bool autoplay;
  final bool loop;
  final bool muted;
  final String filterId;
  final ValueChanged<int>? onReady;
  final VoidCallback? onCompleted;
  final ValueChanged<NativeVideoController>? onControllerReady;

  @override
  State<NativeVideoPlayer> createState() => _NativeVideoPlayerState();
}

class NativeVideoController {
  NativeVideoController(this._channel);
  final MethodChannel _channel;

  Future<void> play() async {
    try {
      await _channel.invokeMethod<bool>('play');
    } catch (_) {}
  }

  Future<void> pause() async {
    try {
      await _channel.invokeMethod<bool>('pause');
    } catch (_) {}
  }

  Future<void> seekTo(int ms) async {
    try {
      await _channel.invokeMethod<bool>('seekTo', {'ms': ms});
    } catch (_) {}
  }

  Future<void> setMuted(bool muted) async {
    try {
      await _channel.invokeMethod<bool>('setMuted', {'muted': muted});
    } catch (_) {}
  }

  Future<(int positionMs, int durationMs)> getPosition() async {
    try {
      final res = await _channel.invokeMapMethod<String, dynamic>('getPosition');
      return (
        (res?['positionMs'] as num?)?.toInt() ?? 0,
        (res?['durationMs'] as num?)?.toInt() ?? 0,
      );
    } catch (_) {
      return (0, 0);
    }
  }
}

class _NativeVideoPlayerState extends State<NativeVideoPlayer> {
  MethodChannel? _channel;

  void _onPlatformViewCreated(int viewId) {
    final ch = MethodChannel('com.duvansi.app/video_view_$viewId');
    _channel = ch;
    ch.setMethodCallHandler((call) async {
      if (call.method == 'onReady') {
        final args = call.arguments as Map<dynamic, dynamic>?;
        final dur = (args?['durationMs'] as num?)?.toInt() ?? 0;
        widget.onReady?.call(dur);
      } else if (call.method == 'onCompleted') {
        widget.onCompleted?.call();
      }
    });
    widget.onControllerReady?.call(NativeVideoController(ch));
  }

  @override
  void dispose() {
    _channel?.setMethodCallHandler(null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isAndroid = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
    final isIOS = !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
    final params = <String, dynamic>{
      'path': widget.path,
      'autoplay': widget.autoplay,
      'loop': widget.loop,
      'muted': widget.muted,
    };

    if (!isAndroid && !isIOS) {
      return const ColoredBox(
        color: Colors.black,
        child: Center(
          child: Icon(Icons.play_circle_outline_rounded, color: Colors.white54, size: 48),
        ),
      );
    }

    final view = isIOS
        ? UiKitView(
            viewType: 'com.duvansi.app/video_view',
            creationParams: params,
            creationParamsCodec: const StandardMessageCodec(),
            onPlatformViewCreated: _onPlatformViewCreated,
          )
        : AndroidView(
            viewType: 'com.duvansi.app/video_view',
            creationParams: params,
            creationParamsCodec: const StandardMessageCodec(),
            onPlatformViewCreated: _onPlatformViewCreated,
          );

    // On Android, live-apply filter matrix over TextureView; iOS bakes filters during capture/export
    if (isAndroid && widget.filterId != 'original') {
      final preset = CameraFilterPreset.byId(widget.filterId);
      return ColorFiltered(
        colorFilter: ColorFilter.matrix(preset.matrix),
        child: view,
      );
    }
    return view;
  }
}
