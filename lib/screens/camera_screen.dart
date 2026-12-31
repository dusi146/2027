import 'dart:async';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../models/journal_models.dart';
import '../services/journal_repository.dart';
import '../theme/duvansi_theme.dart';
import '../widgets/motion.dart';

class CameraScreen extends StatefulWidget {
  const CameraScreen({super.key, required this.repository});

  final JournalRepository repository;

  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen>
    with SingleTickerProviderStateMixin {
  int _lensIdx = 1;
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
    duration: const Duration(milliseconds: 360),
  );

  DeviceProfile get _device => widget.repository.deviceProfile;
  LensPreset get _activeLens => _device.lenses[_lensIdx.clamp(0, _device.lenses.length - 1)];

  @override
  void initState() {
    super.initState();
    _grid = widget.repository.settings.gridEnabled;
    _qualityHigh = widget.repository.settings.defaultQualityHigh;
    _lensIdx = _device.lenses.indexWhere((l) => l.zoomRatio == 1.0);
    if (_lensIdx < 0) _lensIdx = 0;
  }

  @override
  void dispose() {
    _timer?.cancel();
    _reticleCtrl.dispose();
    super.dispose();
  }

  void _cycleFlash() {
    HapticFeedback.selectionClick();
    setState(() {
      _flashMode = switch (_flashMode) {
        'auto' => 'on',
        'on' => 'off',
        _ => 'auto',
      };
    });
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
    setState(() {
      _aspectRatio = switch (_aspectRatio) {
        '4:3' => '1:1',
        '1:1' => '16:9',
        _ => '4:3',
      };
    });
  }

  void _onFocusTap(Offset localPos, {bool lock = false}) {
    HapticFeedback.lightImpact();
    setState(() {
      _focusPoint = localPos;
      _afLocked = lock;
    });
    _reticleCtrl
      ..reset()
      ..forward();
  }

  Future<void> _onShutter() async {
    if (_capturing || _countdown > 0) return;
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
    await Future.delayed(const Duration(milliseconds: 110));
    if (mounted) setState(() => _showFlash = false);
    await Future.delayed(const Duration(milliseconds: 130));
    if (!mounted) return;
    setState(() => _capturing = false);
    _openReviewSheet();
  }

