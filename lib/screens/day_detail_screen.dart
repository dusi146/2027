import 'dart:async';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../models/journal_models.dart';
import '../services/journal_repository.dart';
import '../theme/duvansi_theme.dart';
import '../widgets/motion.dart';
import '../widgets/photo_art.dart';
import '../widgets/video_player_widget.dart';

class DayDetailScreen extends StatefulWidget {
  const DayDetailScreen({
    super.key,
    required this.repository,
    required this.dayKey,
    this.initialPhotoId,
  });

  final JournalRepository repository;
  final String dayKey;
  final String? initialPhotoId;

  @override
  State<DayDetailScreen> createState() => _DayDetailScreenState();
}

class _DayDetailScreenState extends State<DayDetailScreen> {
  late PageController _pageController;
  int _index = 0;

  @override
  void initState() {
    super.initState();
    final photos = widget.repository.photosForDay(widget.dayKey);
    if (widget.initialPhotoId != null) {
      final found = photos.indexWhere((p) => p.photoId == widget.initialPhotoId);
      if (found >= 0) _index = found;
    }
    _pageController = PageController(initialPage: _index);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  String _formatDateTitle(String dk) {
    final dt = parseDayKey(dk);
    const weekdays = ['', 'Thứ 2', 'Thứ 3', 'Thứ 4', 'Thứ 5', 'Thứ 6', 'Thứ 7', 'Chủ nhật'];
    return '${weekdays[dt.weekday]}, ${dt.day}/${dt.month}/${dt.year}';
  }

  void _openEditNote(PhotoItem photo) {
    final ctrl = TextEditingController(text: photo.note);
    var mood = photo.mood;
    final tagCtrl = TextEditingController(text: photo.tags.join(', '));
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          final isDark = Theme.of(ctx).brightness == Brightness.dark;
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
                      width: 42,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.grey.withValues(alpha: 0.35),
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text('Ghi chú khoảnh khắc', style: Theme.of(ctx).textTheme.titleLarge),
                  const SizedBox(height: 14),
                  TextField(
                    controller: ctrl,
                    maxLines: 3,
                    decoration: const InputDecoration(hintText: 'Viết gì đó về hôm nay...'),
                  ),
                  const SizedBox(height: 14),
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
                  const SizedBox(height: 14),
                  TextField(
                    controller: tagCtrl,
                    decoration: const InputDecoration(hintText: 'Tag: cafe, sunset, walk'),
                  ),
                  const SizedBox(height: 18),
                  BouncyPress(
                    onTap: () async {
                      final tags = tagCtrl.text
                          .split(',')
                          .map((e) => e.trim().replaceAll('#', ''))
                          .where((e) => e.isNotEmpty)
                          .toList();
                      await widget.repository.updatePhotoNote(
                        photo.photoId,
                        note: ctrl.text,
                        mood: mood,
                        tags: tags,
                      );
                      if (ctx.mounted) Navigator.pop(ctx);
                    },
                    child: Container(
                      height: 52,
                      decoration: BoxDecoration(
                        gradient: DuvansiColors.heroGradient(),
                        borderRadius: BorderRadius.circular(DuvansiRadii.pill),
                      ),
                      child: const Center(
                        child: Text(
                          'Lưu ghi chú',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _openExif(PhotoItem photo) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final dt = photo.capturedAtUtc.toLocal();
    final timeStr =
        '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')} · ${dt.day}/${dt.month}/${dt.year}';
    final filterPreset = CameraFilterPreset.byId(photo.filterId);
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: const EdgeInsets.fromLTRB(22, 14, 22, 30),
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
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              photo.isVideo ? 'Thông tin video' : 'Thông tin ảnh',
              style: Theme.of(ctx).textTheme.titleLarge,
            ),
            const SizedBox(height: 14),
            if (photo.locationLabel != null)
              _ExifRow(label: 'Vị trí', value: photo.locationLabel!),
            _ExifRow(
              label: 'Định dạng',
              value: photo.isVideo
                  ? 'Video (${formatDurationMs(photo.durationMs)})'
                  : (photo.isLivePhoto ? 'Ảnh Live' : 'Ảnh tĩnh'),
            ),
            if (filterPreset.id != 'original')
              _ExifRow(
                label: 'Màu phim',
                value: filterPreset.badge != null
                    ? '${filterPreset.label} (${filterPreset.badge})'
                    : filterPreset.label,
              ),
            _ExifRow(label: 'Tiêu cự', value: '${photo.lensLabel} · ${photo.focalLengthMm}mm'),
            if (!photo.isVideo)
              _ExifRow(label: 'Phơi sáng', value: 'ISO ${photo.iso} · ${photo.shutterSpeed}'),
            _ExifRow(label: 'Độ phân giải', value: '${photo.width} × ${photo.height}'),
            _ExifRow(label: 'Dung lượng', value: formatBytes(photo.sizeBytes)),
            _ExifRow(label: 'Thời gian', value: timeStr),
            if (photo.isMakeup)
              const _ExifRow(label: 'Ghi nhận', value: 'Chụp bù'),
            _ExifRow(label: 'Đồng bộ', value: photo.syncState.label),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.repository,
      builder: (context, _) {
        final photos = widget.repository.photosForDay(widget.dayKey);
        if (photos.isEmpty) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) Navigator.of(context).maybePop();
          });
          return const Scaffold(body: SizedBox.shrink());
        }
        final safeIndex = _index.clamp(0, photos.length - 1);
        final current = photos[safeIndex];
        final coverId = widget.repository.dayEntry(widget.dayKey)?.coverPhotoId;
        final isCover = coverId == current.photoId || (coverId == null && safeIndex == 0);
        final isDark = Theme.of(context).brightness == Brightness.dark;

