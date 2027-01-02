import 'dart:math' as math;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../models/journal_models.dart';
import '../services/journal_repository.dart';
import '../theme/duvansi_theme.dart';
import '../widgets/motion.dart';
import '../widgets/photo_art.dart';
import '../widgets/video_player_widget.dart';

enum RecapEffect {
  cinematic('cinematic', 'Điện ảnh', Icons.movie_filter_rounded, [Color(0xFF00A8FF), Color(0xFF8445FF)]),
  filmStrip('film_strip', 'Cuộn phim', Icons.theaters_rounded, [Color(0xFFE6A15C), Color(0xFF3E4E56)]),
  polaroid('polaroid', 'Polaroid', Icons.style_rounded, [Color(0xFFFFB8DA), Color(0xFFFFD07B)]),
  cube3d('cube_3d', 'Lật 3D', Icons.view_in_ar_rounded, [Color(0xFF19D39E), Color(0xFF1D8AFF)]),
  irisGlow('iris_glow', 'Loé sáng', Icons.blur_circular_rounded, [Color(0xFFFF5E8A), Color(0xFF8445FF)]),
  beatCut('beat_cut', 'Nhịp nhanh', Icons.bolt_rounded, [Color(0xFFFFB547), Color(0xFFFF5E8A)]);

  const RecapEffect(this.id, this.label, this.icon, this.colors);
  final String id;
  final String label;
  final IconData icon;
  final List<Color> colors;
}

class RecapScreen extends StatefulWidget {
  const RecapScreen({super.key, required this.repository});

  final JournalRepository repository;

  @override
  State<RecapScreen> createState() => _RecapScreenState();
}

class _RecapScreenState extends State<RecapScreen> {
  RecapEffect _effect = RecapEffect.cinematic;
  int _scope = 0; // 0 = Tất cả, 1 = Tháng này, 2 = 7 ngày
  int _speedIdx = 1; // 0 = Nhanh, 1 = Vừa, 2 = Chậm

  List<PhotoItem> _filteredPhotos() {
    final all = widget.repository.activePhotos;
    final now = DateTime.now();
    return switch (_scope) {
      1 => all.where((p) {
          final dt = p.capturedAtUtc.toLocal();
          return dt.year == now.year && dt.month == now.month;
        }).toList(),
      2 => all.where((p) {
          return now.difference(p.capturedAtUtc.toLocal()).inDays < 7;
        }).toList(),
      _ => all,
    };
  }

