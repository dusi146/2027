import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../models/journal_models.dart';
import '../services/journal_repository.dart';
import '../services/native_bridge.dart';
import '../theme/duvansi_theme.dart';
import '../widgets/motion.dart';
import '../widgets/photo_art.dart';

/// Embedded live CameraX camera view with smooth split-curtain open/close animation.
/// Hardware optimization runs silently under the hood without cluttering the UI.
class CameraOverlay extends StatefulWidget {
  const CameraOverlay({
    super.key,
    required this.repository,
    required this.progress,
    required this.onClose,
  });

  final JournalRepository repository;
  final Animation<double> progress;
  final VoidCallback onClose;

  @override
  State<CameraOverlay> createState() => _CameraOverlayState();
}

class _CameraOverlayState extends State<CameraOverlay>
    with SingleTickerProviderStateMixin {
  int _lensIdx = 1;
  int _filterIdx = 0;
  String _aspectRatio = '4:3';
  String _flashMode = 'auto';
  int _timerSec = 0;
  int _countdown = 0;
  double _evBias = 0.0;
  bool _grid = true;
  bool _qualityHigh = true;
  bool _afLocked = false;
  Offset? _focusPoint;
  bool _showFlash = false;
  bool _capturing = false;
  Timer? _timer;

  late final AnimationController _reticleCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 340),
  );

  DeviceProfile get _device => widget.repository.deviceProfile;
  LensPreset get _activeLens => _device.lenses[_lensIdx.clamp(0, _device.lenses.length - 1)];
  CameraFilterPreset get _activeFilter =>
      CameraFilterPreset.all[_filterIdx.clamp(0, CameraFilterPreset.all.length - 1)];
  bool get _hasCamPerm => widget.repository.permissions['camera'] ?? false;

  @override
  void initState() {
    super.initState();
    _grid = widget.repository.settings.gridEnabled;
    _qualityHigh = widget.repository.settings.defaultQualityHigh;
    _lensIdx = _device.lenses.indexWhere((l) => l.zoomRatio == 1.0);
    if (_lensIdx < 0) _lensIdx = 0;
    DuvansiNativeBridge.setCameraConfig(_aspectRatio, _qualityHigh);
    DuvansiNativeBridge.setZoom(_activeLens.zoomRatio);
    DuvansiNativeBridge.setFlash(_flashMode);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _reticleCtrl.dispose();
    super.dispose();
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
  }

  void _toggleQuality() {
    HapticFeedback.selectionClick();
    final next = !_qualityHigh;
    setState(() => _qualityHigh = next);
    DuvansiNativeBridge.setCameraConfig(_aspectRatio, next);
  }

  void _selectLens(int i) {
    HapticFeedback.selectionClick();
    setState(() => _lensIdx = i);
    DuvansiNativeBridge.setZoom(_device.lenses[i].zoomRatio);
  }

  void _onFocusTap(Offset localPos, Size boxSize, {bool lock = false}) {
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
    if (_capturing || _countdown > 0) return;
    if (!_hasCamPerm && !kIsWeb) {
      await widget.repository.requestSinglePermission('camera');
      await DuvansiNativeBridge.restartCamera();
      return;
    }
    if (_timerSec > 0) {
      setState(() => _countdown = _timerSec);
      _timer?.cancel();
      _timer = Timer.periodic(const Duration(seconds: 1), (t) {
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

  Future<void> _executeCapture() async {
    HapticFeedback.mediumImpact();
    setState(() {
      _capturing = true;
      _showFlash = true;
    });
    await Future.delayed(const Duration(milliseconds: 90));
    if (mounted) setState(() => _showFlash = false);

    final photo = await widget.repository.captureTodayPhoto(
      lens: _activeLens,
      aspectRatio: _aspectRatio,
      qualityHigh: _qualityHigh,
      evBias: _evBias,
      filterId: _activeFilter.id,
      note: '',
      mood: MoodType.happy,
      tags: const [],
      setAsCover: !widget.repository.hasCapturedToday,
    );

    if (!mounted) return;
    setState(() => _capturing = false);
    if (photo != null) {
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
    var setAsCover = widget.repository.todayPhotoCount <= 1;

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
                              'Đã lưu ảnh hôm nay',
                              style: Theme.of(ctx).textTheme.titleMedium,
                            ),
                            if (photo.locationLabel != null) ...[
                              const SizedBox(height: 4),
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
                  if (widget.repository.todayPhotoCount > 1) ...[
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
                          padding: const EdgeInsets.symmetric(horizontal: 18),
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

  @override
  Widget build(BuildContext context) {
    final aspectValue = switch (_aspectRatio) {
      '1:1' => 1.0,
      '16:9' => 9 / 16,
      _ => 3 / 4,
    };
    final isAndroid = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
    final isIOS = !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

    return AnimatedBuilder(
      animation: widget.progress,
      builder: (context, child) {
        final p = Curves.easeOutCubic.transform(widget.progress.value);
        return IgnorePointer(
          ignoring: widget.progress.value < 0.05,
          child: Opacity(
            opacity: p.clamp(0.0, 1.0),
            child: Transform.scale(
              scale: 0.88 + p * 0.12,
              child: child,
            ),
          ),
        );
      },
      child: Material(
        color: const Color(0xFF060814),
        child: SafeArea(
          child: Column(
            children: [
              // Clean minimal top controls
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                child: Row(
                  children: [
                    BouncyPress(
                      onTap: widget.onClose,
                      child: Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.12),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.close_rounded, color: Colors.white, size: 20),
                      ),
                    ),
                    const Spacer(),
                    _TopPill(
                      label: _flashMode.toUpperCase(),
                      active: _flashMode == 'on',
                      onTap: _cycleFlash,
                    ),
                    const SizedBox(width: 7),
                    _TopPill(
                      label: _aspectRatio,
                      active: _aspectRatio == '4:3',
                      onTap: _cycleAspect,
                    ),
                    const SizedBox(width: 7),
                    _TopPill(
                      label: _timerSec == 0 ? '0s' : '${_timerSec}s',
                      active: _timerSec > 0,
                      onTap: _cycleTimer,
                    ),
                    const SizedBox(width: 7),
                    _TopPill(
                      label: _qualityHigh ? 'GỐC' : 'NHẸ',
                      active: _qualityHigh,
                      onTap: _toggleQuality,
                    ),
                    const SizedBox(width: 7),
                    _TopPill(
                      label: '3×3',
                      active: _grid,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() => _grid = !_grid);
                      },
                    ),
                  ],
                ),
              ),

              // Real CameraX Viewfinder
              Expanded(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: AspectRatio(
                      aspectRatio: aspectValue,
                      child: LayoutBuilder(
                        builder: (context, constraints) => GestureDetector(
                          onTapDown: (d) => _onFocusTap(d.localPosition, constraints.biggest),
                          onLongPressStart: (d) => _onFocusTap(
                            d.localPosition,
                            constraints.biggest,
                            lock: true,
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(30),
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                ColorFiltered(
                                  colorFilter: ColorFilter.matrix(_activeFilter.matrix),
                                  child: (isAndroid || isIOS) && _hasCamPerm
                                      ? (isIOS
                                          ? const UiKitView(
                                              viewType: 'com.duvansi.app/camera_view',
                                            )
                                          : const AndroidView(
                                              viewType: 'com.duvansi.app/camera_view',
                                            ))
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
                                                        borderRadius: BorderRadius.circular(999),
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
                                                    _activeLens.label,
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

                                if (_focusPoint != null)
                                  Positioned(
                                    left: _focusPoint!.dx - 32,
                                    top: _focusPoint!.dy - 32,
                                    child: ScaleTransition(
                                      scale: Tween<double>(begin: 1.4, end: 1.0).animate(
                                        CurvedAnimation(
                                          parent: _reticleCtrl,
                                          curve: DuvansiMotion.springOut,
                                        ),
                                      ),
                                      child: Container(
                                        width: 64,
                                        height: 64,
                                        decoration: BoxDecoration(
                                          borderRadius: BorderRadius.circular(18),
                                          border: Border.all(
                                            color: _afLocked
                                                ? DuvansiColors.amber
                                                : DuvansiColors.litCyan,
                                            width: 2,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),

                                if (_countdown > 0)
                                  Container(
                                    color: Colors.black.withValues(alpha: 0.28),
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
                                    duration: const Duration(milliseconds: 90),
                                    child: const ColoredBox(color: Colors.white),
                                  ),
                                ),

                                Positioned(
                                  right: 14,
                                  bottom: 14,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.black.withValues(alpha: 0.36),
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      'EV ${_evBias >= 0 ? "+" : ""}${_evBias.toStringAsFixed(1)}',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: Colors.white,
                                      ),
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

              // Color filter strip + Lens pills + EV + Shutter + Flip
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: Column(
                  children: [
                    SizedBox(
                      height: 36,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: CameraFilterPreset.all.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 8),
                        itemBuilder: (_, i) {
                          final f = CameraFilterPreset.all[i];
                          final active = i == _filterIdx;
                          return BouncyPress(
                            onTap: () {
                              HapticFeedback.selectionClick();
                              setState(() => _filterIdx = i);
                            },
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 220),
                              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                              decoration: BoxDecoration(
                                color: active
                                    ? Colors.white.withValues(alpha: 0.96)
                                    : Colors.white.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(DuvansiRadii.pill),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 14,
                                    height: 14,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      gradient: LinearGradient(colors: f.swatch),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    f.label,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      color: active
                                          ? DuvansiColors.royalBlue
                                          : Colors.white.withValues(alpha: 0.86),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(DuvansiRadii.pill),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: List.generate(_device.lenses.length, (i) {
                          final lens = _device.lenses[i];
                          final active = i == _lensIdx;
                          return BouncyPress(
                            onTap: () => _selectLens(i),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 240),
                              curve: DuvansiMotion.springOut,
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                              decoration: BoxDecoration(
                                color: active ? Colors.white : Colors.transparent,
                                borderRadius: BorderRadius.circular(DuvansiRadii.pill),
                              ),
                              child: Text(
                                lens.label,
                                style: TextStyle(
                                  fontFamily: 'Unbounded',
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: active ? DuvansiColors.royalBlue : Colors.white70,
                                ),
                              ),
                            ),
                          );
                        }),
                      ),
                    ),
                    const SizedBox(height: 6),
                    SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: 3,
                        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
                        activeTrackColor: DuvansiColors.litCyan,
                        inactiveTrackColor: Colors.white24,
                        thumbColor: Colors.white,
                      ),
                      child: Slider(
                        min: -2.0,
                        max: 2.0,
                        value: _evBias,
                        onChanged: (v) {
                          setState(() => _evBias = v);
                          DuvansiNativeBridge.setEv(v);
                        },
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        SizedBox(
                          width: 64,
                          child: Center(
                            child: Text(
                              '${widget.repository.todayPhotoCount} ảnh',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: Colors.white70,
                              ),
                            ),
                          ),
                        ),
                        BouncyPress(
                          scaleDown: 0.88,
                          onTap: _onShutter,
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            width: 80,
                            height: 80,
                            padding: const EdgeInsets.all(5),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.92),
                                width: 4,
                              ),
                            ),
                            child: Container(
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: _capturing
                                    ? DuvansiColors.heroGradient()
                                    : const LinearGradient(
                                        colors: [Colors.white, Color(0xFFE8EDFF)],
                                      ),
                              ),
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 64,
                          child: Center(
                            child: BouncyPress(
                              onTap: () {
                                HapticFeedback.selectionClick();
                                DuvansiNativeBridge.switchFacing();
                              },
                              child: Container(
                                width: 46,
                                height: 46,
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.14),
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.flip_camera_ios_rounded,
                                  color: Colors.white,
                                  size: 20,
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
            ],
          ),
        ),
      ),
    );
  }
}

class _TopPill extends StatelessWidget {
  const _TopPill({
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
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: active ? DuvansiColors.electricBlue : Colors.white.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(DuvansiRadii.pill),
        ),
        child: Text(
          label,
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
        ),
      ),
    );
  }
}

class _GridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = Colors.white.withValues(alpha: 0.22)
      ..strokeWidth = 1;
    canvas.drawLine(Offset(size.width / 3, 0), Offset(size.width / 3, size.height), p);
    canvas.drawLine(Offset(size.width * 2 / 3, 0), Offset(size.width * 2 / 3, size.height), p);
    canvas.drawLine(Offset(0, size.height / 3), Offset(size.width, size.height / 3), p);
    canvas.drawLine(Offset(0, size.height * 2 / 3), Offset(size.width, size.height * 2 / 3), p);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
