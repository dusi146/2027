import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../models/journal_models.dart';
import '../services/journal_repository.dart';
import '../services/native_bridge.dart';
import '../theme/duvansi_theme.dart';
import '../widgets/motion.dart';
import '../widgets/photo_art.dart';

enum _CameraDrawer { none, controls, filters }

/// Redesigned flagship camera overlay matching the user's reference layout:
/// - Minimal circular top bar (Flash, Live Photo, Aspect, EV / red recording timer)
/// - Rounded viewfinder with pinch-to-zoom (up to 10x), tap-to-focus, film-strip filter icon
/// - Zoom preset row (`0.6  1x  2  •  3.7  •  10`) + 6-dot expandable control drawer
/// - 2-page spring-expanded 6-dot control drawer (`Tỷ lệ`, `Đếm ngược`, `Ánh sáng`, `HDR/Gốc`, `Ảnh động`, `Lưới`, `Flash`, `Kiểu`...)
/// - Spring-expanded Fujifilm & Film filter tray (15 presets, 8 Fujifilm simulations)
/// - Photo / Video mode switcher + morphing double-ring shutter button
class CameraOverlay extends StatefulWidget {
  const CameraOverlay({
    super.key,
    required this.repository,
    required this.progress,
    required this.onClose,
    this.targetDayKey,
  });

  final JournalRepository repository;
  final Animation<double> progress;
  final VoidCallback onClose;
  final String? targetDayKey;

  @override
  State<CameraOverlay> createState() => _CameraOverlayState();
}