  int get _durationMs => switch (_speedIdx) {
        0 => 2200,
        2 => 5000,
        _ => 3600,
      };

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.repository,
      builder: (context, _) {
        final photos = _filteredPhotos();
        final allPhotos = widget.repository.activePhotos;
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final vibe = DuvansiVibe.byId(widget.repository.profile.vibeId);
        final moods = widget.repository.moodCounts.entries.toList()
          ..sort((a, b) => b.value.compareTo(a.value));
        final maxMood = moods.isEmpty ? 1 : moods.first.value;

        return SafeArea(
          bottom: false,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 120),
            children: [
              Text('Recap', style: Theme.of(context).textTheme.displaySmall),
              const SizedBox(height: 16),

              // Scope switcher
              SlidingPillSwitch(
                height: 42,
                labels: const ['Tất cả', 'Tháng này', '7 ngày qua'],
                selectedIndex: _scope,
                activeGradient: LinearGradient(colors: [vibe.primary, vibe.secondary]),
                onChanged: (i) => setState(() => _scope = i),
              ),
              const SizedBox(height: 14),

              // Hero Story launch card showing selected effect
              BouncyPress(
                onTap: photos.isEmpty
                    ? null
                    : () => Navigator.push(
                          context,
                          CircularRevealRoute<void>(
                            page: _RecapStoryPlayer(
                              photos: photos,
                              initialEffect: _effect,
                              slideDurationMs: _durationMs,
                              streak: widget.repository.longestStreak,
                              activeDays: widget.repository.activeDaysCount,
                            ),
                          ),
                        ),
                child: ShimmerSweep(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 360),
                    curve: DuvansiMotion.springOut,
                    height: 196,
                    padding: const EdgeInsets.all(22),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: _effect.colors,
                      ),
                      borderRadius: BorderRadius.circular(DuvansiRadii.xl),
                      boxShadow: [
                        BoxShadow(
                          color: _effect.colors.first.withValues(alpha: 0.30),
                          blurRadius: 24,
                          offset: const Offset(0, 12),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.22),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                '${photos.length} khung hình',
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                            const Spacer(),
                            Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.22),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(_effect.icon, color: Colors.white, size: 20),
                            ),
                          ],
                        ),
                        const Spacer(),
                        Text(
                          'Phát ${_effect.label}',
                          style: const TextStyle(
                            fontFamily: 'Unbounded',
                            fontSize: 20,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          photos.isEmpty
                              ? 'Chưa có khoảnh khắc trong khoảng này.'
                              : 'Chạm để trình chiếu với hiệu ứng ${_effect.label.toLowerCase()}',
                          style: TextStyle(
                            fontSize: 13,
                            color: Colors.white.withValues(alpha: 0.90),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // 6 Recap Effects picker
              Text('Hiệu ứng trình chiếu', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 10),
              SizedBox(
                height: 86,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: RecapEffect.values.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 10),
                  itemBuilder: (_, i) {
                    final eff = RecapEffect.values[i];
                    final active = eff == _effect;
                    return BouncyPress(
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() => _effect = eff);
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 240),
                        curve: DuvansiMotion.springOut,
                        width: 92,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          gradient: active
                              ? LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: eff.colors,
                                )
                              : null,
                          color: active
                              ? null
                              : (isDark ? DuvansiColors.cardDark : DuvansiColors.cardLight),
                          borderRadius: BorderRadius.circular(22),
                          border: active
                              ? Border.all(color: Colors.white.withValues(alpha: 0.4), width: 1.2)
                              : null,
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              eff.icon,
                              size: 24,
                              color: active ? Colors.white : eff.colors.first,
                            ),
                            const SizedBox(height: 7),
                            Text(
                              eff.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: active ? Colors.white : null,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 14),

              // Speed selector
              Row(
                children: [
                  Text('Tốc độ', style: Theme.of(context).textTheme.labelSmall),
                  const SizedBox(width: 12),
                  Expanded(
                    child: SlidingPillSwitch(
                      height: 36,
                      labels: const ['Nhanh', 'Vừa', 'Chậm'],
                      selectedIndex: _speedIdx,
                      activeGradient: LinearGradient(colors: _effect.colors),
                      onChanged: (i) => setState(() => _speedIdx = i),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),

              Row(
                children: [
                  Expanded(
                    child: _StatCard(
                      label: 'Tổng mục',
                      value: widget.repository.totalPhotos,
                      accent: vibe.primary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _StatCard(
                      label: 'Ngày đã lưu',
                      value: widget.repository.activeDaysCount,
                      accent: vibe.secondary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _StatCard(
                      label: 'Streak max',
                      value: widget.repository.longestStreak,
                      suffix: 'd',
                      accent: DuvansiColors.mint,
                    ),
                  ),
                ],
              ),

              if (moods.isNotEmpty) ...[
                const SizedBox(height: 16),
                Container(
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
                              Text('${e.value}', style: Theme.of(context).textTheme.labelLarge),
                            ],
                          ),
                        );
                      }),
                    ],
                  ),
                ),
              ],

              if (allPhotos.isNotEmpty) ...[
                const SizedBox(height: 16),
                Container(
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
                        itemCount: allPhotos.take(9).length,
                        itemBuilder: (_, i) => PhotoArt(photo: allPhotos[i], borderRadius: 16),
                      ),
                    ],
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
  const _RecapStoryPlayer({
    required this.photos,
    required this.initialEffect,
    required this.slideDurationMs,
    required this.streak,
    required this.activeDays,
  });

  final List<PhotoItem> photos;
  final RecapEffect initialEffect;
  final int slideDurationMs;
  final int streak;
  final int activeDays;

  @override
  State<_RecapStoryPlayer> createState() => _RecapStoryPlayerState();
}

