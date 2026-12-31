import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../models/journal_models.dart';
import '../services/journal_repository.dart';
import '../theme/duvansi_theme.dart';
import '../widgets/motion.dart';
import '../widgets/photo_art.dart';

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
            Text('Thông số ảnh', style: Theme.of(ctx).textTheme.titleLarge),
            const SizedBox(height: 14),
            _ExifRow(label: 'Thiết bị', value: photo.deviceModel),
            _ExifRow(label: 'Ống kính', value: '${photo.lensLabel} · ${photo.focalLengthMm}mm'),
            _ExifRow(label: 'Phơi sáng', value: 'ISO ${photo.iso} · ${photo.shutterSpeed}s'),
            _ExifRow(label: 'Độ phân giải', value: '${photo.width} × ${photo.height} (${photo.aspectRatio})'),
            _ExifRow(label: 'Dung lượng', value: formatBytes(photo.sizeBytes)),
            _ExifRow(label: 'Thời gian', value: timeStr),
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
                              '${safeIndex + 1}/${photos.length} ảnh · ${current.deviceModel}',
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
                            'EXIF',
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // Main swipeable viewer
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
                        child: Hero(
                          tag: 'photo_${p.photoId}',
                          child: InteractiveViewer(
                            minScale: 1,
                            maxScale: 4,
                            child: PhotoArt(
                              photo: p,
                              borderRadius: 30,
                              showLensBadge: true,
                              useThumb: false,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),

                // Thumb strip when multiple photos exist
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
                            child: PhotoArt(photo: p, borderRadius: 11),
                          ),
                        );
                      },
                    ),
                  ),

                // Note & actions card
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
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: (current.syncState == SyncState.synced
                                      ? DuvansiColors.mint
                                      : DuvansiColors.amber)
                                  .withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(DuvansiRadii.pill),
                            ),
                            child: Text(
                              current.syncState.label,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: current.syncState == SyncState.synced
                                    ? DuvansiColors.mint
                                    : DuvansiColors.amber,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 220),
                        child: Text(
                          current.note.isEmpty ? 'Chưa có ghi chú cho tấm này.' : current.note,
                          key: ValueKey('${current.photoId}_${current.note}'),
                          style: Theme.of(context).textTheme.bodyLarge,
                        ),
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
                                  content: const Text('Đã xóa ảnh khỏi nhật ký'),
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
          Text(value, style: Theme.of(context).textTheme.titleMedium),
        ],
      ),
    );
  }
}