class _CameraOverlayState extends State<CameraOverlay>
    with TickerProviderStateMixin {
  String _mode = 'photo'; // 'photo' | 'video'
  int _filterIdx = 0;
  String _filterCategory = 'all';
  String _aspectRatio = '4:3';
  String _flashMode = 'auto';
  int _timerSec = 0;
  int _countdown = 0;
  double _evBias = 0.0;
  bool _showEvSlider = false;
  bool _grid = true;
  bool _qualityHigh = true;
  bool _livePhoto = false;
  bool _isFrontCamera = false;
  bool _afLocked = false;
  Offset? _focusPoint;
  bool _showFlash = false;
  bool _capturing = false;
  bool _recording = false;
  int _recordElapsedSec = 0;
  String? _activeVideoId;
  String? _activeVideoDayKey;

  double _zoomRatio = 1.0;
  double _pinchBaseZoom = 1.0;
  bool _showZoomPill = false;
  double _evDragBase = 0.0;
  double? _evDragStartY;
  bool _showEvPill = false;

  _CameraDrawer _drawer = _CameraDrawer.none;
  int _controlPage = 0;
  double _flipTurns = 0.0;

  Timer? _countdownTimer;
  Timer? _recordTimer;
  Timer? _zoomPillTimer;
  Timer? _evPillTimer;
  final PageController _controlPageCtrl = PageController();

  late final AnimationController _reticleCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 340),
  );
  late final AnimationController _recPulseCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  bool get _isMakeup =>
      widget.targetDayKey != null &&
      widget.targetDayKey!.isNotEmpty &&
      widget.targetDayKey != widget.repository.todayKey;

  DeviceProfile get _device => widget.repository.deviceProfile;
  CameraFilterPreset get _activeFilter =>
      CameraFilterPreset.all[_filterIdx.clamp(0, CameraFilterPreset.all.length - 1)];
  bool get _hasCamPerm => widget.repository.permissions['camera'] ?? false;
  double get _minZoom => _device.lenses.first.zoomRatio;

  LensPreset get _closestLens {
    var best = _device.lenses.first;
    var bestDiff = (best.zoomRatio - _zoomRatio).abs();
    for (final l in _device.lenses) {
      final d = (l.zoomRatio - _zoomRatio).abs();
      if (d < bestDiff) {
        bestDiff = d;
        best = l;
      }
    }
    return best;
  }

  List<CameraFilterPreset> get _visibleFilters {
    if (_filterCategory == 'all') return CameraFilterPreset.all;
    return CameraFilterPreset.all
        .where((f) => f.category == _filterCategory || f.id == 'original')
        .toList();
  }

  void _syncNativeCameraState() {
    DuvansiNativeBridge.setCameraConfig(_aspectRatio, _qualityHigh);
    DuvansiNativeBridge.setFacing(_isFrontCamera);
    DuvansiNativeBridge.setZoom(_zoomRatio);
    DuvansiNativeBridge.setEv(_evBias);
    DuvansiNativeBridge.setFlash(_flashMode);
    DuvansiNativeBridge.setFilter(_activeFilter.id);
    DuvansiNativeBridge.setLivePhoto(_livePhoto);
    DuvansiNativeBridge.setCameraMode(_mode);
  }

  void _savePrefs() {
    widget.repository.updateCameraPreferences(
      (s) => s.copyWith(
        gridEnabled: _grid,
        defaultQualityHigh: _qualityHigh,
        livePhotoEnabled: _livePhoto,
        lastFilterId: _activeFilter.id,
        lastFilterCategory: _filterCategory,
        lastAspectRatio: _aspectRatio,
        lastFlashMode: _flashMode,
        lastTimerSec: _timerSec,
        lastEvBias: _evBias,
        lastZoomRatio: _zoomRatio,
        lastCameraMode: _mode,
        lastFrontCamera: _isFrontCamera,
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    final s = widget.repository.settings;
    _grid = s.gridEnabled;
    _qualityHigh = s.defaultQualityHigh;
    _livePhoto = s.livePhotoEnabled;
    _aspectRatio = (s.lastAspectRatio == '1:1' || s.lastAspectRatio == '16:9')
        ? s.lastAspectRatio
        : '4:3';
    _flashMode = (s.lastFlashMode == 'on' || s.lastFlashMode == 'off')
        ? s.lastFlashMode
        : 'auto';
    _timerSec = (s.lastTimerSec == 3 || s.lastTimerSec == 10) ? s.lastTimerSec : 0;
    _evBias = s.lastEvBias.clamp(-2.0, 2.0);
    _zoomRatio = s.lastZoomRatio.clamp(_minZoom, 10.0);
    _mode = s.lastCameraMode == 'video' ? 'video' : 'photo';
    _isFrontCamera = s.lastFrontCamera;
    _filterCategory = s.lastFilterCategory;
    final foundFilter = CameraFilterPreset.all.indexWhere((f) => f.id == s.lastFilterId);
    _filterIdx = foundFilter >= 0 ? foundFilter : 0;

    _syncNativeCameraState();
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _recordTimer?.cancel();
    _zoomPillTimer?.cancel();
    _evPillTimer?.cancel();
    _controlPageCtrl.dispose();
    _reticleCtrl.dispose();
    _recPulseCtrl.dispose();
    super.dispose();
  }

  void _toggleDrawer(_CameraDrawer target) {
    HapticFeedback.selectionClick();
    setState(() {
      _drawer = (_drawer == target) ? _CameraDrawer.none : target;
    });
  }

  void _cycleFlash() {
    HapticFeedback.selectionClick();
    final next = switch (_flashMode) {
      'auto' => 'on',
      'on' => 'off',
      _ => 'auto',
    };
    setState(() => _flashMode = next);
    DuvansiNativeBridge.setFlash(next);
    _savePrefs();
  }

  void _cycleTimer() {
    HapticFeedback.selectionClick();
    setState(() {
      _timerSec = switch (_timerSec) {
        0 => 3,
        3 => 10,
        _ => 0,
      };
    });
    _savePrefs();
  }

  void _cycleAspect() {
    HapticFeedback.selectionClick();
    final next = switch (_aspectRatio) {
      '4:3' => '1:1',
      '1:1' => '16:9',
      _ => '4:3',
    };
    setState(() => _aspectRatio = next);
    DuvansiNativeBridge.setCameraConfig(next, _qualityHigh);
    _savePrefs();
  }

  void _toggleQuality() {
    HapticFeedback.selectionClick();
    final next = !_qualityHigh;
    setState(() => _qualityHigh = next);
    DuvansiNativeBridge.setCameraConfig(_aspectRatio, next);
    _savePrefs();
  }

  void _toggleLivePhoto() {
    HapticFeedback.selectionClick();
    final next = !_livePhoto;
    setState(() => _livePhoto = next);
    DuvansiNativeBridge.setLivePhoto(next);
    _savePrefs();
  }

  void _selectZoom(double z, {bool persist = true}) {
    HapticFeedback.selectionClick();
    final clamped = z.clamp(_minZoom, 10.0);
    setState(() {
      _zoomRatio = clamped;
      _showZoomPill = true;
    });
    DuvansiNativeBridge.setZoom(clamped);
    if (persist) _savePrefs();
    _zoomPillTimer?.cancel();
    _zoomPillTimer = Timer(const Duration(milliseconds: 1300), () {
      if (mounted) setState(() => _showZoomPill = false);
    });
  }

  void _selectFilter(CameraFilterPreset preset) {
    HapticFeedback.selectionClick();
    final idx = CameraFilterPreset.all.indexWhere((f) => f.id == preset.id);
    if (idx < 0) return;
    setState(() => _filterIdx = idx);
    DuvansiNativeBridge.setFilter(preset.id);
    _savePrefs();
  }

  void _switchMode(String nextMode) {
    if (nextMode == _mode || _recording) return;
    HapticFeedback.selectionClick();
    setState(() {
      _mode = nextMode;
      _drawer = _CameraDrawer.none;
    });
    DuvansiNativeBridge.setCameraMode(nextMode);
    _savePrefs();
  }

  void _onFocusTap(Offset localPos, Size boxSize, {bool lock = false}) {
    if (_drawer != _CameraDrawer.none) {
      setState(() => _drawer = _CameraDrawer.none);
      return;
    }
    HapticFeedback.lightImpact();
    setState(() {
      _focusPoint = localPos;
      _afLocked = lock;
    });
    _reticleCtrl
      ..reset()
      ..forward();
    DuvansiNativeBridge.focusAt(
      (localPos.dx / boxSize.width).clamp(0.0, 1.0),
      (localPos.dy / boxSize.height).clamp(0.0, 1.0),
      lock: lock,
    );
  }

  Future<void> _onShutter() async {
    if (_drawer != _CameraDrawer.none) {
      setState(() => _drawer = _CameraDrawer.none);
    }
    if (!_hasCamPerm && !kIsWeb) {
      await widget.repository.requestSinglePermission('camera');
      await DuvansiNativeBridge.restartCamera();
      return;
    }
    if (_mode == 'video') {
      if (_recording) {
        await _stopVideoRecording();
      } else {
        await _startVideoRecording();
      }
      return;
    }
    if (_capturing || _countdown > 0) return;
    if (_timerSec > 0) {
      setState(() => _countdown = _timerSec);
      _countdownTimer?.cancel();
      _countdownTimer = Timer.periodic(const Duration(seconds: 1), (t) {
        if (!mounted) {
          t.cancel();
          return;
        }
        HapticFeedback.lightImpact();
        if (_countdown <= 1) {
          t.cancel();
          setState(() => _countdown = 0);
          _executeCapture();
        } else {
          setState(() => _countdown--);
        }
      });
      return;
    }
    await _executeCapture();
  }

  Future<void> _startVideoRecording() async {
    HapticFeedback.mediumImpact();
    final now = DateTime.now();
    final dayKey = widget.targetDayKey ?? formatDayKey(now);
    final videoId = 'vid_${now.millisecondsSinceEpoch}_${math.Random().nextInt(999)}';
    final ok = await DuvansiNativeBridge.startVideoRecording(
      videoId: videoId,
      dayKey: dayKey,
      filterId: _activeFilter.id,
      mirrorToAlbum: widget.repository.settings.storageMode == StorageMode.vaultAndAlbum,
    );
    if (!mounted) return;
    if (!ok && !kIsWeb) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Chưa quay được video, thử lại nhé')),
      );
      return;
    }
    setState(() {
      _recording = true;
      _recordElapsedSec = 0;
      _activeVideoId = videoId;
      _activeVideoDayKey = dayKey;
    });
    _recPulseCtrl.repeat(reverse: true);
    _recordTimer?.cancel();
    _recordTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _recording) {
        setState(() => _recordElapsedSec++);
      }
    });
  }

  Future<void> _stopVideoRecording() async {
    HapticFeedback.mediumImpact();
    _recordTimer?.cancel();
    _recPulseCtrl.stop();
    final vidId = _activeVideoId ?? 'vid_${DateTime.now().millisecondsSinceEpoch}';
    final dayKey = _activeVideoDayKey ?? widget.targetDayKey ?? formatDayKey(DateTime.now());
    setState(() {
      _recording = false;
      _capturing = true;
    });

    final native = await DuvansiNativeBridge.stopVideoRecording();
    if (!mounted) return;
    setState(() => _capturing = false);

    final payload = native ??
        (kIsWeb
            ? <String, dynamic>{
                'durationMs': _recordElapsedSec * 1000,
                'width': 1080,
                'height': 1920,
                'sizeBytes': 0,
              }
            : null);

    if (payload != null) {
      final item = await widget.repository.saveRecordedVideo(
        videoId: vidId,
        dayKey: dayKey,
        native: payload,
        lens: _closestLens,
        aspectRatio: _aspectRatio,
        qualityHigh: _qualityHigh,
        evBias: _evBias,
        filterId: _activeFilter.id,
        setAsCover: widget.repository.photosForDay(dayKey).isEmpty,
      );
      if (item != null && mounted) {
        _openQuickNoteSheet(item);
      }
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Chưa lưu được video, thử lại nhé')),
      );
    }
  }

  Future<void> _executeCapture() async {
    HapticFeedback.mediumImpact();
    setState(() {
      _capturing = true;
      _showFlash = true;
    });
    await Future.delayed(const Duration(milliseconds: 85));
    if (mounted) setState(() => _showFlash = false);

    final dk = widget.targetDayKey ?? widget.repository.todayKey;
    final photo = await widget.repository.captureTodayPhoto(
      lens: _closestLens,
      aspectRatio: _aspectRatio,
      qualityHigh: _qualityHigh,
      evBias: _evBias,
      filterId: _activeFilter.id,
      note: '',
      mood: MoodType.happy,
      tags: const [],
      setAsCover: widget.repository.photosForDay(dk).isEmpty,
      livePhoto: _livePhoto,
      targetDayKey: widget.targetDayKey,
    );

    if (!mounted) return;
    setState(() => _capturing = false);
    if (photo != null) {
      final warn = widget.repository.lastCaptureWarning;
      if (warn != null && warn.isNotEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(warn),
            duration: const Duration(seconds: 4),
          ),
        );
      }
      _openQuickNoteSheet(photo);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Chưa chụp được ảnh, thử lại nhé')),
      );
    }
  }

  void _openQuickNoteSheet(PhotoItem photo) {
    final noteCtrl = TextEditingController();
    final tagCtrl = TextEditingController();
    var mood = photo.mood;
    final dayPhotosCount = widget.repository.photosForDay(photo.dayKey).length;
    var setAsCover = dayPhotosCount <= 1;
    final dt = parseDayKey(photo.dayKey);
    final dayLabel = '${dt.day}/${dt.month}';

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          final isDark = Theme.of(ctx).brightness == Brightness.dark;
          final vibe = DuvansiVibe.byId(widget.repository.profile.vibeId);
          return Padding(
            padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
            child: Container(
              padding: const EdgeInsets.fromLTRB(22, 14, 22, 26),
              decoration: BoxDecoration(
                color: isDark ? DuvansiColors.cardDark : DuvansiColors.cardLight,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 44,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.grey.withValues(alpha: 0.35),
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      SizedBox(
                        width: 68,
                        height: 68,
                        child: PhotoArt(photo: photo, borderRadius: 20),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              photo.isMakeup
                                  ? 'Đã chụp bù ngày $dayLabel'
                                  : (photo.isVideo
                                      ? 'Đã lưu video hôm nay'
                                      : (photo.isLivePhoto
                                          ? 'Đã lưu ảnh Live hôm nay'
                                          : 'Đã lưu ảnh hôm nay')),
                              style: Theme.of(ctx).textTheme.titleMedium,
                            ),
                            if (photo.filterId != 'original') ...[
                              const SizedBox(height: 2),
                              Text(
                                CameraFilterPreset.byId(photo.filterId).label,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: DuvansiColors.amber,
                                ),
                              ),
                            ],
                            if (photo.locationLabel != null) ...[
                              const SizedBox(height: 3),
                              Row(
                                children: [
                                  const Icon(
                                    Icons.location_on_rounded,
                                    size: 13,
                                    color: DuvansiColors.electricBlue,
                                  ),
                                  const SizedBox(width: 3),
                                  Expanded(
                                    child: Text(
                                      photo.locationLabel!,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(ctx).textTheme.labelSmall,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      BouncyPress(
                        onTap: () async {
                          HapticFeedback.mediumImpact();
                          final deletedId = photo.photoId;
                          await widget.repository.softDeletePhoto(deletedId);
                          if (ctx.mounted) Navigator.pop(ctx);
                          if (!mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                photo.isVideo ? 'Đã xóa video vừa quay' : 'Đã xóa ảnh vừa chụp',
                              ),
                              action: SnackBarAction(
                                label: 'Hoàn tác',
                                textColor: DuvansiColors.litCyan,
                                onPressed: () => widget.repository.restorePhoto(deletedId),
                              ),
                            ),
                          );
                        },
                        child: Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            color: DuvansiColors.coral.withValues(alpha: 0.14),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.delete_outline_rounded,
                            color: DuvansiColors.coral,
                            size: 20,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: noteCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(hintText: 'Viết ghi chú nhanh...'),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: MoodType.values.map((m) {
                      final active = m == mood;
                      return BouncyPress(
                        onTap: () => setSheet(() => mood = m),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 220),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            color: active ? m.color : m.color.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(DuvansiRadii.pill),
                          ),
                          child: Text(
                            m.label,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: active ? Colors.white : m.color,
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: tagCtrl,
                    decoration: const InputDecoration(hintText: 'Tag: cafe, walk, sunset'),
                  ),
                  if (dayPhotosCount > 1) ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        const Text(
                          'Đặt làm ảnh bìa',
                          style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                        ),
                        const Spacer(),
                        Switch.adaptive(
                          value: setAsCover,
                          activeTrackColor: vibe.primary,
                          onChanged: (v) => setSheet(() => setAsCover = v),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      BouncyPress(
                        onTap: () => Navigator.pop(ctx),
                        child: Container(
                          height: 50,
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          decoration: BoxDecoration(
                            color: isDark
                                ? DuvansiColors.cardMutedDark
                                : DuvansiColors.cardMutedLight,
                            borderRadius: BorderRadius.circular(DuvansiRadii.pill),
                          ),
                          child: const Center(
                            child: Text(
                              'Chụp tiếp',
                              style: TextStyle(fontWeight: FontWeight.w600),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: BouncyPress(
                          onTap: () async {
                            final tags = tagCtrl.text
                                .split(',')
                                .map((e) => e.trim().replaceAll('#', ''))
                                .where((e) => e.isNotEmpty)
                                .toList();
                            await widget.repository.updatePhotoNote(
                              photo.photoId,
                              note: noteCtrl.text,
                              mood: mood,
                              tags: tags,
                            );
                            if (setAsCover) {
                              await widget.repository.setCoverPhoto(
                                photo.dayKey,
                                photo.photoId,
                              );
                            }
                            if (ctx.mounted) Navigator.pop(ctx);
                            widget.onClose();
                          },
                          child: Container(
                            height: 50,
                            decoration: BoxDecoration(
                              gradient: LinearGradient(colors: [vibe.primary, vibe.secondary]),
                              borderRadius: BorderRadius.circular(DuvansiRadii.pill),
                            ),
                            child: const Center(
                              child: Text(
                                'Xong',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 15,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  String _formatRecTime(int sec) {
    final m = (sec ~/ 60).toString().padLeft(2, '0');
    final s = (sec % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  String _formatZoomChip(double z) {
    if ((z - z.roundToDouble()).abs() < 0.05) {
      return '${z.round()}';
    }
    return z.toStringAsFixed(1).replaceAll('.', ',');
  }

  @override
  Widget build(BuildContext context) {
    final aspectValue = switch (_aspectRatio) {
      '1:1' => 1.0,
      '16:9' => 9 / 16,
      _ => 3 / 4,
    };
    final isAndroid = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
    final isIOS = !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
    final lastItem = widget.repository.activePhotos.isEmpty
        ? null
        : widget.repository.activePhotos.first;

    return AnimatedBuilder(
      animation: widget.progress,
      builder: (context, child) {
        final p = Curves.easeOutCubic.transform(widget.progress.value);
        return IgnorePointer(
          ignoring: widget.progress.value < 0.05,
          child: Opacity(
            opacity: p.clamp(0.0, 1.0),
            child: Transform.scale(
              scale: 0.90 + p * 0.10,
              child: child,
            ),
          ),
        );
      },
      child: Material(
        color: Colors.black,
        child: SafeArea(
          child: Column(
            children: [
              // === 1. Clean circular top bar (matches Image 1) ===
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
                child: SizedBox(
                  height: 44,
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 240),
                    child: _recording
                        ? Center(
                            key: const ValueKey('rec_pill'),
                            child: AnimatedBuilder(
                              animation: _recPulseCtrl,
                              builder: (_, _) => Container(
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFF3B30).withValues(alpha: 0.22),
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: const Color(0xFFFF3B30).withValues(
                                      alpha: 0.45 + _recPulseCtrl.value * 0.5,
                                    ),
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: 8,
                                      height: 8,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: const Color(0xFFFF3B30).withValues(
                                          alpha: 0.55 + _recPulseCtrl.value * 0.45,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      _formatRecTime(_recordElapsedSec),
                                      style: const TextStyle(
                                        fontFamily: 'Unbounded',
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          )
                        : Row(
                            key: const ValueKey('top_icons'),
                            children: [
                              _CircleTopBtn(
                                icon: _flashMode == 'on'
                                    ? Icons.flash_on_rounded
                                    : (_flashMode == 'auto'
                                        ? Icons.flash_auto_rounded
                                        : Icons.flash_off_rounded),
                                active: _flashMode == 'on',
                                onTap: _cycleFlash,
                              ),
                              const SizedBox(width: 10),
                              if (_mode == 'photo')
                                _CircleTopBtn(
                                  icon: _livePhoto
                                      ? Icons.motion_photos_on_rounded
                                      : Icons.motion_photos_off_rounded,
                                  active: _livePhoto,
                                  activeColor: const Color(0xFFFFCF5C),
                                  onTap: _toggleLivePhoto,
                                ),
                              if (_mode == 'photo') const SizedBox(width: 8),
                              _CircleTopBtn(
                                icon: _grid ? Icons.grid_on_rounded : Icons.grid_off_rounded,
                                active: _grid,
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  setState(() => _grid = !_grid);
                                  _savePrefs();
                                },
                              ),
                              const SizedBox(width: 8),
                              BouncyPress(
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  setState(() => _showEvSlider = !_showEvSlider);
                                },
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 220),
                                  height: 38,
                                  padding: EdgeInsets.symmetric(
                                    horizontal: _evBias.abs() > 0.05 ? 10 : 0,
                                  ),
                                  constraints: const BoxConstraints(minWidth: 38),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(999),
                                    color: (_showEvSlider || _evBias.abs() > 0.05)
                                        ? const Color(0xFFFFCF5C).withValues(alpha: 0.22)
                                        : Colors.white.withValues(alpha: 0.12),
                                    border: (_showEvSlider || _evBias.abs() > 0.05)
                                        ? Border.all(
                                            color: const Color(0xFFFFCF5C).withValues(alpha: 0.65),
                                            width: 1.0,
                                          )
                                        : null,
                                  ),
                                  child: Center(
                                    child: _evBias.abs() > 0.05
                                        ? Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              const Icon(
                                                Icons.exposure_rounded,
                                                size: 14,
                                                color: Color(0xFFFFCF5C),
                                              ),
                                              const SizedBox(width: 3),
                                              Text(
                                                '${_evBias > 0 ? "+" : ""}${_evBias.toStringAsFixed(1)}',
                                                style: const TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w800,
                                                  color: Color(0xFFFFCF5C),
                                                ),
                                              ),
                                            ],
                                          )
                                        : Icon(
                                            Icons.exposure_rounded,
                                            size: 19,
                                            color: _showEvSlider
                                                ? const Color(0xFFFFCF5C)
                                                : Colors.white,
                                          ),
                                  ),
                                ),
                              ),
                              const Spacer(),
                              if (_activeFilter.id != 'original')
                                Flexible(
                                  child: Padding(
                                    padding: const EdgeInsets.only(right: 8, left: 6),
                                    child: BouncyPress(
                                      onTap: () => _toggleDrawer(_CameraDrawer.filters),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 9,
                                          vertical: 6,
                                        ),
                                        decoration: BoxDecoration(
                                          color: Colors.white.withValues(alpha: 0.14),
                                          borderRadius: BorderRadius.circular(999),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Container(
                                              width: 8,
                                              height: 8,
                                              decoration: BoxDecoration(
                                                shape: BoxShape.circle,
                                                gradient: LinearGradient(
                                                  colors: _activeFilter.swatch,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 5),
                                            Flexible(
                                              child: Text(
                                                _activeFilter.label,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w700,
                                                  color: Color(0xFFFFCF5C),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              _CircleTopBtn(
                                icon: Icons.close_rounded,
                                onTap: widget.onClose,
                              ),
                            ],
                          ),
                  ),
                ),
              ),

              // === 2. Viewfinder with pinch-to-zoom, focus reticle & film filter icon ===
              Expanded(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 280),
                      curve: DuvansiMotion.springOut,
                      child: AspectRatio(
                        aspectRatio: aspectValue,
                        child: LayoutBuilder(
                          builder: (context, constraints) => GestureDetector(
                            onTapUp: (d) => _onFocusTap(d.localPosition, constraints.biggest),
                            onLongPressStart: (d) => _onFocusTap(
                              d.localPosition,
                              constraints.biggest,
                              lock: true,
                            ),
                            onScaleStart: (details) {
                              _pinchBaseZoom = _zoomRatio;
                              _evDragBase = _evBias;
                              _evDragStartY = details.pointerCount == 1 && _focusPoint != null
                                  ? details.localFocalPoint.dy
                                  : null;
                            },
                            onScaleUpdate: (details) {
                              if (details.pointerCount >= 2) {
                                _evDragStartY = null;
                                final next = (_pinchBaseZoom * details.scale).clamp(_minZoom, 10.0);
                                if ((next - _zoomRatio).abs() > 0.03) {
                                  setState(() {
                                    _zoomRatio = next;
                                    _showZoomPill = true;
                                  });
                                  DuvansiNativeBridge.setZoom(next);
                                }
                                return;
                              }
                              if (_evDragStartY != null) {
                                final dy = _evDragStartY! - details.localFocalPoint.dy;
                                if (dy.abs() > 6) {
                                  final nextEv = (_evDragBase + dy / 95.0).clamp(-2.0, 2.0);
                                  if ((nextEv - _evBias).abs() > 0.03) {
                                    setState(() {
                                      _evBias = nextEv;
                                      _showEvPill = true;
                                    });
                                    DuvansiNativeBridge.setEv(nextEv);
                                  }
                                }
                              }
                            },
                            onScaleEnd: (_) {
                              _evDragStartY = null;
                              _savePrefs();
                              _zoomPillTimer?.cancel();
                              _zoomPillTimer = Timer(const Duration(milliseconds: 1100), () {
                                if (mounted) setState(() => _showZoomPill = false);
                              });
                              _evPillTimer?.cancel();
                              _evPillTimer = Timer(const Duration(milliseconds: 1200), () {
                                if (mounted) setState(() => _showEvPill = false);
                              });
                            },
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(28),
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  // iOS applies exact GPU Metal CIFilter natively inside UiKitView!
                                  // Android wraps TextureView (`COMPATIBLE`) with Flutter ColorFiltered.
                                  if (isIOS && _hasCamPerm)
                                    UiKitView(
                                      viewType: 'com.duvansi.app/camera_view',
                                      onPlatformViewCreated: (_) => _syncNativeCameraState(),
                                    )
                                  else
                                    ColorFiltered(
                                      colorFilter: ColorFilter.matrix(_activeFilter.matrix),
                                      child: isAndroid && _hasCamPerm
                                          ? AndroidView(
                                              viewType: 'com.duvansi.app/camera_view',
                                              onPlatformViewCreated: (_) => _syncNativeCameraState(),
                                            )
                                          : Container(
                                              decoration: const BoxDecoration(
                                                gradient: LinearGradient(
                                                  begin: Alignment.topLeft,
                                                  end: Alignment.bottomRight,
                                                  colors: [
                                                    Color(0xFF10194F),
                                                    Color(0xFF191D42),
                                                    Color(0xFF4C28A8),
                                                  ],
                                                ),
                                              ),
                                              child: Center(
                                                child: !_hasCamPerm && !kIsWeb
                                                    ? BouncyPress(
                                                        onTap: () async {
                                                          await widget.repository
                                                              .requestSinglePermission('camera');
                                                          await DuvansiNativeBridge.restartCamera();
                                                        },
                                                        child: Container(
                                                          padding: const EdgeInsets.symmetric(
                                                            horizontal: 20,
                                                            vertical: 12,
                                                          ),
                                                          decoration: BoxDecoration(
                                                            color: DuvansiColors.electricBlue,
                                                            borderRadius:
                                                                BorderRadius.circular(999),
                                                          ),
                                                          child: const Text(
                                                            'Cấp quyền Camera',
                                                            style: TextStyle(
                                                              color: Colors.white,
                                                              fontWeight: FontWeight.w700,
                                                            ),
                                                          ),
                                                        ),
                                                      )
                                                    : Text(
                                                        '${_zoomRatio.toStringAsFixed(1)}x',
                                                        style: TextStyle(
                                                          fontFamily: 'Unbounded',
                                                          fontSize: 28,
                                                          color: Colors.white.withValues(alpha: 0.72),
                                                        ),
                                                      ),
                                              ),
                                            ),
                                    ),

                                  if (_grid)
                                    IgnorePointer(child: CustomPaint(painter: _GridPainter())),

                                  // Golden focus reticle + iOS-style sun EV indicator
                                  if (_focusPoint != null)
                                    Positioned(
                                      left: (_focusPoint!.dx - 30).clamp(8.0, constraints.maxWidth - 94),
                                      top: (_focusPoint!.dy - 30).clamp(8.0, constraints.maxHeight - 68),
                                      child: ScaleTransition(
                                        scale: Tween<double>(begin: 1.4, end: 1.0).animate(
                                          CurvedAnimation(
                                            parent: _reticleCtrl,
                                            curve: DuvansiMotion.springOut,
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Container(
                                              width: 60,
                                              height: 60,
                                              decoration: BoxDecoration(
                                                shape: BoxShape.circle,
                                                border: Border.all(
                                                  color: _afLocked
                                                      ? const Color(0xFFFFCF5C)
                                                      : const Color(0xFFFFD56A),
                                                  width: 2,
                                                ),
                                              ),
                                              child: _afLocked
                                                  ? const Center(
                                                      child: Icon(
                                                        Icons.lock_rounded,
                                                        color: Color(0xFFFFCF5C),
                                                        size: 16,
                                                      ),
                                                    )
                                                  : null,
                                            ),
                                            const SizedBox(width: 6),
                                            GestureDetector(
                                              onTap: () {
                                                HapticFeedback.selectionClick();
                                                setState(() => _showEvSlider = !_showEvSlider);
                                              },
                                              child: Container(
                                                padding: const EdgeInsets.all(4),
                                                decoration: BoxDecoration(
                                                  color: Colors.black.withValues(alpha: 0.45),
                                                  shape: BoxShape.circle,
                                                ),
                                                child: const Icon(
                                                  Icons.wb_sunny_rounded,
                                                  size: 14,
                                                  color: Color(0xFFFFCF5C),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),

                                  // Subtle Chụp bù badge when capturing for a missed past date
                                  if (_isMakeup)
                                    Positioned(
                                      left: 12,
                                      top: 12,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 5,
                                        ),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFFFCF5C).withValues(alpha: 0.90),
                                          borderRadius: BorderRadius.circular(999),
                                        ),
                                        child: Builder(
                                          builder: (_) {
                                            final md = parseDayKey(widget.targetDayKey!);
                                            return Text(
                                              'Chụp bù · ${md.day}/${md.month}',
                                              style: const TextStyle(
                                                fontSize: 10.5,
                                                fontWeight: FontWeight.w800,
                                                color: Colors.black,
                                              ),
                                            );
                                          },
                                        ),
                                      ),
                                    ),

                                  // Floating zoom / EV indicator pill while pinching or sliding exposure
                                  Positioned(
                                    top: 14,
                                    left: 0,
                                    right: 0,
                                    child: Center(
                                      child: AnimatedOpacity(
                                        duration: const Duration(milliseconds: 180),
                                        opacity: (_showZoomPill || _showEvPill) ? 1.0 : 0.0,
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 12,
                                            vertical: 5,
                                          ),
                                          decoration: BoxDecoration(
                                            color: Colors.black.withValues(alpha: 0.56),
                                            borderRadius: BorderRadius.circular(999),
                                          ),
                                          child: Text(
                                            _showEvPill && !_showZoomPill
                                                ? 'EV ${_evBias > 0 ? "+" : ""}${_evBias.toStringAsFixed(1)}'
                                                : '${_zoomRatio.toStringAsFixed(1)}×',
                                            style: const TextStyle(
                                              fontFamily: 'Unbounded',
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w600,
                                              color: Color(0xFFFFCF5C),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),

                                  if (_countdown > 0)
                                    Container(
                                      color: Colors.black.withValues(alpha: 0.30),
                                      child: Center(
                                        child: Text(
                                          '$_countdown',
                                          style: const TextStyle(
                                            fontFamily: 'Unbounded',
                                            fontSize: 78,
                                            color: Colors.white,
                                          ),
                                        ),
                                      ),
                                    ),

                                  IgnorePointer(
                                    child: AnimatedOpacity(
                                      opacity: _showFlash ? 0.92 : 0.0,
                                      duration: const Duration(milliseconds: 85),
                                      child: const ColoredBox(color: Colors.white),
                                    ),
                                  ),

                                  // Viewfinder bottom-right film-strip filter icon button (matches Image 1!)
                                  Positioned(
                                    right: 12,
                                    bottom: 12,
                                    child: BouncyPress(
                                      onTap: () => _toggleDrawer(_CameraDrawer.filters),
                                      child: AnimatedContainer(
                                        duration: const Duration(milliseconds: 240),
                                        curve: DuvansiMotion.springOut,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 8,
                                        ),
                                        decoration: BoxDecoration(
                                          color: _drawer == _CameraDrawer.filters ||
                                                  _activeFilter.id != 'original'
                                              ? const Color(0xFFFFCF5C).withValues(alpha: 0.24)
                                              : Colors.black.withValues(alpha: 0.42),
                                          borderRadius: BorderRadius.circular(14),
                                          border: Border.all(
                                            color: _drawer == _CameraDrawer.filters ||
                                                    _activeFilter.id != 'original'
                                                ? const Color(0xFFFFCF5C)
                                                : Colors.white.withValues(alpha: 0.28),
                                            width: 1.2,
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            const Icon(
                                              Icons.photo_filter_rounded,
                                              size: 17,
                                              color: Colors.white,
                                            ),
                                            if (_activeFilter.id != 'original') ...[
                                              const SizedBox(width: 5),
                                              Container(
                                                width: 8,
                                                height: 8,
                                                decoration: BoxDecoration(
                                                  shape: BoxShape.circle,
                                                  gradient: LinearGradient(
                                                    colors: _activeFilter.swatch,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),

                                  // Optional Live Photo badge inside viewfinder
                                  if (_mode == 'photo' && _livePhoto)
                                    Positioned(
                                      left: 12,
                                      bottom: 12,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 9,
                                          vertical: 5,
                                        ),
                                        decoration: BoxDecoration(
                                          color: Colors.black.withValues(alpha: 0.45),
                                          borderRadius: BorderRadius.circular(999),
                                          border: Border.all(
                                            color: const Color(0xFFFFCF5C).withValues(alpha: 0.8),
                                          ),
                                        ),
                                        child: const Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              Icons.motion_photos_on_rounded,
                                              size: 12,
                                              color: Color(0xFFFFCF5C),
                                            ),
                                            SizedBox(width: 4),
                                            Text(
                                              'LIVE',
                                              style: TextStyle(
                                                fontSize: 10,
                                                fontWeight: FontWeight.w800,
                                                letterSpacing: 0.5,
                                                color: Color(0xFFFFCF5C),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),

              // === 3. Inline EV slider (toggled via top EV button, reticle sun icon, or `Ánh sáng` tile) ===
              AnimatedSize(
                duration: const Duration(milliseconds: 240),
                curve: DuvansiMotion.springOut,
                child: _showEvSlider
                    ? Padding(
                        padding: const EdgeInsets.fromLTRB(22, 4, 18, 2),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.wb_sunny_outlined,
                              color: Color(0xFFFFCF5C),
                              size: 17,
                            ),
                            Expanded(
                              child: SliderTheme(
                                data: SliderTheme.of(context).copyWith(
                                  trackHeight: 2.8,
                                  thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
                                  activeTrackColor: const Color(0xFFFFCF5C),
                                  inactiveTrackColor: Colors.white24,
                                  thumbColor: const Color(0xFFFFCF5C),
                                ),
                                child: Slider(
                                  min: -2.0,
                                  max: 2.0,
                                  value: _evBias,
                                  onChanged: (v) {
                                    setState(() => _evBias = v);
                                    DuvansiNativeBridge.setEv(v);
                                  },
                                  onChangeEnd: (_) => _savePrefs(),
                                ),
                              ),
                            ),
                            GestureDetector(
                              onTap: _evBias.abs() > 0.05
                                  ? () {
                                      HapticFeedback.selectionClick();
                                      setState(() => _evBias = 0.0);
                                      DuvansiNativeBridge.setEv(0.0);
                                      _savePrefs();
                                    }
                                  : null,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: _evBias.abs() > 0.05
                                      ? const Color(0xFFFFCF5C).withValues(alpha: 0.2)
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  '${_evBias >= 0 ? "+" : ""}${_evBias.toStringAsFixed(1)}',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFFFFCF5C),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      )
                    : const SizedBox.shrink(),
              ),

              // === 4. Spring-expanding Drawers (6-dot panel matching Image 2 OR Fujifilm filter tray!) ===
              AnimatedSize(
                duration: const Duration(milliseconds: 340),
                curve: DuvansiMotion.springOut,
                alignment: Alignment.bottomCenter,
                child: switch (_drawer) {
                  _CameraDrawer.controls => _buildControlsDrawer(),
                  _CameraDrawer.filters => _buildFiltersDrawer(),
                  _CameraDrawer.none => const SizedBox.shrink(),
                },
              ),

              // === 5. Zoom Row (`0,6  1x  2  3,7  10`) + 6-Dot Button (matches Image 1!) ===
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
                child: Row(
                  children: [
                    const SizedBox(width: 40),
                    Expanded(
                      child: Center(
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: List.generate(_device.lenses.length, (i) {
                              final lens = _device.lenses[i];
                              final isActive =
                                  (_zoomRatio - lens.zoomRatio).abs() < 0.22 ||
                                      (lens.zoomRatio == 10.0 && _zoomRatio >= 9.2);
                              return Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 5),
                                child: BouncyPress(
                                  onTap: () => _selectZoom(lens.zoomRatio),
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 240),
                                    curve: DuvansiMotion.springOut,
                                    width: isActive ? 38 : 30,
                                    height: isActive ? 38 : 30,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: isActive
                                          ? Colors.white.withValues(alpha: 0.16)
                                          : Colors.transparent,
                                    ),
                                    child: Center(
                                      child: Text(
                                        isActive
                                            ? '${_formatZoomChip(lens.zoomRatio)}x'
                                            : _formatZoomChip(lens.zoomRatio),
                                        style: TextStyle(
                                          fontFamily: 'BeVietnamPro',
                                          fontSize: isActive ? 11.5 : 12,
                                          fontWeight:
                                              isActive ? FontWeight.w800 : FontWeight.w600,
                                          color: isActive
                                              ? const Color(0xFFFFCF5C)
                                              : Colors.white.withValues(alpha: 0.78),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            }),
                          ),
                        ),
                      ),
                    ),
                    // 6-dot expandable menu button (matches Image 1!)
                    BouncyPress(
                      onTap: () => _toggleDrawer(_CameraDrawer.controls),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 240),
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: _drawer == _CameraDrawer.controls
                              ? const Color(0xFFFFCF5C).withValues(alpha: 0.24)
                              : Colors.white.withValues(alpha: 0.14),
                        ),
                        child: AnimatedRotation(
                          turns: _drawer == _CameraDrawer.controls ? 0.25 : 0.0,
                          duration: const Duration(milliseconds: 280),
                          curve: DuvansiMotion.springOut,
                          child: Icon(
                            Icons.apps_rounded,
                            color: _drawer == _CameraDrawer.controls
                                ? const Color(0xFFFFCF5C)
                                : Colors.white,
                            size: 20,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // === 6. Mode Switcher (`Ảnh` · `Video`) ===
              Padding(
                padding: const EdgeInsets.only(top: 4, bottom: 10),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _ModeTab(
                      label: 'Ảnh',
                      active: _mode == 'photo',
                      onTap: () => _switchMode('photo'),
                    ),
                    const SizedBox(width: 24),
                    _ModeTab(
                      label: 'Video',
                      active: _mode == 'video',
                      onTap: () => _switchMode('video'),
                    ),
                  ],
                ),
              ),

              // === 7. Bottom Shutter Row (matches Image 1!) ===
              Padding(
                padding: const EdgeInsets.fromLTRB(26, 2, 26, 18),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    // Recent thumbnail preview with count badge
                    BouncyPress(
                      onTap: widget.onClose,
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.3),
                                width: 1.5,
                              ),
                            ),
                            child: lastItem != null
                                ? ClipOval(
                                    child: PhotoArt(
                                      photo: lastItem,
                                      borderRadius: 99,
                                      showMediaBadge: false,
                                    ),
                                  )
                                : const Icon(
                                    Icons.photo_library_outlined,
                                    color: Colors.white70,
                                    size: 20,
                                  ),
                          ),
                          if (widget.repository.todayPhotoCount > 0)
                            Positioned(
                              right: -3,
                              top: -3,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                                decoration: BoxDecoration(
                                  color: DuvansiColors.electricBlue,
                                  borderRadius: BorderRadius.circular(99),
                                ),
                                child: Text(
                                  '${widget.repository.todayPhotoCount}',
                                  style: const TextStyle(
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),

                    // Double-ring Shutter / Morphing Video Record Button
                    BouncyPress(
                      scaleDown: 0.88,
                      onTap: _onShutter,
                      child: Container(
                        width: 82,
                        height: 82,
                        padding: const EdgeInsets.all(5),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: _mode == 'video'
                                ? const Color(0xFFFF453A).withValues(alpha: 0.92)
                                : (_livePhoto
                                    ? const Color(0xFFFFCF5C)
                                    : Colors.white.withValues(alpha: 0.94)),
                            width: 3.8,
                          ),
                        ),
                        child: Center(
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 220),
                            curve: DuvansiMotion.springOut,
                            width: _recording ? 30 : 62,
                            height: _recording ? 30 : 62,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(_recording ? 9 : 99),
                              color: _mode == 'video'
                                  ? const Color(0xFFFF3B30)
                                  : (_capturing ? DuvansiColors.electricBlue : Colors.white),
                              border: _mode == 'photo' && _livePhoto
                                  ? Border.all(color: const Color(0xFFFFCF5C), width: 2.2)
                                  : null,
                            ),
                          ),
                        ),
                      ),
                    ),

                    // Flip camera button with smooth 180° rotation
                    BouncyPress(
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() {
                          _flipTurns += 0.5;
                          _isFrontCamera = !_isFrontCamera;
                        });
                        DuvansiNativeBridge.switchFacing();
                        _savePrefs();
                      },
                      child: Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.14),
                          shape: BoxShape.circle,
                        ),
                        child: AnimatedRotation(
                          turns: _flipTurns,
                          duration: const Duration(milliseconds: 360),
                          curve: DuvansiMotion.springOut,
                          child: const Icon(
                            Icons.flip_camera_ios_rounded,
                            color: Colors.white,
                            size: 21,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Rounded 2-page 6-dot expandable control drawer (mirrors Image 2!)
  Widget _buildControlsDrawer() {
    final s = widget.repository.settings;
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 6, 12, 4),
      padding: const EdgeInsets.fromLTRB(14, 18, 14, 12),
      decoration: BoxDecoration(
        color: const Color(0xFF15161D),
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: 176,
            child: PageView(
              controller: _controlPageCtrl,
              onPageChanged: (p) => setState(() => _controlPage = p),
              children: [
                // Page 1 — exact 4x2 grid inspired by Image 2
                GridView.count(
                  crossAxisCount: 4,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 6,
                  childAspectRatio: 0.88,
                  children: [
                    _DrawerTile(
                      label: 'Tỷ lệ',
                      badgeText: _aspectRatio,
                      active: _aspectRatio != '4:3',
                      onTap: _cycleAspect,
                    ),
                    _DrawerTile(
                      label: 'Đếm ngược',
                      icon: _timerSec > 0 ? Icons.timer_rounded : Icons.timer_off_outlined,
                      badgeText: _timerSec > 0 ? '${_timerSec}s' : null,
                      active: _timerSec > 0,
                      onTap: _cycleTimer,
                    ),
                    _DrawerTile(
                      label: 'Ánh sáng',
                      icon: Icons.wb_sunny_outlined,
                      active: _showEvSlider || _evBias.abs() > 0.05,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() => _showEvSlider = !_showEvSlider);
                      },
                    ),
                    _DrawerTile(
                      label: 'Chất lượng',
                      badgeText: _qualityHigh ? 'GỐC' : 'NHẸ',
                      active: _qualityHigh,
                      onTap: _toggleQuality,
                    ),
                    _DrawerTile(
                      label: 'Ảnh động',
                      icon: _livePhoto
                          ? Icons.motion_photos_on_rounded
                          : Icons.motion_photos_off_rounded,
                      active: _livePhoto,
                      onTap: _toggleLivePhoto,
                    ),
                    _DrawerTile(
                      label: 'Lưới 3×3',
                      icon: Icons.grid_3x3_rounded,
                      active: _grid,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() => _grid = !_grid);
                        _savePrefs();
                      },
                    ),
                    _DrawerTile(
                      label: 'Flash',
                      icon: _flashMode == 'on'
                          ? Icons.flash_on_rounded
                          : (_flashMode == 'auto'
                              ? Icons.flash_auto_rounded
                              : Icons.flash_off_rounded),
                      active: _flashMode == 'on',
                      onTap: _cycleFlash,
                    ),
                    _DrawerTile(
                      label: 'Kiểu',
                      icon: Icons.photo_filter_rounded,
                      active: _activeFilter.id != 'original',
                      accentGradient: _activeFilter.swatch,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() => _drawer = _CameraDrawer.filters);
                      },
                    ),
                  ],
                ),
                // Page 2 — quick pro actions
                GridView.count(
                  crossAxisCount: 4,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 6,
                  childAspectRatio: 0.88,
                  children: [
                    _DrawerTile(
                      label: 'Góc rộng',
                      badgeText: _formatZoomChip(_minZoom),
                      active: (_zoomRatio - _minZoom).abs() < 0.1,
                      onTap: () => _selectZoom(_minZoom),
                    ),
                    _DrawerTile(
                      label: 'Zoom 10x',
                      badgeText: '10×',
                      active: _zoomRatio >= 9.2,
                      onTap: () => _selectZoom(10.0),
                    ),
                    _DrawerTile(
                      label: 'Đặt lại EV',
                      icon: Icons.exposure_zero_rounded,
                      active: false,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() => _evBias = 0.0);
                        DuvansiNativeBridge.setEv(0.0);
                        _savePrefs();
                      },
                    ),
                    _DrawerTile(
                      label: 'Vị trí',
                      icon: Icons.location_on_outlined,
                      active: s.saveLocation,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        widget.repository.updateSettings(
                          s.copyWith(saveLocation: !s.saveLocation),
                        );
                      },
                    ),
                    _DrawerTile(
                      label: 'Album 2027',
                      icon: Icons.photo_album_outlined,
                      active: s.storageMode == StorageMode.vaultAndAlbum,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        widget.repository.updateSettings(
                          s.copyWith(
                            storageMode: s.storageMode == StorageMode.vaultAndAlbum
                                ? StorageMode.privateVault
                                : StorageMode.vaultAndAlbum,
                          ),
                        );
                      },
                    ),
                    _DrawerTile(
                      label: 'Quay video',
                      icon: Icons.videocam_rounded,
                      active: _mode == 'video',
                      onTap: () => _switchMode(_mode == 'video' ? 'photo' : 'video'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(2, (i) {
              final active = i == _controlPage;
              return AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                margin: const EdgeInsets.symmetric(horizontal: 4),
                width: active ? 16 : 6,
                height: 6,
                decoration: BoxDecoration(
                  color: active ? Colors.white : Colors.white30,
                  borderRadius: BorderRadius.circular(99),
                ),
              );
            }),
          ),
        ],
      ),
    );
  }

  /// Spring-expanding Fujifilm & Film Filter Tray (15 curated presets!)
  Widget _buildFiltersDrawer() {
    final cats = const [
      ('all', 'Tất cả'),
      ('fuji', 'Fujifilm'),
      ('leica', 'Leica'),
      ('ricoh', 'Ricoh GR'),
      ('sony', 'Sony'),
      ('kodak', 'Kodak'),
      ('nikon', 'Nikon/Cine'),
      ('mood', 'Mood'),
    ];
    final items = _visibleFilters;

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 6, 12, 4),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: BoxDecoration(
        color: const Color(0xFF15161D),
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: cats.map((c) {
                      final active = c.$1 == _filterCategory;
                      return Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: BouncyPress(
                          onTap: () {
                            HapticFeedback.selectionClick();
                            setState(() => _filterCategory = c.$1);
                            _savePrefs();
                          },
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 220),
                            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                            decoration: BoxDecoration(
                              color: active
                                  ? const Color(0xFFFFCF5C)
                                  : Colors.white.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              c.$2,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: active ? Colors.black : Colors.white70,
                              ),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ),
              BouncyPress(
                onTap: () => setState(() => _drawer = _CameraDrawer.controls),
                child: Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white.withValues(alpha: 0.10),
                  ),
                  child: const Icon(Icons.apps_rounded, size: 15, color: Colors.white70),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 92,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: items.length,
              separatorBuilder: (_, _) => const SizedBox(width: 9),
              itemBuilder: (_, i) {
                final f = items[i];
                final active = f.id == _activeFilter.id;
                return BouncyPress(
                  onTap: () => _selectFilter(f),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    width: 68,
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: active
                          ? const Color(0xFFFFCF5C).withValues(alpha: 0.16)
                          : Colors.white.withValues(alpha: 0.04),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: active ? const Color(0xFFFFCF5C) : Colors.transparent,
                        width: 1.6,
                      ),
                    ),
                    child: Column(
                      children: [
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(13),
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                DecoratedBox(
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                      colors: f.swatch,
                                    ),
                                  ),
                                ),
                                if (f.badge != null)
                                  Positioned(
                                    left: 4,
                                    top: 4,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 4,
                                        vertical: 1.5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.black.withValues(alpha: 0.52),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        f.badge!,
                                        style: const TextStyle(
                                          fontSize: 7.5,
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: 0.4,
                                          color: Color(0xFFFFCF5C),
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          f.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 9.8,
                            fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                            color: active
                                ? const Color(0xFFFFCF5C)
                                : Colors.white.withValues(alpha: 0.87),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _CircleTopBtn extends StatelessWidget {
  const _CircleTopBtn({
    required this.icon,
    required this.onTap,
    this.active = false,
    this.activeColor = const Color(0xFFFFCF5C),
  });

  final IconData icon;
  final VoidCallback onTap;
  final bool active;
  final Color activeColor;

  @override
  Widget build(BuildContext context) {
    return BouncyPress(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: active
              ? activeColor.withValues(alpha: 0.22)
              : Colors.white.withValues(alpha: 0.12),
        ),
        child: Icon(icon, size: 19, color: active ? activeColor : Colors.white),
      ),
    );
  }
}

class _DrawerTile extends StatelessWidget {
  const _DrawerTile({
    required this.label,
    required this.onTap,
    this.icon,
    this.badgeText,
    this.active = false,
    this.accentGradient,
  });

  final String label;
  final VoidCallback onTap;
  final IconData? icon;
  final String? badgeText;
  final bool active;
  final List<Color>? accentGradient;

  @override
  Widget build(BuildContext context) {
    return BouncyPress(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: accentGradient != null && active
                  ? LinearGradient(colors: accentGradient!)
                  : null,
              color: accentGradient != null && active
                  ? null
                  : (active
                      ? const Color(0xFFFFCF5C).withValues(alpha: 0.2)
                      : Colors.white.withValues(alpha: 0.08)),
              border: active
                  ? Border.all(
                      color: const Color(0xFFFFCF5C).withValues(alpha: 0.72),
                      width: 1.2,
                    )
                  : null,
            ),
            child: Center(
              child: badgeText != null && icon == null
                  ? Text(
                      badgeText!,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: active ? const Color(0xFFFFCF5C) : Colors.white,
                      ),
                    )
                  : Icon(
                      icon ?? Icons.tune_rounded,
                      size: 22,
                      color: active ? const Color(0xFFFFCF5C) : Colors.white,
                    ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: active ? FontWeight.w700 : FontWeight.w500,
              color: active ? const Color(0xFFFFCF5C) : Colors.white70,
            ),
          ),
        ],
      ),
    );
  }
}

class _ModeTab extends StatelessWidget {
  const _ModeTab({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return BouncyPress(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedDefaultTextStyle(
            duration: const Duration(milliseconds: 220),
            style: TextStyle(
              fontFamily: 'BeVietnamPro',
              fontSize: 14,
              fontWeight: active ? FontWeight.w800 : FontWeight.w600,
              color: active ? const Color(0xFFFFCF5C) : Colors.white60,
            ),
            child: Text(label),
          ),
          const SizedBox(height: 4),
          AnimatedContainer(
            duration: const Duration(milliseconds: 240),
            curve: DuvansiMotion.springOut,
            width: active ? 18 : 0,
            height: 2.5,
            decoration: BoxDecoration(
              color: const Color(0xFFFFCF5C),
              borderRadius: BorderRadius.circular(99),
            ),
          ),
        ],
      ),
    );
  }
}

class _GridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = Colors.white.withValues(alpha: 0.22)
      ..strokeWidth = 0.9;
    canvas.drawLine(Offset(size.width / 3, 0), Offset(size.width / 3, size.height), p);
    canvas.drawLine(Offset(size.width * 2 / 3, 0), Offset(size.width * 2 / 3, size.height), p);
    canvas.drawLine(Offset(0, size.height / 3), Offset(size.width, size.height / 3), p);
    canvas.drawLine(Offset(0, size.height * 2 / 3), Offset(size.width, size.height * 2 / 3), p);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