class _RecapStoryPlayerState extends State<_RecapStoryPlayer>
    with TickerProviderStateMixin {
  int _idx = 0;
  bool _paused = false;
  late RecapEffect _effect = widget.initialEffect;

  late final AnimationController _prog = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: widget.slideDurationMs),
  )..addStatusListener((status) {
      if (status == AnimationStatus.completed && !_paused) _next();
    });

  late final AnimationController _bokeh = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 14),
  )..repeat();

  bool get _isFinale => _idx >= widget.photos.length;

  @override
  void initState() {
    super.initState();
    _prog.forward();
  }

  @override
  void dispose() {
    _prog.dispose();
    _bokeh.dispose();
    super.dispose();
  }

  void _next() {
    HapticFeedback.selectionClick();
    if (_idx < widget.photos.length) {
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
    if (_idx > 0) setState(() => _idx--);
    _prog
      ..reset()
      ..forward();
  }

  void _togglePause() {
    HapticFeedback.lightImpact();
    setState(() => _paused = !_paused);
    if (_paused) {
      _prog.stop();
    } else {
      _prog.forward();
    }
  }

  @override
  Widget build(BuildContext context) {
    final totalSlides = widget.photos.length + 1;
    final photo = _isFinale ? widget.photos.last : widget.photos[_idx];
    final dt = photo.capturedAtUtc.toLocal();

    return Scaffold(
      backgroundColor: Colors.black,
      body: GestureDetector(
        onLongPressStart: (_) {
          if (!_paused) _togglePause();
        },
        onLongPressEnd: (_) {
          if (_paused) _togglePause();
        },
        onTapUp: (d) {
          final w = MediaQuery.sizeOf(context).width;
          if (d.localPosition.dx < w * 0.30) {
            _prev();
          } else {
            _next();
          }
        },
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Animated ambient mood bokeh behind frames
            AnimatedBuilder(
              animation: _bokeh,
              builder: (_, _) => CustomPaint(
                painter: _BokehPainter(
                  t: _bokeh.value * math.pi * 2,
                  colorA: _isFinale ? DuvansiColors.electricBlue : photo.mood.color,
                  colorB: _effect.colors.last,
                ),
              ),
            ),

            // Main Slide Content with selected RecapEffect
            if (_isFinale)
              _buildFinaleSlide()
            else
              AnimatedSwitcher(
                duration: Duration(
                  milliseconds: _effect == RecapEffect.beatCut ? 280 : 620,
                ),
                transitionBuilder: (child, anim) => _buildEffectTransition(child, anim),
                child: KeyedSubtree(
                  key: ValueKey('${photo.photoId}_${_effect.id}'),
                  child: _buildSlideFrame(photo),
                ),
              ),

            // Film strip sprockets overlay when in `Cuộn phim` effect
            if (_effect == RecapEffect.filmStrip && !_isFinale)
              IgnorePointer(
                child: CustomPaint(painter: _FilmSprocketPainter()),
              ),

            // Subtle cinematic warm light leak sweep
            if ((_effect == RecapEffect.filmStrip || _effect == RecapEffect.cinematic) && !_isFinale)
              IgnorePointer(
                child: AnimatedBuilder(
                  animation: _prog,
                  builder: (_, _) {
                    final leak = math.sin(_prog.value * math.pi).clamp(0.0, 1.0);
                    return DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          center: Alignment(0.9 - _prog.value * 0.5, -0.75),
                          radius: 0.9,
                          colors: [
                            const Color(0xFFFFA84B).withValues(alpha: 0.16 * leak),
                            Colors.transparent,
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),

            // Legibility gradient scrim
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.black.withValues(alpha: 0.45),
                        Colors.transparent,
                        Colors.black.withValues(alpha: 0.72),
                      ],
                    ),
                  ),
                ),
              ),
            ),

            // HUD Overlay (progress bars, date, controls, caption, live effect switcher)
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                child: Column(
                  children: [
                    Row(
                      children: List.generate(totalSlides, (i) {
                        return Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 2),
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
                                    minHeight: 3.2,
                                    backgroundColor: Colors.white30,
                                    valueColor: const AlwaysStoppedAnimation<Color>(Colors.white),
                                  ),
                                );
                              },
                            ),
                          ),
                        );
                      }),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        if (!_isFinale)
                          Expanded(
                            child: Text(
                              photo.locationLabel != null
                                  ? '${dt.day}/${dt.month}/${dt.year} · ${photo.locationLabel}'
                                  : '${dt.day}/${dt.month}/${dt.year}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: Colors.white,
                              ),
                            ),
                          )
                        else
                          const Spacer(),
                        BouncyPress(
                          onTap: _togglePause,
                          child: Container(
                            width: 36,
                            height: 36,
                            margin: const EdgeInsets.only(right: 8),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.2),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              _paused ? Icons.play_arrow_rounded : Icons.pause_rounded,
                              color: Colors.white,
                              size: 18,
                            ),
                          ),
                        ),
                        BouncyPress(
                          onTap: () => Navigator.pop(context),
                          child: Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.2),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.close_rounded, color: Colors.white, size: 18),
                          ),
                        ),
                      ],
                    ),
                    const Spacer(),
                    if (!_isFinale) ...[
                      Align(
                        alignment: Alignment.bottomLeft,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: photo.mood.color,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    photo.mood.label,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                                if (photo.filterId != 'original') ...[
                                  const SizedBox(width: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: Colors.black.withValues(alpha: 0.45),
                                      borderRadius: BorderRadius.circular(999),
                                      border: Border.all(
                                        color: const Color(0xFFFFCF5C).withValues(alpha: 0.6),
                                      ),
                                    ),
                                    child: Text(
                                      CameraFilterPreset.byId(photo.filterId).label,
                                      style: const TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w700,
                                        color: Color(0xFFFFCF5C),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              photo.note.isEmpty ? 'Khoảnh khắc ${photo.dayKey}' : photo.note,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontFamily: 'BeVietnamPro',
                                fontSize: 17,
                                fontWeight: FontWeight.w600,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                    ],

                    // Live effect switcher pills right inside the player!
                    SizedBox(
                      height: 36,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: RecapEffect.values.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 7),
                        itemBuilder: (_, i) {
                          final eff = RecapEffect.values[i];
                          final active = eff == _effect;
                          return BouncyPress(
                            onTap: () {
                              HapticFeedback.selectionClick();
                              setState(() => _effect = eff);
                              _prog
                                ..reset()
                                ..forward();
                            },
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 220),
                              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                              decoration: BoxDecoration(
                                color: active
                                    ? Colors.white
                                    : Colors.white.withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    eff.icon,
                                    size: 14,
                                    color: active ? Colors.black : Colors.white,
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    eff.label,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: active ? Colors.black : Colors.white,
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
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSlideFrame(PhotoItem photo) {
    final media = (photo.isVideo && photo.videoPath != null)
        ? NativeVideoPlayer(
            path: photo.videoPath!,
            autoplay: true,
            loop: true,
            muted: false,
            filterId: photo.filterId,
          )
        : (photo.isLivePhoto && photo.liveVideoPath != null)
            ? NativeVideoPlayer(
                path: photo.liveVideoPath!,
                autoplay: true,
                loop: true,
                muted: true,
                filterId: photo.filterId,
              )
            : PhotoArt(photo: photo, borderRadius: 0, showMediaBadge: false, useThumb: false);

    if (_effect == RecapEffect.polaroid) {
      final dt = photo.capturedAtUtc.toLocal();
      final tilt = (_idx.isEven ? -0.045 : 0.045);
      return Center(
        child: AnimatedBuilder(
          animation: _prog,
          builder: (_, child) => Transform.rotate(
            angle: tilt + (0.02 * math.sin(_prog.value * math.pi)),
            child: Transform.scale(
              scale: 0.94 + 0.06 * Curves.easeOutBack.transform(_prog.value.clamp(0.0, 1.0)),
              child: child,
            ),
          ),
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 26),
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 52),
            decoration: BoxDecoration(
              color: const Color(0xFFFAF9F5),
              borderRadius: BorderRadius.circular(18),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.48),
                  blurRadius: 34,
                  offset: const Offset(0, 18),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AspectRatio(
                  aspectRatio: 3 / 4,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: media,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  '${dt.day.toString().padLeft(2, '0')}.${dt.month.toString().padLeft(2, '0')}.${dt.year}',
                  style: const TextStyle(
                    fontFamily: 'Unbounded',
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: Color(0xFF2B2F3B),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return AnimatedBuilder(
      animation: _prog,
      builder: (_, child) {
        final t = _prog.value;
        final scale = switch (_effect) {
          RecapEffect.beatCut => 1.0 + 0.14 * (1 - Curves.easeOutBack.transform(t.clamp(0.0, 1.0))),
          RecapEffect.filmStrip => 1.04 + t * 0.04,
          _ => 1.0 + t * 0.09,
        };
        final panX = _effect == RecapEffect.cinematic
            ? (_idx.isEven ? -18.0 : 18.0) * (t - 0.5)
            : 0.0;
        final panY = _effect == RecapEffect.filmStrip ? -26.0 * (t - 0.5) : 0.0;
        return Transform.translate(
          offset: Offset(panX, panY),
          child: Transform.scale(scale: scale, child: child),
        );
      },
      child: media,
    );
  }

  Widget _buildEffectTransition(Widget child, Animation<double> anim) {
    final curved = CurvedAnimation(parent: anim, curve: DuvansiMotion.springOut);
    return switch (_effect) {
      RecapEffect.cube3d => AnimatedBuilder(
          animation: curved,
          builder: (_, c) {
            final angle = (1.0 - curved.value) * (math.pi * 0.35);
            return Transform(
              alignment: Alignment.center,
              transform: Matrix4.identity()
                ..setEntry(3, 2, 0.0014)
                ..rotateY(angle),
              child: Opacity(opacity: curved.value.clamp(0.0, 1.0), child: c),
            );
          },
          child: child,
        ),
      RecapEffect.irisGlow => AnimatedBuilder(
          animation: curved,
          builder: (_, c) => ClipPath(
            clipper: _IrisClipper(progress: curved.value),
            child: c,
          ),
          child: child,
        ),
      RecapEffect.filmStrip => SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.35),
            end: Offset.zero,
          ).animate(curved),
          child: FadeTransition(opacity: curved, child: child),
        ),
      RecapEffect.beatCut => ScaleTransition(
          scale: Tween<double>(begin: 1.18, end: 1.0).animate(curved),
          child: FadeTransition(opacity: curved, child: child),
        ),
      RecapEffect.polaroid => SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0.28, -0.08),
            end: Offset.zero,
          ).animate(curved),
          child: FadeTransition(opacity: curved, child: child),
        ),
      RecapEffect.cinematic => FadeTransition(opacity: curved, child: child),
    };
  }

  Widget _buildFinaleSlide() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(colors: _effect.colors),
                boxShadow: [
                  BoxShadow(
                    color: _effect.colors.first.withValues(alpha: 0.45),
                    blurRadius: 28,
                  ),
                ],
              ),
              child: const Icon(Icons.auto_awesome_rounded, color: Colors.white, size: 32),
            ),
            const SizedBox(height: 22),
            const Text(
              'Hành trình Rì Cáp',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Unbounded',
                fontSize: 22,
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 18),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _FinaleStat(value: '${widget.photos.length}', label: 'khoảnh khắc'),
                const SizedBox(width: 24),
                _FinaleStat(value: '${widget.activeDays}', label: 'ngày'),
                const SizedBox(width: 24),
                _FinaleStat(value: '${widget.streak}d', label: 'streak max'),
              ],
            ),
            const SizedBox(height: 28),
            BouncyPress(
              onTap: () {
                setState(() => _idx = 0);
                _prog
                  ..reset()
                  ..forward();
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 13),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: const Text(
                  'Xem lại từ đầu',
                  style: TextStyle(
                    color: Colors.black,
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FinaleStat extends StatelessWidget {
  const _FinaleStat({required this.value, required this.label});
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          value,
          style: const TextStyle(
            fontFamily: 'Unbounded',
            fontSize: 24,
            fontWeight: FontWeight.w700,
            color: Color(0xFFFFCF5C),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            color: Colors.white.withValues(alpha: 0.78),
          ),
        ),
      ],
    );
  }
}

