import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../models/journal_models.dart';
import '../services/journal_repository.dart';
import '../theme/duvansi_theme.dart';
import '../widgets/motion.dart';
import '../widgets/photo_art.dart';

class RecapScreen extends StatelessWidget {
  const RecapScreen({super.key, required this.repository});

  final JournalRepository repository;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: repository,
      builder: (context, _) {
        final photos = repository.activePhotos;
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final vibe = DuvansiVibe.byId(repository.profile?.vibeId ?? 'ocean');
        final moods = repository.moodCounts.entries.toList()
          ..sort((a, b) => b.value.compareTo(a.value));
        final devices = repository.deviceCounts.entries.toList()
          ..sort((a, b) => b.value.compareTo(a.value));
        final maxMood = moods.isEmpty ? 1 : moods.first.value;

        return SafeArea(
          bottom: false,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 120),
            children: [
              StaggeredEntrance(
                index: 0,
                child: Text(
                  'Recap',
                  style: Theme.of(context).textTheme.displaySmall,
                ),
              ),
              const SizedBox(height: 6),
              StaggeredEntrance(
                index: 1,
                child: Text(
                  'Tất cả khoảnh khắc gom lại trong một chuyển động mượt mà.',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
              const SizedBox(height: 20),

              // Story Slideshow launch card
              StaggeredEntrance(
                index: 2,
                child: BouncyPress(
                  onTap: photos.isEmpty
                      ? null
                      : () => Navigator.push(
                            context,
                            CircularRevealRoute<void>(
                              page: _RecapStoryPlayer(photos: photos),
                            ),
                          ),
                  child: ShimmerSweep(
                    child: Container(
                      height: 196,
                      padding: const EdgeInsets.all(22),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [vibe.primary, vibe.secondary],
                        ),
                        borderRadius: BorderRadius.circular(DuvansiRadii.xl),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              '${photos.length} khung hình',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                          ),
                          const Spacer(),
                          const Text(
                            'Phát Story Recap',
                            style: TextStyle(
                              fontFamily: 'Unbounded',
                              fontSize: 20,
                              fontWeight: FontWeight.w600,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            photos.isEmpty
                                ? 'Chụp ảnh đầu tiên để tạo thước phim.'
                                : 'Chạm để xem slideshow tự động mượt mà',
                            style: TextStyle(
                              fontSize: 13.5,
                              color: Colors.white.withValues(alpha: 0.88),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Stats Grid
              StaggeredEntrance(
                index: 3,
                child: Row(
                  children: [
                    Expanded(
                      child: _StatCard(
                        label: 'Tổng ảnh',
                        value: repository.totalPhotos,
                        accent: vibe.primary,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _StatCard(
                        label: 'Ngày đã lưu',
                        value: repository.activeDaysCount,
                        accent: vibe.secondary,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _StatCard(
                        label: 'Streak max',
                        value: repository.longestStreak,
                        suffix: 'd',
                        accent: DuvansiColors.mint,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Mood bars
              if (moods.isNotEmpty)
                StaggeredEntrance(
                  index: 4,
                  child: Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: isDark ? DuvansiColors.cardDark : DuvansiColors.cardLight,
                      borderRadius: BorderRadius.circular(DuvansiRadii.lg),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Sắc thái cảm xúc', style: Theme.of(context).textTheme.titleMedium),
                        const SizedBox(height: 14),
                        ...moods.map((e) {
                          final ratio = (e.value / maxMood).clamp(0.08, 1.0);
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Row(
                              children: [
                                SizedBox(
                                  width: 82,
                                  child: Text(
                                    e.key.label,
                                    style: Theme.of(context).textTheme.bodyMedium,
                                  ),
                                ),
                                Expanded(
                                  child: LayoutBuilder(
                                    builder: (context, c) => Stack(
                                      children: [
                                        Container(
                                          height: 12,
                                          decoration: BoxDecoration(
                                            color: e.key.color.withValues(alpha: 0.14),
                                            borderRadius: BorderRadius.circular(99),
                                          ),
                                        ),
                                        TweenAnimationBuilder<double>(
                                          tween: Tween(begin: 0, end: ratio),
                                          duration: const Duration(milliseconds: 900),
                                          curve: DuvansiMotion.springOut,
                                          builder: (_, v, _) => Container(
                                            height: 12,
                                            width: c.maxWidth * v,
                                            decoration: BoxDecoration(
                                              color: e.key.color,
                                              borderRadius: BorderRadius.circular(99),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Text(
                                  '${e.value}',
                                  style: Theme.of(context).textTheme.labelLarge,
                                ),
                              ],
                            ),
                          );
                        }),
                      ],
                    ),
                  ),
                ),

              if (devices.isNotEmpty) ...[
                const SizedBox(height: 16),
                StaggeredEntrance(
                  index: 5,
                  child: Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: isDark ? DuvansiColors.cardDark : DuvansiColors.cardLight,
                      borderRadius: BorderRadius.circular(DuvansiRadii.lg),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Thiết bị đã chụp', style: Theme.of(context).textTheme.titleMedium),
                        const SizedBox(height: 12),
                        ...devices.map(
                          (e) => Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: Row(
                              children: [
                                Container(
                                  width: 10,
                                  height: 10,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: e.key.toLowerCase().contains('x200')
                                        ? DuvansiColors.electricBlue
                                        : DuvansiColors.violet,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(e.key, style: Theme.of(context).textTheme.bodyLarge),
                                ),
                                Text(
                                  '${e.value} ảnh',
                                  style: Theme.of(context).textTheme.bodyMedium,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],

              if (photos.isNotEmpty) ...[
                const SizedBox(height: 16),
                StaggeredEntrance(
                  index: 6,
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: isDark ? DuvansiColors.cardDark : DuvansiColors.cardLight,
                      borderRadius: BorderRadius.circular(DuvansiRadii.lg),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(left: 4, bottom: 12),
                          child: Text(
                            'Lưới ký ức',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                        GridView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 3,
                            crossAxisSpacing: 8,
                            mainAxisSpacing: 8,
                          ),
                          itemCount: photos.take(9).length,
                          itemBuilder: (_, i) => PhotoArt(
                            photo: photos[i],
                            borderRadius: 16,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.label,
    required this.value,
    required this.accent,
    this.suffix = '',
  });

  final String label;
  final int value;
  final Color accent;
  final String suffix;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
      decoration: BoxDecoration(
        color: isDark ? DuvansiColors.cardDark : DuvansiColors.cardLight,
        borderRadius: BorderRadius.circular(DuvansiRadii.lg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CountUpNumber(
            value: value,
            suffix: suffix,
            style: TextStyle(
              fontFamily: 'Unbounded',
              fontSize: 22,
              fontWeight: FontWeight.w600,
              color: accent,
            ),
          ),
          const SizedBox(height: 6),
          Text(label, style: Theme.of(context).textTheme.labelSmall),
        ],
      ),
    );
  }
}

class _RecapStoryPlayer extends StatefulWidget {
  const _RecapStoryPlayer({required this.photos});
  final List<PhotoItem> photos;

  @override
  State<_RecapStoryPlayer> createState() => _RecapStoryPlayerState();
}

class _RecapStoryPlayerState extends State<_RecapStoryPlayer>
    with SingleTickerProviderStateMixin {
  int _idx = 0;
  late final AnimationController _prog = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3600),
  )..addStatusListener((status) {
      if (status == AnimationStatus.completed) _next();
    });

  @override
  void initState() {
    super.initState();
    _prog.forward();
  }

  @override
  void dispose() {
    _prog.dispose();
    super.dispose();
  }

  void _next() {
    HapticFeedback.selectionClick();
    if (_idx < widget.photos.length - 1) {
      setState(() => _idx++);
      _prog
        ..reset()
        ..forward();
    } else {
      Navigator.pop(context);
    }
  }

  void _prev() {
    HapticFeedback.selectionClick();
    if (_idx > 0) {
      setState(() => _idx--);
    }
    _prog
      ..reset()
      ..forward();
  }

  @override
  Widget build(BuildContext context) {
    final photo = widget.photos[_idx];
    final dt = photo.capturedAtUtc.toLocal();
    return Scaffold(
      backgroundColor: Colors.black,
      body: GestureDetector(
        onTapUp: (d) {
          final w = MediaQuery.sizeOf(context).width;
          if (d.localPosition.dx < w * 0.35) {
            _prev();
          } else {
            _next();
          }
        },
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Ken Burns smooth zoom + crossfade
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 520),
              child: AnimatedBuilder(
                key: ValueKey(photo.photoId),
                animation: _prog,
                builder: (context, child) => Transform.scale(
                  scale: 1.0 + _prog.value * 0.08,
                  child: child,
                ),
                child: PhotoArt(
                  photo: photo,
                  borderRadius: 0,
                  useThumb: false,
                ),
              ),
            ),
            // Soft bottom scrim
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.black.withValues(alpha: 0.38),
                      Colors.transparent,
                      Colors.black.withValues(alpha: 0.62),
                    ],
                  ),
                ),
              ),
            ),
            // Top progress bars
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Column(
                  children: [
                    Row(
                      children: List.generate(widget.photos.length, (i) {
                        return Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 2.5),
                            child: AnimatedBuilder(
                              animation: _prog,
                              builder: (_, _) {
                                final fill = i < _idx
                                    ? 1.0
                                    : (i == _idx ? _prog.value : 0.0);
                                return ClipRRect(
                                  borderRadius: BorderRadius.circular(99),
                                  child: LinearProgressIndicator(
                                    value: fill,
                                    minHeight: 3.5,
                                    backgroundColor: Colors.white30,
                                    valueColor: const AlwaysStoppedAnimation<Color>(
                                      Colors.white,
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        );
                      }),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Text(
                          '${dt.day}/${dt.month}/${dt.year} · ${photo.deviceModel}',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                        const Spacer(),
                        BouncyPress(
                          onTap: () => Navigator.pop(context),
                          child: Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.2),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.close_rounded,
                              color: Colors.white,
                              size: 18,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const Spacer(),
                    Align(
                      alignment: Alignment.bottomLeft,
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 32),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 11,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: photo.mood.color,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                photo.mood.label,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              photo.note.isEmpty ? 'Khoảnh khắc ${photo.dayKey}' : photo.note,
                              style: const TextStyle(
                                fontFamily: 'BeVietnamPro',
                                fontSize: 18,
                                fontWeight: FontWeight.w600,
                                color: Colors.white,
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
          ],
        ),
      ),
    );
  }
}
