import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../models/journal_models.dart';
import '../services/journal_repository.dart';
import '../theme/duvansi_theme.dart';
import '../widgets/motion.dart';
import '../widgets/photo_art.dart';
import 'camera_screen.dart';
import 'day_detail_screen.dart';
import 'recap_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({
    super.key,
    required this.repository,
    required this.onReplayIntro,
  });

  final JournalRepository repository;
  final VoidCallback onReplayIntro;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;

  void _openCamera() {
    HapticFeedback.mediumImpact();
    Navigator.push(
      context,
      CircularRevealRoute<bool>(
        centerAlignment: const Alignment(0, 0.85),
        page: CameraScreen(repository: widget.repository),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return ListenableBuilder(
      listenable: widget.repository,
      builder: (context, _) {
        final vibe = DuvansiVibe.byId(widget.repository.profile?.vibeId ?? 'ocean');
        return Scaffold(
          body: Stack(
            children: [
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 340),
                switchInCurve: DuvansiMotion.springOut,
                switchOutCurve: Curves.easeIn,
                transitionBuilder: (child, anim) => FadeTransition(
                  opacity: anim,
                  child: SlideTransition(
                    position: Tween<Offset>(
                      begin: const Offset(0, 0.03),
                      end: Offset.zero,
                    ).animate(anim),
                    child: child,
                  ),
                ),
                child: switch (_tab) {
                  0 => _HomeTab(
                      key: const ValueKey('tab_home'),
                      repository: widget.repository,
                      vibe: vibe,
                      onOpenCamera: _openCamera,
                      onReplayIntro: widget.onReplayIntro,
                      onGoCalendar: () => setState(() => _tab = 1),
                      onGoRecap: () => setState(() => _tab = 2),
                    ),
                  1 => _CalendarTab(
                      key: const ValueKey('tab_cal'),
                      repository: widget.repository,
                      vibe: vibe,
                    ),
                  2 => RecapScreen(
                      key: const ValueKey('tab_recap'),
                      repository: widget.repository,
                    ),
                  _ => _ProfileTab(
                      key: const ValueKey('tab_profile'),
                      repository: widget.repository,
                      vibe: vibe,
                      onReplayIntro: widget.onReplayIntro,
                    ),
                },
              ),

              // Floating super-rounded pill bottom navigation bar
              Positioned(
                left: 18,
                right: 18,
                bottom: MediaQuery.paddingOf(context).bottom + 14,
                child: Container(
                  height: 68,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: (isDark ? DuvansiColors.cardDark : DuvansiColors.cardLight)
                        .withValues(alpha: 0.96),
                    borderRadius: BorderRadius.circular(DuvansiRadii.pill),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: isDark ? 0.4 : 0.1),
                        blurRadius: 28,
                        offset: const Offset(0, 12),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _NavPillItem(
                        icon: Icons.home_rounded,
                        label: 'Hôm nay',
                        active: _tab == 0,
                        vibe: vibe,
                        onTap: () => setState(() => _tab = 0),
                      ),
                      _NavPillItem(
                        icon: Icons.calendar_month_rounded,
                        label: 'Lịch',
                        active: _tab == 1,
                        vibe: vibe,
                        onTap: () => setState(() => _tab = 1),
                      ),
                      // Center signature capture button
                      BouncyPress(
                        scaleDown: 0.88,
                        onTap: _openCamera,
                        child: Container(
                          width: 50,
                          height: 50,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [vibe.primary, vibe.secondary],
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: vibe.primary.withValues(alpha: 0.42),
                                blurRadius: 16,
                                offset: const Offset(0, 6),
                              ),
                            ],
                          ),
                          child: const Icon(
                            Icons.camera_alt_rounded,
                            color: Colors.white,
                            size: 22,
                          ),
                        ),
                      ),
                      _NavPillItem(
                        icon: Icons.auto_awesome_rounded,
                        label: 'Recap',
                        active: _tab == 2,
                        vibe: vibe,
                        onTap: () => setState(() => _tab = 2),
                      ),
                      _NavPillItem(
                        icon: Icons.person_rounded,
                        label: 'Tôi',
                        active: _tab == 3,
                        vibe: vibe,
                        onTap: () => setState(() => _tab = 3),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _NavPillItem extends StatelessWidget {
  const _NavPillItem({
    required this.icon,
    required this.label,
    required this.active,
    required this.vibe,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool active;
  final DuvansiVibe vibe;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return BouncyPress(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 280),
        curve: DuvansiMotion.springOut,
        padding: EdgeInsets.symmetric(horizontal: active ? 13 : 10, vertical: 8),
        decoration: BoxDecoration(
          color: active
              ? vibe.primary.withValues(alpha: isDark ? 0.24 : 0.14)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(DuvansiRadii.pill),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 21,
              color: active
                  ? vibe.primary
                  : (isDark ? Colors.white54 : DuvansiColors.textMutedLight),
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 260),
              curve: DuvansiMotion.springOut,
              child: active
                  ? Padding(
                      padding: const EdgeInsets.only(left: 5),
                      child: Text(
                        label,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: vibe.primary,
                        ),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      ),
    );
  }
}

class _HomeTab extends StatelessWidget {
  const _HomeTab({
    super.key,
    required this.repository,
    required this.vibe,
    required this.onOpenCamera,
    required this.onReplayIntro,
    required this.onGoCalendar,
    required this.onGoRecap,
  });

  final JournalRepository repository;
  final DuvansiVibe vibe;
  final VoidCallback onOpenCamera;
  final VoidCallback onReplayIntro;
  final VoidCallback onGoCalendar;
  final VoidCallback onGoRecap;

  @override
  Widget build(BuildContext context) {
    final profile = repository.profile;
    final name = profile?.displayName ?? 'bạn';
    final handle = profile?.handle ?? 'duvansi';
    final recent = repository.activePhotos;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final todayDone = repository.hasCapturedToday;

    return ListView(
      padding: const EdgeInsets.only(bottom: 120),
      children: [
        // Curved animated header matching intro HTML
        AnimatedGlowHeader(
          primary: vibe.primary,
          secondary: vibe.secondary,
          bottomRadius: 34,
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(22, 16, 22, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      BouncyPress(
                        onTap: onReplayIntro,
                        child: const DuvansiWordmark(fontSize: 20),
                      ),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(DuvansiRadii.pill),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              decoration: const BoxDecoration(
                                shape: BoxShape.circle,
                                color: DuvansiColors.litCyan,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              '${repository.currentStreak} ngày',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: Image.asset(
                          'assets/images/duvansi_logo.png',
                          width: 36,
                          height: 36,
                          fit: BoxFit.cover,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Text(
                    'Chào $name',
                    style: const TextStyle(
                      fontFamily: 'Unbounded',
                      fontSize: 24,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '@$handle · ${repository.deviceProfile.displayName}',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: Colors.white.withValues(alpha: 0.8),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),

        // Hero capture card
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
          child: StaggeredEntrance(
            index: 0,
            child: BouncyPress(
              onTap: onOpenCamera,
              child: ShimmerSweep(
                child: Container(
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [vibe.primary, vibe.secondary],
                    ),
                    borderRadius: BorderRadius.circular(DuvansiRadii.xl),
                    boxShadow: [
                      BoxShadow(
                        color: vibe.primary.withValues(alpha: 0.28),
                        blurRadius: 24,
                        offset: const Offset(0, 12),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.22),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                todayDone
                                    ? '${repository.todayPhotoCount} ảnh hôm nay'
                                    : 'Chưa chụp hôm nay',
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              todayDone ? 'Chụp thêm khoảnh khắc' : 'Lưu 1 tấm ngay thôi',
                              style: const TextStyle(
                                fontFamily: 'Unbounded',
                                fontSize: 18,
                                fontWeight: FontWeight.w600,
                                color: Colors.white,
                                height: 1.25,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Không lưu lẫn thư viện · Không chụp bù',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: Colors.white.withValues(alpha: 0.85),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Container(
                        width: 62,
                        height: 62,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(22),
                        ),
                        child: Icon(
                          Icons.camera_alt_rounded,
                          color: vibe.primary,
                          size: 28,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),

        // Quick twin action tiles
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
          child: StaggeredEntrance(
            index: 1,
            child: Row(
              children: [
                Expanded(
                  child: BouncyPress(
                    onTap: onGoCalendar,
                    child: Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        color: isDark ? DuvansiColors.cardDark : DuvansiColors.cardLight,
                        borderRadius: BorderRadius.circular(DuvansiRadii.lg),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          CountUpNumber(
                            value: repository.activeDaysCount,
                            style: TextStyle(
                              fontFamily: 'Unbounded',
                              fontSize: 22,
                              fontWeight: FontWeight.w600,
                              color: vibe.primary,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text('Ngày trên lịch', style: Theme.of(context).textTheme.bodyMedium),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: BouncyPress(
                    onTap: onGoRecap,
                    child: Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        color: isDark ? DuvansiColors.cardDark : DuvansiColors.cardLight,
                        borderRadius: BorderRadius.circular(DuvansiRadii.lg),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          CountUpNumber(
                            value: repository.totalPhotos,
                            style: TextStyle(
                              fontFamily: 'Unbounded',
                              fontSize: 22,
                              fontWeight: FontWeight.w600,
                              color: vibe.secondary,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text('Khoảnh khắc', style: Theme.of(context).textTheme.bodyMedium),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),

        // Recent moments list
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 10),
          child: Row(
            children: [
              Text('Gần đây', style: Theme.of(context).textTheme.titleLarge),
              const Spacer(),
              Text(
                repository.pendingSyncCount == 0
                    ? 'Drive đã đồng bộ'
                    : '${repository.pendingSyncCount} chờ sync',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: repository.pendingSyncCount == 0
                      ? DuvansiColors.mint
                      : DuvansiColors.amber,
                ),
              ),
            ],
          ),
        ),

        if (recent.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            child: Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: isDark ? DuvansiColors.cardDark : DuvansiColors.cardLight,
                borderRadius: BorderRadius.circular(DuvansiRadii.lg),
              ),
              child: Text(
                'Chưa có ảnh nào. Chụp tấm đầu tiên hôm nay nhé.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
          )
        else
          ...List.generate(recent.take(6).length, (i) {
            final p = recent[i];
            final dt = p.capturedAtUtc.toLocal();
            return Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: StaggeredEntrance(
                index: i + 2,
                child: BouncyPress(
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => DayDetailScreen(
                        repository: repository,
                        dayKey: p.dayKey,
                        initialPhotoId: p.photoId,
                      ),
                    ),
                  ),
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isDark ? DuvansiColors.cardDark : DuvansiColors.cardLight,
                      borderRadius: BorderRadius.circular(DuvansiRadii.lg),
                    ),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 78,
                          height: 78,
                          child: Hero(
                            tag: 'photo_${p.photoId}',
                            child: PhotoArt(photo: p, borderRadius: 18),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text(
                                    '${dt.day}/${dt.month}',
                                    style: Theme.of(context).textTheme.labelSmall,
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    width: 7,
                                    height: 7,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: p.mood.color,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    p.mood.label,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: p.mood.color,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 5),
                              Text(
                                p.note.isEmpty ? 'Khoảnh khắc ${p.lensLabel}' : p.note,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.bodyLarge,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${p.deviceModel} · ${p.focalLengthMm}mm',
                                style: Theme.of(context).textTheme.labelSmall,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }),
      ],
    );
  }
}

class _CalendarTab extends StatefulWidget {
  const _CalendarTab({
    super.key,
    required this.repository,
    required this.vibe,
  });

  final JournalRepository repository;
  final DuvansiVibe vibe;

  @override
  State<_CalendarTab> createState() => _CalendarTabState();
}

class _CalendarTabState extends State<_CalendarTab> {
  int _viewMode = 0; // 0 calendar, 1 timeline
  late DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);

  void _shiftMonth(int delta) {
    HapticFeedback.selectionClick();
    setState(() => _month = DateTime(_month.year, _month.month + delta));
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final daysInMonth = DateTime(_month.year, _month.month + 1, 0).day;
    final firstWeekday = DateTime(_month.year, _month.month, 1).weekday; // 1 Mon..7 Sun
    final leadingEmpty = firstWeekday - 1;
    final timeline = widget.repository.activePhotos;

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 120),
        children: [
          Row(
            children: [
              Text('Lịch', style: Theme.of(context).textTheme.displaySmall),
              const Spacer(),
              BouncyPress(
                onTap: () => _shiftMonth(-1),
                child: _RoundIconBtn(icon: Icons.chevron_left_rounded, isDark: isDark),
              ),
              const SizedBox(width: 8),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                child: Text(
                  'T${_month.month}/${_month.year}',
                  key: ValueKey('${_month.year}_${_month.month}'),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              const SizedBox(width: 8),
              BouncyPress(
                onTap: () => _shiftMonth(1),
                child: _RoundIconBtn(icon: Icons.chevron_right_rounded, isDark: isDark),
              ),
            ],
          ),
          const SizedBox(height: 16),
          SlidingPillSwitch(
            labels: const ['Lịch tháng', 'Dòng thời gian'],
            selectedIndex: _viewMode,
            activeGradient: LinearGradient(
              colors: [widget.vibe.primary, widget.vibe.secondary],
            ),
            onChanged: (i) => setState(() => _viewMode = i),
          ),
          const SizedBox(height: 18),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 300),
            child: _viewMode == 0
                ? Container(
                    key: ValueKey('grid_${_month.year}_${_month.month}'),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: isDark ? DuvansiColors.cardDark : DuvansiColors.cardLight,
                      borderRadius: BorderRadius.circular(DuvansiRadii.xl),
                    ),
                    child: Column(
                      children: [
                        Row(
                          children: ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN']
                              .map(
                                (w) => Expanded(
                                  child: Center(
                                    child: Text(
                                      w,
                                      style: Theme.of(context).textTheme.labelSmall,
                                    ),
                                  ),
                                ),
                              )
                              .toList(),
                        ),
                        const SizedBox(height: 12),
                        GridView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 7,
                            mainAxisSpacing: 8,
                            crossAxisSpacing: 6,
                            childAspectRatio: 0.82,
                          ),
                          itemCount: leadingEmpty + daysInMonth,
                          itemBuilder: (_, idx) {
                            if (idx < leadingEmpty) return const SizedBox.shrink();
                            final day = idx - leadingEmpty + 1;
                            final dt = DateTime(_month.year, _month.month, day);
                            final dk = formatDayKey(dt);
                            final dayPhotos = widget.repository.photosForDay(dk);
                            final cover = widget.repository.coverForDay(dk);
                            final isToday = dk == widget.repository.todayKey;

                            return BouncyPress(
                              onTap: cover == null
                                  ? null
                                  : () => Navigator.push(
                                        context,
                                        MaterialPageRoute<void>(
                                          builder: (_) => DayDetailScreen(
                                            repository: widget.repository,
                                            dayKey: dk,
                                          ),
                                        ),
                                      ),
                              child: Container(
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(14),
                                  color: cover == null
                                      ? (isDark
                                          ? DuvansiColors.cardMutedDark
                                          : DuvansiColors.cardMutedLight)
                                      : null,
                                  border: isToday
                                      ? Border.all(color: widget.vibe.primary, width: 2)
                                      : null,
                                ),
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    if (cover != null)
                                      Hero(
                                        tag: 'photo_${cover.photoId}',
                                        child: PhotoArt(photo: cover, borderRadius: 12),
                                      ),
                                    Center(
                                      child: Text(
                                        '$day',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: cover != null
                                              ? Colors.white
                                              : (isToday
                                                  ? widget.vibe.primary
                                                  : null),
                                        ),
                                      ),
                                    ),
                                    if (dayPhotos.length > 1)
                                      Positioned(
                                        right: 3,
                                        top: 3,
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 4,
                                            vertical: 1,
                                          ),
                                          decoration: BoxDecoration(
                                            color: Colors.black.withValues(alpha: 0.55),
                                            borderRadius: BorderRadius.circular(99),
                                          ),
                                          child: Text(
                                            '${dayPhotos.length}',
                                            style: const TextStyle(
                                              fontSize: 9,
                                              fontWeight: FontWeight.w700,
                                              color: Colors.white,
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
                      ],
                    ),
                  )
                : Column(
                    key: const ValueKey('timeline_list'),
                    children: timeline.map((p) {
                      final dt = p.capturedAtUtc.toLocal();
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: BouncyPress(
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute<void>(
                              builder: (_) => DayDetailScreen(
                                repository: widget.repository,
                                dayKey: p.dayKey,
                                initialPhotoId: p.photoId,
                              ),
                            ),
                          ),
                          child: Container(
                            decoration: BoxDecoration(
                              color: isDark
                                  ? DuvansiColors.cardDark
                                  : DuvansiColors.cardLight,
                              borderRadius: BorderRadius.circular(DuvansiRadii.lg),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                AspectRatio(
                                  aspectRatio: 4 / 3,
                                  child: PhotoArt(
                                    photo: p,
                                    borderRadius: DuvansiRadii.lg,
                                    showLensBadge: true,
                                  ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.all(16),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '${dt.day}/${dt.month}/${dt.year} · ${p.mood.label}',
                                        style: Theme.of(context).textTheme.labelSmall,
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        p.note.isEmpty ? 'Khoảnh khắc ${p.dayKey}' : p.note,
                                        style: Theme.of(context).textTheme.bodyLarge,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
          ),
        ],
      ),
    );
  }
}

class _RoundIconBtn extends StatelessWidget {
  const _RoundIconBtn({required this.icon, required this.isDark});
  final IconData icon;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: isDark ? DuvansiColors.cardDark : DuvansiColors.cardLight,
        shape: BoxShape.circle,
      ),
      child: Icon(icon, size: 20),
    );
  }
}

class _ProfileTab extends StatelessWidget {
  const _ProfileTab({
    super.key,
    required this.repository,
    required this.vibe,
    required this.onReplayIntro,
  });

  final JournalRepository repository;
  final DuvansiVibe vibe;
  final VoidCallback onReplayIntro;

  void _editProfile(BuildContext context) {
    final nameCtrl = TextEditingController(text: repository.profile?.displayName ?? '');
    final handleCtrl = TextEditingController(text: repository.profile?.handle ?? '');
    var selectedVibe = repository.profile?.vibeId ?? 'ocean';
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
                  Text('Hồ sơ của bạn', style: Theme.of(ctx).textTheme.titleLarge),
                  const SizedBox(height: 14),
                  TextField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(hintText: 'Tên hiển thị'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: handleCtrl,
                    decoration: const InputDecoration(prefixText: '@ ', hintText: 'username'),
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: DuvansiVibe.all.map((item) {
                      final active = item.id == selectedVibe;
                      return BouncyPress(
                        onTap: () => setSheet(() => selectedVibe = item.id),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 220),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            gradient: active
                                ? LinearGradient(colors: [item.primary, item.secondary])
                                : null,
                            color: active
                                ? null
                                : (isDark
                                    ? DuvansiColors.cardMutedDark
                                    : DuvansiColors.cardMutedLight),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            item.label,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: active ? Colors.white : null,
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 18),
                  BouncyPress(
                    onTap: () async {
                      if (nameCtrl.text.trim().isEmpty) return;
                      await repository.saveProfile(
                        displayName: nameCtrl.text,
                        handle: handleCtrl.text,
                        vibeId: selectedVibe,
                      );
                      if (ctx.mounted) Navigator.pop(ctx);
                    },
                    child: Container(
                      height: 52,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            DuvansiVibe.byId(selectedVibe).primary,
                            DuvansiVibe.byId(selectedVibe).secondary,
                          ],
                        ),
                        borderRadius: BorderRadius.circular(DuvansiRadii.pill),
                      ),
                      child: const Center(
                        child: Text(
                          'Lưu thay đổi',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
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

  Future<void> _pickTime(BuildContext context, bool first) async {
    final s = repository.settings;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: first ? s.reminder1Hour : s.reminder2Hour,
        minute: first ? s.reminder1Minute : s.reminder2Minute,
      ),
    );
    if (picked == null) return;
    await repository.updateSettings(
      first
          ? s.copyWith(reminder1Hour: picked.hour, reminder1Minute: picked.minute)
          : s.copyWith(reminder2Hour: picked.hour, reminder2Minute: picked.minute),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final s = repository.settings;
    final dev = repository.deviceProfile;
    String fmt(int h, int m) =>
        '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 120),
        children: [
          StaggeredEntrance(
            index: 0,
            child: BouncyPress(
              onTap: () => _editProfile(context),
              child: Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [vibe.primary, vibe.secondary],
                  ),
                  borderRadius: BorderRadius.circular(DuvansiRadii.xl),
                ),
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(20),
                      child: Image.asset(
                        'assets/images/duvansi_logo.png',
                        width: 62,
                        height: 62,
                        fit: BoxFit.cover,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            repository.profile?.displayName ?? 'DUVANSI',
                            style: const TextStyle(
                              fontFamily: 'Unbounded',
                              fontSize: 18,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '@${repository.profile?.handle ?? "duvansi"} · Chạm để sửa',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: Colors.white.withValues(alpha: 0.85),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Device optimization card
          StaggeredEntrance(
            index: 1,
            child: _SettingCard(
              isDark: isDark,
              title: 'Hồ sơ tối ưu camera',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(dev.displayName, style: Theme.of(context).textTheme.titleMedium),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                        decoration: BoxDecoration(
                          color: (dev.isTargetFlagship
                                  ? DuvansiColors.mint
                                  : DuvansiColors.electricBlue)
                              .withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          dev.isTargetFlagship ? 'Tối ưu chuẩn' : 'Auto Fallback',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: dev.isTargetFlagship
                                ? DuvansiColors.mint
                                : DuvansiColors.electricBlue,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(dev.tuningSummary, style: Theme.of(context).textTheme.bodyMedium),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),

          // Storage mode
          StaggeredEntrance(
            index: 2,
            child: _SettingCard(
              isDark: isDark,
              title: 'Lưu trữ ảnh (${formatBytes(repository.totalSizeBytes)})',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SlidingPillSwitch(
                    height: 44,
                    labels: const ['Vault riêng', '+ Album 2027'],
                    selectedIndex: s.storageMode == StorageMode.vaultAndAlbum ? 1 : 0,
                    activeGradient: LinearGradient(colors: [vibe.primary, vibe.secondary]),
                    onChanged: (i) => repository.updateSettings(
                      s.copyWith(
                        storageMode: i == 1
                            ? StorageMode.vaultAndAlbum
                            : StorageMode.privateVault,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    s.storageMode == StorageMode.vaultAndAlbum
                        ? 'Lưu vào Vault app và tự tạo thêm bản sao ở album riêng 2027. Trên iPhone, ảnh vẫn hiện ở mục Gần đây (Recents).'
                        : 'Ảnh chỉ nằm trong hộp kín của app, không làm lẫn thư viện ảnh cá nhân.',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),

          // Google Drive sync
          StaggeredEntrance(
            index: 3,
            child: _SettingCard(
              isDark: isDark,
              title: 'Đồng bộ Google Drive',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          s.driveConnected
                              ? 'Thư mục 2027_Backup/'
                              : 'Chưa liên kết Google Drive',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                      Text(
                        '${repository.pendingSyncCount} chờ',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: repository.pendingSyncCount == 0
                              ? DuvansiColors.mint
                              : DuvansiColors.amber,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      const Text('Chỉ đồng bộ qua Wi-Fi'),
                      const Spacer(),
                      Switch.adaptive(
                        value: s.wifiOnlySync,
                        activeTrackColor: vibe.primary,
                        onChanged: (v) =>
                            repository.updateSettings(s.copyWith(wifiOnlySync: v)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  BouncyPress(
                    onTap: repository.syncing
                        ? null
                        : () async {
                            if (!s.driveConnected) {
                              await repository.updateSettings(
                                s.copyWith(
                                  driveConnected: true,
                                  driveEmail: '${repository.profile?.handle ?? "user"}@gmail.com',
                                ),
                              );
                            }
                            final synced = await repository.triggerDriveSync();
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    synced > 0
                                        ? 'Đã đồng bộ $synced ảnh lên 2027_Backup/'
                                        : 'Mọi ảnh đã đồng bộ sẵn sàng',
                                  ),
                                ),
                              );
                            }
                          },
                    child: Container(
                      height: 46,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(colors: [vibe.primary, vibe.secondary]),
                        borderRadius: BorderRadius.circular(DuvansiRadii.pill),
                      ),
                      child: Center(
                        child: repository.syncing
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.2,
                                  color: Colors.white,
                                ),
                              )
                            : Text(
                                s.driveConnected
                                    ? 'Đồng bộ ngay'
                                    : 'Liên kết & đồng bộ Drive',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),

          // Smart daily reminders
          StaggeredEntrance(
            index: 4,
            child: _SettingCard(
              isDark: isDark,
              title: 'Nhắc nhở hằng ngày',
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: GestureDetector(
                          onTap: () => _pickTime(context, true),
                          child: Text('Lần 1 · ${fmt(s.reminder1Hour, s.reminder1Minute)}'),
                        ),
                      ),
                      Switch.adaptive(
                        value: s.reminder1Enabled,
                        activeTrackColor: vibe.primary,
                        onChanged: (v) =>
                            repository.updateSettings(s.copyWith(reminder1Enabled: v)),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: GestureDetector(
                          onTap: () => _pickTime(context, false),
                          child: Text('Lần 2 · ${fmt(s.reminder2Hour, s.reminder2Minute)}'),
                        ),
                      ),
                      Switch.adaptive(
                        value: s.reminder2Enabled,
                        activeTrackColor: vibe.primary,
                        onChanged: (v) =>
                            repository.updateSettings(s.copyWith(reminder2Enabled: v)),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),

          // Appearance & Intro replay
          StaggeredEntrance(
            index: 5,
            child: _SettingCard(
              isDark: isDark,
              title: 'Giao diện & hiệu ứng',
              child: Column(
                children: [
                  SlidingPillSwitch(
                    height: 42,
                    labels: const ['Tự động', 'Sáng', 'Tối'],
                    selectedIndex: s.themeModeIndex,
                    activeGradient: LinearGradient(colors: [vibe.primary, vibe.secondary]),
                    onChanged: (i) =>
                        repository.updateSettings(s.copyWith(themeModeIndex: i)),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: BouncyPress(
                          onTap: onReplayIntro,
                          child: Container(
                            height: 44,
                            decoration: BoxDecoration(
                              color: isDark
                                  ? DuvansiColors.cardMutedDark
                                  : DuvansiColors.cardMutedLight,
                              borderRadius: BorderRadius.circular(DuvansiRadii.pill),
                            ),
                            child: const Center(
                              child: Text(
                                'Xem lại Intro',
                                style: TextStyle(fontWeight: FontWeight.w600),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: BouncyPress(
                          onTap: () async {
                            await repository.clearSampleData();
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('Đã dọn dữ liệu mẫu')),
                              );
                            }
                          },
                          child: Container(
                            height: 44,
                            decoration: BoxDecoration(
                              color: DuvansiColors.coral.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(DuvansiRadii.pill),
                            ),
                            child: const Center(
                              child: Text(
                                'Xóa mẫu',
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  color: DuvansiColors.coral,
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
          ),
        ],
      ),
    );
  }
}

class _SettingCard extends StatelessWidget {
  const _SettingCard({
    required this.isDark,
    required this.title,
    required this.child,
  });

  final bool isDark;
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: isDark ? DuvansiColors.cardDark : DuvansiColors.cardLight,
        borderRadius: BorderRadius.circular(DuvansiRadii.lg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.labelSmall),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}