  void _openReviewSheet() {
    final noteCtrl = TextEditingController();
    final tagCtrl = TextEditingController();
    var mood = MoodType.happy;
    var setAsCover = !widget.repository.hasCapturedToday;
    var saving = false;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          final isDark = Theme.of(ctx).brightness == Brightness.dark;
          final vibe = DuvansiVibe.byId(widget.repository.profile?.vibeId ?? 'ocean');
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
                      Container(
                        width: 68,
                        height: 68,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [vibe.primary, vibe.secondary],
                          ),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Center(
                          child: Text(
                            _activeLens.label,
                            style: const TextStyle(
                              fontFamily: 'Unbounded',
                              fontSize: 15,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Lưu khoảnh khắc hôm nay',
                              style: Theme.of(ctx).textTheme.titleMedium,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${_device.displayName} · ${_activeLens.focalLengthMm}mm · ${_qualityHigh ? "Gốc" : "Nhẹ"}',
                              style: Theme.of(ctx).textTheme.labelSmall,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              widget.repository.settings.storageMode ==
                                      StorageMode.vaultAndAlbum
                                  ? 'Lưu Vault + Album 2027'
                                  : 'Chỉ lưu Vault riêng (không lẫn thư viện)',
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: DuvansiColors.mint,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: noteCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      hintText: 'Ghi chú nhanh cho tấm này...',
                    ),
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
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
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
                    decoration: const InputDecoration(
                      hintText: 'Tag (ngăn cách bởi dấu phẩy): cafe, chill',
                    ),
                  ),
                  if (widget.repository.hasCapturedToday) ...[
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        const Text(
                          'Đặt làm ảnh bìa hôm nay',
                          style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                        ),
                        const Spacer(),
                        Switch.adaptive(
                          value: setAsCover,
                          activeTrackColor: DuvansiColors.electricBlue,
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
                          height: 52,
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          decoration: BoxDecoration(
                            color: isDark
                                ? DuvansiColors.cardMutedDark
                                : DuvansiColors.cardMutedLight,
                            borderRadius: BorderRadius.circular(DuvansiRadii.pill),
                          ),
                          child: const Center(
                            child: Text(
                              'Chụp lại',
                              style: TextStyle(fontWeight: FontWeight.w600),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: BouncyPress(
                          onTap: saving
                              ? null
                              : () async {
                                  setSheet(() => saving = true);
                                  final tags = tagCtrl.text
                                      .split(',')
                                      .map((e) => e.trim().replaceAll('#', ''))
                                      .where((e) => e.isNotEmpty)
                                      .toList();
                                  await widget.repository.captureTodayPhoto(
                                    lens: _activeLens,
                                    aspectRatio: _aspectRatio,
                                    qualityHigh: _qualityHigh,
                                    evBias: _evBias,
                                    flashMode: _flashMode,
                                    note: noteCtrl.text,
                                    mood: mood,
                                    tags: tags,
                                    setAsCover: setAsCover,
                                  );
                                  if (ctx.mounted) Navigator.pop(ctx);
                                  if (mounted) Navigator.pop(context, true);
                                },
                          child: Container(
                            height: 52,
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [vibe.primary, vibe.secondary],
                              ),
                              borderRadius: BorderRadius.circular(DuvansiRadii.pill),
                            ),
                            child: Center(
                              child: saving
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.4,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Text(
                                      'Lưu vào Vault',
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

    return Scaffold(
      backgroundColor: const Color(0xFF060814),
      body: SafeArea(
        child: Column(
          children: [
            // Top bar
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
              child: Row(
                children: [
                  BouncyPress(
                    onTap: () => Navigator.pop(context),
                    child: Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.12),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.close_rounded,
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                  ),
                  const Spacer(),
                  _TopPill(
                    label: _flashMode.toUpperCase(),
                    active: _flashMode == 'on',
                    onTap: _cycleFlash,
                  ),
                  const SizedBox(width: 8),
                  _TopPill(
                    label: _aspectRatio,
                    active: _aspectRatio == '4:3',
                    onTap: _cycleAspect,
                  ),
                  const SizedBox(width: 8),
                  _TopPill(
                    label: _timerSec == 0 ? '0s' : '${_timerSec}s',
                    active: _timerSec > 0,
                    onTap: _cycleTimer,
                  ),
                  const SizedBox(width: 8),
                  _TopPill(
                    label: _qualityHigh ? 'GỐC' : 'NHẸ',
                    active: _qualityHigh,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => _qualityHigh = !_qualityHigh);
                    },
                  ),
                  const SizedBox(width: 8),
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

            // Animated Viewfinder
            Expanded(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 360),
                    curve: DuvansiMotion.springOut,
                    child: AspectRatio(
                      aspectRatio: aspectValue,
                      child: LayoutBuilder(
                        builder: (context, constraints) => GestureDetector(
                          onTapDown: (d) => _onFocusTap(d.localPosition),
                          onLongPressStart: (d) =>
                              _onFocusTap(d.localPosition, lock: true),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(32),
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                // Live viewfinder preview backdrop (native preview plugs here)
                                AnimatedContainer(
                                  duration: const Duration(milliseconds: 420),
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                      colors: [
                                        Color.lerp(
                                          const Color(0xFF10194F),
                                          const Color(0xFF283A9E),
                                          (_evBias + 2) / 4,
                                        )!,
                                        Color.lerp(
                                          const Color(0xFF191D42),
                                          DuvansiColors.violet,
                                          0.35 + ((_evBias + 2) / 8),
                                        )!,
                                      ],
                                    ),
                                  ),
                                  child: Center(
                                    child: AnimatedScale(
                                      duration: const Duration(milliseconds: 380),
                                      curve: DuvansiMotion.springOut,
                                      scale: 0.92 + (_activeLens.zoomRatio * 0.08).clamp(0.0, 0.35),
                                      child: Container(
                                        width: 146,
                                        height: 146,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          gradient: RadialGradient(
                                            colors: [
                                              DuvansiColors.electricBlue
                                                  .withValues(alpha: 0.42),
                                              DuvansiColors.violet
                                                  .withValues(alpha: 0.16),
                                              Colors.transparent,
                                            ],
                                          ),
                                        ),
                                        child: Center(
                                          child: Text(
                                            _activeLens.label,
                                            style: TextStyle(
                                              fontFamily: 'Unbounded',
                                              fontSize: 22,
                                              fontWeight: FontWeight.w500,
                                              color: Colors.white
                                                  .withValues(alpha: 0.85),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),

                                // 3x3 Composition Grid
                                if (_grid)
                                  IgnorePointer(
                                    child: CustomPaint(painter: _GridPainter()),
                                  ),

                                // Device tuning tag at top-left
                                Positioned(
                                  left: 14,
                                  top: 14,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 11,
                                      vertical: 5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.black.withValues(alpha: 0.38),
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      '${_device.displayName} · ${_device.hdrLabel}',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: DuvansiColors.litCyan,
                                      ),
                                    ),
                                  ),
                                ),

                                // Tap-to-focus reticle
                                if (_focusPoint != null)
                                  Positioned(
                                    left: _focusPoint!.dx - 34,
                                    top: _focusPoint!.dy - 34,
                                    child: ScaleTransition(
                                      scale: Tween<double>(begin: 1.4, end: 1.0)
                                          .animate(
                                        CurvedAnimation(
                                          parent: _reticleCtrl,
                                          curve: DuvansiMotion.springOut,
                                        ),
                                      ),
                                      child: Container(
                                        width: 68,
                                        height: 68,
                                        decoration: BoxDecoration(
                                          borderRadius: BorderRadius.circular(18),
                                          border: Border.all(
                                            color: _afLocked
                                                ? DuvansiColors.amber
                                                : DuvansiColors.litCyan,
                                            width: 2,
                                          ),
                                        ),
                                        child: _afLocked
                                            ? const Align(
                                                alignment: Alignment.topCenter,
                                                child: Padding(
                                                  padding: EdgeInsets.only(top: 3),
                                                  child: Text(
                                                    'AE/AF',
                                                    style: TextStyle(
                                                      fontSize: 9,
                                                      fontWeight: FontWeight.w700,
                                                      color: DuvansiColors.amber,
                                                    ),
                                                  ),
                                                ),
                                              )
                                            : null,
                                      ),
                                    ),
                                  ),

                                // Timer countdown ring
                                if (_countdown > 0)
                                  Container(
                                    color: Colors.black.withValues(alpha: 0.25),
                                    child: Center(
                                      child: AnimatedSwitcher(
                                        duration: const Duration(milliseconds: 220),
                                        child: Text(
                                          '$_countdown',
                                          key: ValueKey(_countdown),
                                          style: const TextStyle(
                                            fontFamily: 'Unbounded',
                                            fontSize: 78,
                                            fontWeight: FontWeight.w600,
                                            color: Colors.white,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),

                                // Shutter flash
                                IgnorePointer(
                                  child: AnimatedOpacity(
                                    opacity: _showFlash ? 0.92 : 0.0,
                                    duration: const Duration(milliseconds: 90),
                                    child: const ColoredBox(color: Colors.white),
                                  ),
                                ),

                                // EV label bottom-right
                                Positioned(
                                  right: 14,
                                  bottom: 14,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 5,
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
            ),

            // Lens selector + EV + Shutter
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 10, 22, 20),
              child: Column(
                children: [
                  // Animated lens pills tuned per device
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
                          onTap: () => setState(() => _lensIdx = i),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 240),
                            curve: DuvansiMotion.springOut,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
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
                                color: active
                                    ? DuvansiColors.royalBlue
                                    : Colors.white70,
                              ),
                            ),
                          ),
                        );
                      }),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _activeLens.description,
                    style: const TextStyle(
                      fontSize: 12,
                      color: Colors.white60,
                      fontWeight: FontWeight.w500,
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
                      onChanged: (v) => setState(() => _evBias = v),
                    ),
                  ),
                  const SizedBox(height: 6),
                  // Shutter row (strictly NO gallery import button!)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      Container(
                        width: 68,
                        alignment: Alignment.center,
                        child: Text(
                          '${widget.repository.todayPhotoCount} hôm nay',
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: Colors.white60,
                          ),
                        ),
                      ),
                      BouncyPress(
                        scaleDown: 0.88,
                        onTap: _onShutter,
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          width: 82,
                          height: 82,
                          padding: const EdgeInsets.all(5),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.9),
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
                      Container(
                        width: 68,
                        alignment: Alignment.center,
                        child: Text(
                          widget.repository.settings.storageMode ==
                                  StorageMode.vaultAndAlbum
                              ? 'Album 2027'
                              : 'Vault',
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: DuvansiColors.litCyan,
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
          color: active
              ? DuvansiColors.electricBlue
              : Colors.white.withValues(alpha: 0.12),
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