class _IrisClipper extends CustomClipper<Path> {
  _IrisClipper({required this.progress});
  final double progress;

  @override
  Path getClip(Size size) {
    final center = Offset(size.width * 0.5, size.height * 0.5);
    final maxR = math.sqrt(size.width * size.width + size.height * size.height) * 0.6;
    return Path()..addOval(Rect.fromCircle(center: center, radius: maxR * progress));
  }

  @override
  bool shouldReclip(_IrisClipper old) => old.progress != progress;
}

class _FilmSprocketPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final barPaint = Paint()..color = Colors.black.withValues(alpha: 0.72);
    final holePaint = Paint()..color = Colors.white.withValues(alpha: 0.14);
    const barW = 18.0;
    canvas.drawRect(Rect.fromLTWH(0, 0, barW, size.height), barPaint);
    canvas.drawRect(Rect.fromLTWH(size.width - barW, 0, barW, size.height), barPaint);
    for (double y = 18; y < size.height; y += 34) {
      final rrL = RRect.fromRectAndRadius(Rect.fromLTWH(4, y, 10, 18), const Radius.circular(3));
      final rrR = RRect.fromRectAndRadius(
        Rect.fromLTWH(size.width - 14, y, 10, 18),
        const Radius.circular(3),
      );
      canvas.drawRRect(rrL, holePaint);
      canvas.drawRRect(rrR, holePaint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _BokehPainter extends CustomPainter {
  _BokehPainter({required this.t, required this.colorA, required this.colorB});
  final double t;
  final Color colorA;
  final Color colorB;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFF070812));
    final c1 = Offset(
      size.width * (0.25 + 0.18 * math.sin(t)),
      size.height * (0.25 + 0.15 * math.cos(t * 0.7)),
    );
    final c2 = Offset(
      size.width * (0.78 + 0.14 * math.cos(t * 0.9)),
      size.height * (0.72 + 0.12 * math.sin(t * 1.1)),
    );
    canvas.drawCircle(
      c1,
      size.width * 0.6,
      Paint()
        ..shader = RadialGradient(
          colors: [colorA.withValues(alpha: 0.30), Colors.transparent],
        ).createShader(Rect.fromCircle(center: c1, radius: size.width * 0.6)),
    );
    canvas.drawCircle(
      c2,
      size.width * 0.55,
      Paint()
        ..shader = RadialGradient(
          colors: [colorB.withValues(alpha: 0.25), Colors.transparent],
        ).createShader(Rect.fromCircle(center: c2, radius: size.width * 0.55)),
    );
  }

  @override
  bool shouldRepaint(_BokehPainter old) =>
      old.t != t || old.colorA != colorA || old.colorB != colorB;
}