        return Scaffold(
          body: SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
                  child: Row(
                    children: [
                      BouncyPress(
                        onTap: () => Navigator.pop(context),
                        child: Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: isDark ? DuvansiColors.cardDark : DuvansiColors.cardLight,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _formatDateTitle(widget.dayKey),
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            Text(
                              current.locationLabel != null
                                  ? '${safeIndex + 1}/${photos.length} · ${current.locationLabel}'
                                  : '${safeIndex + 1}/${photos.length} mục',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.labelSmall,
                            ),
                          ],
                        ),
                      ),
                      BouncyPress(
                        onTap: () => _openExif(current),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          decoration: BoxDecoration(
                            color: isDark ? DuvansiColors.cardDark : DuvansiColors.cardLight,
                            borderRadius: BorderRadius.circular(DuvansiRadii.pill),
                          ),
                          child: const Text(
                            'Chi tiết',
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                Expanded(
                  child: PageView.builder(
                    controller: _pageController,
                    itemCount: photos.length,
                    onPageChanged: (i) {
                      HapticFeedback.selectionClick();
                      setState(() => _index = i);
                    },
                    itemBuilder: (context, i) {
                      final p = photos[i];
                      return Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
                        child: _MediaStage(photo: p, isActive: i == safeIndex),
                      );
                    },
                  ),
                ),

                if (photos.length > 1)
                  SizedBox(
                    height: 68,
                    child: ListView.separated(
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
                      scrollDirection: Axis.horizontal,
                      itemCount: photos.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (context, i) {
                        final p = photos[i];
                        final active = i == safeIndex;
                        return BouncyPress(
                          onTap: () => _pageController.animateToPage(
                            i,
                            duration: const Duration(milliseconds: 340),
                            curve: DuvansiMotion.springOut,
                          ),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 220),
                            width: active ? 56 : 46,
                            padding: const EdgeInsets.all(2.5),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(14),
                              border: active
                                  ? Border.all(color: DuvansiColors.electricBlue, width: 2.5)
                                  : null,
                            ),
                            child: PhotoArt(photo: p, borderRadius: 11, showMediaBadge: false),
                          ),
                        );
                      },
                    ),
                  ),

                Container(
                  margin: const EdgeInsets.fromLTRB(18, 8, 18, 16),
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: isDark ? DuvansiColors.cardDark : DuvansiColors.cardLight,
                    borderRadius: BorderRadius.circular(DuvansiRadii.lg),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: current.mood.color.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(DuvansiRadii.pill),
                            ),
                            child: Text(
                              current.mood.label,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: current.mood.color,
                              ),
                            ),
                          ),
                          const Spacer(),
                          if (current.locationLabel != null)
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.location_on_rounded,
                                  size: 13,
                                  color: DuvansiColors.electricBlue,
                                ),
                                const SizedBox(width: 2),
                                Text(
                                  current.locationLabel!,
                                  style: Theme.of(context).textTheme.labelSmall,
                                ),
                              ],
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        current.note.isEmpty ? 'Chưa có ghi chú.' : current.note,
                        style: Theme.of(context).textTheme.bodyLarge,
                      ),
                      if (current.tags.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          children: current.tags
                              .map(
                                (t) => Text(
                                  '#$t',
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: DuvansiColors.electricBlue,
                                  ),
                                ),
                              )
                              .toList(),
                        ),
                      ],
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: BouncyPress(
                              onTap: () => _openEditNote(current),
                              child: Container(
                                height: 42,
                                decoration: BoxDecoration(
                                  color: isDark
                                      ? DuvansiColors.cardMutedDark
                                      : DuvansiColors.cardMutedLight,
                                  borderRadius: BorderRadius.circular(DuvansiRadii.pill),
                                ),
                                child: const Center(
                                  child: Text(
                                    'Sửa note',
                                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: BouncyPress(
                              onTap: isCover
                                  ? null
                                  : () async {
                                      HapticFeedback.mediumImpact();
                                      await widget.repository.setCoverPhoto(
                                        widget.dayKey,
                                        current.photoId,
                                      );
                                    },
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 240),
                                height: 42,
                                decoration: BoxDecoration(
                                  gradient: isCover ? DuvansiColors.heroGradient() : null,
                                  color: isCover
                                      ? null
                                      : (isDark
                                          ? DuvansiColors.cardMutedDark
                                          : DuvansiColors.cardMutedLight),
                                  borderRadius: BorderRadius.circular(DuvansiRadii.pill),
                                ),
                                child: Center(
                                  child: Text(
                                    isCover ? 'Ảnh bìa' : 'Đặt ảnh bìa',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: isCover ? Colors.white : null,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          BouncyPress(
                            onTap: () async {
                              final deletedId = current.photoId;
                              await widget.repository.softDeletePhoto(deletedId);
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: const Text('Đã xóa mục này'),
                                  action: SnackBarAction(
                                    label: 'Hoàn tác',
                                    textColor: DuvansiColors.litCyan,
                                    onPressed: () =>
                                        widget.repository.restorePhoto(deletedId),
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
                                size: 19,
                                color: DuvansiColors.coral,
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
      },
    );
  }
}

/// Interactive media viewer supporting:
/// - Sharp pinch-to-zoom still photo
/// - Press-and-hold (or tap LIVE badge) playback for Live / Motion Photos
/// - Full inline play/pause/mute/progress controls for recorded Videos
class _MediaStage extends StatefulWidget {
  const _MediaStage({required this.photo, required this.isActive});
  final PhotoItem photo;
  final bool isActive;

  @override
  State<_MediaStage> createState() => _MediaStageState();
}

class _MediaStageState extends State<_MediaStage> {
  bool _playingLive = false;
  bool _videoPlaying = false;
  bool _muted = false;
  int _posMs = 0;
  int _durMs = 0;
  NativeVideoController? _videoCtrl;
  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    _durMs = widget.photo.durationMs;
  }

  @override
  void didUpdateWidget(covariant _MediaStage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.isActive && (_videoPlaying || _playingLive)) {
      _videoCtrl?.pause();
      setState(() {
        _videoPlaying = false;
        _playingLive = false;
      });
    }
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  void _startPolling() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(milliseconds: 220), (_) async {
      if (!mounted || !_videoPlaying || _videoCtrl == null) return;
      final (pos, dur) = await _videoCtrl!.getPosition();
      if (mounted) {
        setState(() {
          _posMs = pos;
          if (dur > 0) _durMs = dur;
        });
      }
    });
  }

  void _toggleVideo() {
    HapticFeedback.selectionClick();
    if (_videoPlaying) {
      _videoCtrl?.pause();
      _pollTimer?.cancel();
      setState(() => _videoPlaying = false);
    } else {
      _videoCtrl?.play();
      setState(() => _videoPlaying = true);
      _startPolling();
    }
  }

  void _setLivePlaying(bool play) {
    if (!widget.photo.isLivePhoto || widget.photo.liveVideoPath == null) return;
    if (play == _playingLive) return;
    if (play) HapticFeedback.mediumImpact();
    setState(() => _playingLive = play);
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.photo;

    if (p.isVideo && p.videoPath != null) {
      final frac = _durMs > 0 ? (_posMs / _durMs).clamp(0.0, 1.0) : 0.0;
      return ClipRRect(
        borderRadius: BorderRadius.circular(30),
        child: Stack(
          fit: StackFit.expand,
          children: [
            NativeVideoPlayer(
              path: p.videoPath!,
              autoplay: false,
              loop: true,
              muted: _muted,
              filterId: p.filterId,
              onReady: (dur) {
                if (mounted && dur > 0) setState(() => _durMs = dur);
              },
              onControllerReady: (ctrl) => _videoCtrl = ctrl,
            ),
            if (!_videoPlaying)
              PhotoArt(photo: p, borderRadius: 30, showMediaBadge: false, useThumb: false),
            GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: _toggleVideo,
              child: Center(
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 220),
                  opacity: _videoPlaying ? 0.0 : 1.0,
                  child: Container(
                    width: 68,
                    height: 68,
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.48),
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white.withValues(alpha: 0.5), width: 1.5),
                    ),
                    child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 38),
                  ),
                ),
              ),
            ),
            Positioned(
              left: 14,
              right: 14,
              bottom: 14,
              child: Row(
                children: [
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: LinearProgressIndicator(
                        value: frac,
                        minHeight: 4,
                        backgroundColor: Colors.white24,
                        valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFFFFCF5C)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    formatDurationMs(_videoPlaying ? _posMs : _durMs),
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: () {
                      setState(() => _muted = !_muted);
                      _videoCtrl?.setMuted(_muted);
                    },
                    child: Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.5),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        _muted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                        color: Colors.white,
                        size: 16,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return GestureDetector(
      onLongPressStart: p.isLivePhoto ? (_) => _setLivePlaying(true) : null,
      onLongPressEnd: p.isLivePhoto ? (_) => _setLivePlaying(false) : null,
      onLongPressCancel: p.isLivePhoto ? () => _setLivePlaying(false) : null,
      child: AnimatedScale(
        scale: _playingLive ? 1.03 : 1.0,
        duration: const Duration(milliseconds: 220),
        curve: DuvansiMotion.springOut,
        child: Hero(
          tag: 'photo_${p.photoId}',
          child: ClipRRect(
            borderRadius: BorderRadius.circular(30),
            child: Stack(
              fit: StackFit.expand,
              children: [
                InteractiveViewer(
                  minScale: 1,
                  maxScale: 4,
                  child: PhotoArt(
                    photo: p,
                    borderRadius: 30,
                    showLensBadge: true,
                    showMediaBadge: false,
                    useThumb: false,
                  ),
                ),
                if (p.isLivePhoto && p.liveVideoPath != null && _playingLive)
                  NativeVideoPlayer(
                    path: p.liveVideoPath!,
                    autoplay: true,
                    loop: true,
                    muted: false,
                    filterId: p.filterId,
                  ),
                if (p.isLivePhoto && p.liveVideoPath != null)
                  Positioned(
                    left: 12,
                    top: 12,
                    child: GestureDetector(
                      onTap: () => _setLivePlaying(!_playingLive),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: _playingLive
                              ? const Color(0xFFFFCF5C)
                              : Colors.black.withValues(alpha: 0.52),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.motion_photos_on_rounded,
                              size: 13,
                              color: _playingLive ? Colors.black : const Color(0xFFFFCF5C),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              _playingLive ? 'ĐANG PHÁT LIVE' : 'GIỮ ĐỂ XEM LIVE',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                color: _playingLive ? Colors.black : Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ExifRow extends StatelessWidget {
  const _ExifRow({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Text(label, style: Theme.of(context).textTheme.bodyMedium),
          const Spacer(),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
        ],
      ),
    );
  }
}
