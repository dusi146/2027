import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../models/journal_models.dart';
import '../services/journal_repository.dart';
import '../services/native_bridge.dart';
import '../theme/duvansi_theme.dart';
import '../widgets/motion.dart';
import '../widgets/photo_art.dart';
import '../widgets/profile_avatar.dart';
import 'camera_screen.dart';
import 'day_detail_screen.dart';
import 'recap_screen.dart';
import 'search_screen.dart';

/// Wraps any element so it flies smoothly left or right when opening Camera.
class _SplitFly extends StatelessWidget {
  const _SplitFly({
    super.key,
    required this.animation,
    required this.direction,
    required this.child,
  });

  final Animation<double> animation;
  final double direction; // -1 = left, +1 = right
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: animation,
      builder: (context, child) {
        final t = DuvansiMotion.reveal.transform(animation.value);
        final dx = direction * t * 180;
        return Transform.translate(
          offset: Offset(dx, 0),
          child: Opacity(
            opacity: (1.0 - t * 1.15).clamp(0.0, 1.0),
            child: child,
          ),
        );
      },
      child: child,
    );
  }
}

class HomeShell extends StatefulWidget {
  const HomeShell({
    super.key,
    required this.repository,
    required this.onReplayIntro,
    required this.headerSignatureSlot,
  });

  final JournalRepository repository;
  final VoidCallback onReplayIntro;
  final Widget headerSignatureSlot;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with TickerProviderStateMixin {
  int _tab = 0;
  int _prevTab = 0;
  int _dir = 1;
  bool _cameraMounted = false;

  late final AnimationController _tabCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520),
    value: 1.0,
  );

  String? _cameraTargetDayKey;

  late final AnimationController _cameraCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520),
    reverseDuration: const Duration(milliseconds: 420),
  )..addStatusListener((status) {
      if (status == AnimationStatus.dismissed && mounted) {
        setState(() {
          _cameraMounted = false;
          _cameraTargetDayKey = null;
        });
      }
    });

  @override
  void dispose() {
    _tabCtrl.dispose();
    _cameraCtrl.dispose();
    super.dispose();
  }

  void _openCamera({String? targetDayKey}) {
    HapticFeedback.mediumImpact();
    setState(() {
      _cameraTargetDayKey = targetDayKey;
      _cameraMounted = true;
    });
    _cameraCtrl.forward();
  }

  void _closeCamera() {
    HapticFeedback.selectionClick();
    _cameraCtrl.reverse();
  }

  void _openSearch() {
    HapticFeedback.selectionClick();
    Navigator.push(
      context,
      CircularRevealRoute<void>(
        page: SearchScreen(repository: widget.repository),
        centerAlignment: const Alignment(0.7, -0.82),
        duration: const Duration(milliseconds: 460),
      ),
    );
  }

  void _switchTab(int next) {
    if (next == _tab) return;
    HapticFeedback.selectionClick();
    setState(() {
      _dir = next > _tab ? 1 : -1;
      _prevTab = _tab;
      _tab = next;
    });
    _tabCtrl
      ..reset()
      ..forward();
    if (next == 3) {
      widget.repository.refreshPermissions();
    }
  }

  Widget _buildTabPage(int idx, DuvansiVibe vibe) {
    return switch (idx) {
      0 => _HomeTab(
          key: const ValueKey('tab_0'),
          repository: widget.repository,
          vibe: vibe,
          cameraAnim: _cameraCtrl,
          headerSignatureSlot: widget.headerSignatureSlot,
          onOpenCamera: _openCamera,
          onOpenSearch: _openSearch,
          onReplayIntro: widget.onReplayIntro,
          onGoCalendar: () => _switchTab(1),
          onGoRecap: () => _switchTab(2),
        ),
      1 => _SplitFly(
          key: const ValueKey('tab_1'),
          animation: _cameraCtrl,
          direction: -1,
          child: _CalendarTab(
            repository: widget.repository,
            vibe: vibe,
            onOpenSearch: _openSearch,
            onMakeupCapture: (dk) => _openCamera(targetDayKey: dk),
          ),
        ),
      2 => _SplitFly(
          key: const ValueKey('tab_2'),
          animation: _cameraCtrl,
          direction: 1,
          child: RecapScreen(repository: widget.repository),
        ),
      _ => _SplitFly(
          key: const ValueKey('tab_3'),
          animation: _cameraCtrl,
          direction: 1,
          child: _ProfileTab(
            repository: widget.repository,
            vibe: vibe,
            onReplayIntro: widget.onReplayIntro,
          ),
        ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final size = MediaQuery.sizeOf(context);

    return ListenableBuilder(
      listenable: widget.repository,
      builder: (context, _) {
        final vibe = DuvansiVibe.byId(widget.repository.profile.vibeId);
        final tabGlow = switch (_tab) {
          1 => DuvansiColors.mint,
          2 => DuvansiColors.violet,
          3 => DuvansiColors.electricBlue,
          _ => vibe.primary,
        };

        return Scaffold(
          body: Stack(
            children: [
              // Dynamic multi-layer ambient aurora morphing smoothly with active tab
              Positioned.fill(
                child: IgnorePointer(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 620),
                    curve: DuvansiMotion.springOut,
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        center: switch (_tab) {
                          1 => const Alignment(-0.78, -0.82),
                          2 => const Alignment(0.78, -0.78),
                          3 => const Alignment(0.55, 0.72),
                          _ => const Alignment(0.0, -0.88),
                        },
                        radius: 1.2,
                        colors: [
                          tabGlow.withValues(alpha: isDark ? 0.16 : 0.09),
                          Colors.transparent,
                        ],
                      ),
                    ),
                  ),
                ),
              ),

              // Silky Depth-Deck Tab Stage (crisp text, zero rotateY blur, soft rounded cards mid-flight)
              AnimatedBuilder(
                animation: Listenable.merge([_tabCtrl, _cameraCtrl]),
                builder: (context, _) {
                  final camP = DuvansiMotion.reveal.transform(_cameraCtrl.value);
                  final rawT = _tabCtrl.value;
                  final t = Curves.easeOutQuart.transform(rawT);
                  final outT = Curves.easeInOutCubic.transform(rawT);
                  final w = size.width;
                  final transitioning = _prevTab != _tab && rawT < 0.999;

                  Widget wrapCardRadius(double radius, Widget child) {
                    if (radius < 0.5) return child;
                    return ClipRRect(
                      borderRadius: BorderRadius.circular(radius),
                      child: child,
                    );
                  }

                  final outRadius = 28.0 * outT;
                  final inRadius = 28.0 * (1.0 - t);

                  return Transform.scale(
                    scale: 1.0 - camP * 0.06,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        // Outgoing tab gently recedes back into depth with rounded edges & soft dim
                        if (transitioning)
                          IgnorePointer(
                            child: Opacity(
                              opacity: (1.0 - outT * 0.95).clamp(0.0, 1.0),
                              child: Transform.translate(
                                offset: Offset(-_dir * outT * w * 0.20, -outT * 10),
                                child: Transform.scale(
                                  scale: 1.0 - outT * 0.07,
                                  child: wrapCardRadius(
                                    outRadius,
                                    Stack(
                                      fit: StackFit.expand,
                                      children: [
                                        _buildTabPage(_prevTab, vibe),
                                        IgnorePointer(
                                          child: ColoredBox(
                                            color: (isDark ? Colors.black : const Color(0xFF0E1338))
                                                .withValues(alpha: outT * (isDark ? 0.28 : 0.06)),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),

                        // Incoming tab glides in with soft spring lift, scale bloom & un-rounding
                        Opacity(
                          opacity: transitioning
                              ? (0.18 + Curves.easeOutCubic.transform(rawT) * 0.82).clamp(0.0, 1.0)
                              : 1.0,
                          child: Transform.translate(
                            offset: Offset(
                              _dir * (1.0 - t) * w * 0.30,
                              (1.0 - t) * 14,
                            ),
                            child: Transform.scale(
                              scale: 0.945 + t * 0.055,
                              child: wrapCardRadius(
                                inRadius,
                                _buildTabPage(_tab, vibe),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),

              // Floating super-rounded Liquid Pill bottom navigation bar (zero edge clipping!)
              AnimatedBuilder(
                animation: _cameraCtrl,
                builder: (context, child) {
                  final p = DuvansiMotion.reveal.transform(_cameraCtrl.value);
                  return Positioned(
                    left: 16,
                    right: 16,
                    bottom: MediaQuery.paddingOf(context).bottom + 14 - p * 120,
                    child: Opacity(opacity: (1.0 - p * 1.4).clamp(0.0, 1.0), child: child),
                  );
                },
                child: _FloatingLiquidNav(
                  tab: _tab,
                  vibe: vibe,
                  isDark: isDark,
                  hasBadge: widget.repository.hasMissingPermissions,
                  onSelect: _switchTab,
                  onOpenCamera: _openCamera,
                ),
              ),

              // Embedded live Camera overlay (unfolds smoothly from center!)
              if (_cameraMounted)
                CameraOverlay(
                  repository: widget.repository,
                  progress: _cameraCtrl,
                  targetDayKey: _cameraTargetDayKey,
                  onClose: _closeCamera,
                ),
            ],
          ),
        );
      },
    );
  }
}

/// Zero-clip elastic liquid droplet bottom navigation pill.
/// - Stretching leading/trailing capsule edges mimic smooth mercury motion.
/// - Strictly clamped inside safe capsule padding so outer tabs (`Hôm nay`, `Tôi`) NEVER clip.
/// - Gently dips opacity while crossing behind the center Camera button (`slot 1 ↔ slot 3`).
class _FloatingLiquidNav extends StatefulWidget {
  const _FloatingLiquidNav({
    required this.tab,
    required this.vibe,
    required this.isDark,
    required this.hasBadge,
    required this.onSelect,
    required this.onOpenCamera,
  });

  final int tab;
  final DuvansiVibe vibe;
  final bool isDark;
  final bool hasBadge;
  final ValueChanged<int> onSelect;
  final VoidCallback onOpenCamera;

  @override
  State<_FloatingLiquidNav> createState() => _FloatingLiquidNavState();
}

class _FloatingLiquidNavState extends State<_FloatingLiquidNav>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 460),
    value: 1.0,
  );

  int _fromSlot = 0;
  int _toSlot = 0;

  int _slotForTab(int t) => t < 2 ? t : t + 1;

  @override
  void initState() {
    super.initState();
    _fromSlot = _slotForTab(widget.tab);
    _toSlot = _fromSlot;
  }

  @override
  void didUpdateWidget(covariant _FloatingLiquidNav oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextSlot = _slotForTab(widget.tab);
    if (nextSlot != _toSlot) {
      // Sample current mid-flight slot smoothly if user taps tabs rapidly
      final cur = _fromSlot + (_toSlot - _fromSlot) * _ctrl.value;
      _fromSlot = cur.round().clamp(0, 4);
      _toSlot = nextSlot;
      _ctrl
        ..reset()
        ..forward();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 70,
      decoration: BoxDecoration(
        color: (widget.isDark ? DuvansiColors.cardDark : DuvansiColors.cardLight)
            .withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(DuvansiRadii.pill),
        border: Border.all(
          color: (widget.isDark ? Colors.white : Colors.black).withValues(alpha: 0.07),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: widget.isDark ? 0.45 : 0.12),
            blurRadius: 30,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(DuvansiRadii.pill),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          child: LayoutBuilder(
            builder: (context, constraints) {
              return Stack(
                children: [
                  // Custom-painted elastic droplet strictly clamped inside inner capsule bounds
                  Positioned.fill(
                    child: IgnorePointer(
                      child: AnimatedBuilder(
                        animation: _ctrl,
                        builder: (_, _) => CustomPaint(
                          painter: _LiquidNavPillPainter(
                            progress: _ctrl.value,
                            fromSlot: _fromSlot,
                            toSlot: _toSlot,
                            primary: widget.vibe.primary,
                            secondary: widget.vibe.secondary,
                            isDark: widget.isDark,
                          ),
                        ),
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: _NavIconSlot(
                          icon: Icons.home_rounded,
                          label: 'Hôm nay',
                          active: widget.tab == 0,
                          vibe: widget.vibe,
                          onTap: () => widget.onSelect(0),
                        ),
                      ),
                      Expanded(
                        child: _NavIconSlot(
                          icon: Icons.calendar_month_rounded,
                          label: 'Lịch',
                          active: widget.tab == 1,
                          vibe: widget.vibe,
                          onTap: () => widget.onSelect(1),
                        ),
                      ),
                      Expanded(
                        child: Center(
                          child: BouncyPress(
                            scaleDown: 0.86,
                            onTap: widget.onOpenCamera,
                            child: Container(
                              width: 52,
                              height: 52,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: [widget.vibe.primary, widget.vibe.secondary],
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: widget.vibe.primary.withValues(alpha: 0.45),
                                    blurRadius: 18,
                                    offset: const Offset(0, 6),
                                  ),
                                ],
                              ),
                              child: const Icon(
                                Icons.camera_alt_rounded,
                                color: Colors.white,
                                size: 23,
                              ),
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: _NavIconSlot(
                          icon: Icons.auto_awesome_rounded,
                          label: 'Recap',
                          active: widget.tab == 2,
                          vibe: widget.vibe,
                          onTap: () => widget.onSelect(2),
                        ),
                      ),
                      Expanded(
                        child: _NavIconSlot(
                          icon: Icons.person_rounded,
                          label: 'Tôi',
                          active: widget.tab == 3,
                          vibe: widget.vibe,
                          badge: widget.hasBadge,
                          onTap: () => widget.onSelect(3),
                        ),
                      ),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _LiquidNavPillPainter extends CustomPainter {
  _LiquidNavPillPainter({
    required this.progress,
    required this.fromSlot,
    required this.toSlot,
    required this.primary,
    required this.secondary,
    required this.isDark,
  });

  final double progress;
  final int fromSlot;
  final int toSlot;
  final Color primary;
  final Color secondary;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final slotW = size.width / 5.0;
    const insetX = 2.0;
    const insetY = 2.0;
    final h = size.height - insetY * 2;
    final maxStretch = slotW * 0.55;

    final movingRight = toSlot >= fromSlot;
    // Fast leading edge, soft trailing edge => silky liquid stretch without EVER clipping bounds!
    final leadT = Curves.easeOutCubic.transform(progress.clamp(0.0, 1.0));
    final trailT = Curves.easeInOutCubic.transform(
      ((progress - 0.14) / 0.86).clamp(0.0, 1.0),
    );

    final startLeft = fromSlot * slotW + insetX;
    final endLeft = toSlot * slotW + insetX;
    final pillW = slotW - insetX * 2;

    double left;
    double right;
    if (movingRight) {
      right = startLeft + pillW + (endLeft - startLeft) * leadT;
      left = startLeft + (endLeft - startLeft) * trailT;
    } else {
      left = startLeft + (endLeft - startLeft) * leadT;
      right = startLeft + pillW + (endLeft - startLeft) * trailT;
    }

    // Clamp stretch width so long jumps (e.g. Hôm nay <-> Tôi) stay graceful & sleek
    if (right - left > pillW + maxStretch) {
      final center = (left + right) * 0.5;
      left = center - (pillW + maxStretch) * 0.5;
      right = center + (pillW + maxStretch) * 0.5;
    }

    // Strictly clamp inside safe inner padding — ZERO edge cutoff at Hôm nay or Tôi!
    left = left.clamp(insetX, size.width - insetX - 18.0);
    right = right.clamp(left + 18.0, size.width - insetX);

    // Subtle breath fade if traveling across the middle camera orb (slot 2)
    final crossesCenter = (fromSlot < 2 && toSlot > 2) || (fromSlot > 2 && toSlot < 2);
    final midArc = crossesCenter ? (1.0 - (progress - 0.5).abs() * 2.0).clamp(0.0, 1.0) : 0.0;
    final opacityMult = 1.0 - midArc * 0.36;

    final rr = RRect.fromRectAndRadius(
      Rect.fromLTRB(left, insetY, right, insetY + h),
      Radius.circular(h * 0.5),
    );

    // Soft glowing droplet gradient fill
    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          primary.withValues(alpha: (isDark ? 0.30 : 0.16) * opacityMult),
          secondary.withValues(alpha: (isDark ? 0.22 : 0.10) * opacityMult),
        ],
      ).createShader(rr.outerRect);
    canvas.drawRRect(rr, fillPaint);

    // Crisp subtle glass rim highlight
    final borderPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0
      ..color = (isDark ? Colors.white : primary)
          .withValues(alpha: (isDark ? 0.16 : 0.22) * opacityMult);
    canvas.drawRRect(rr, borderPaint);

    // Tiny glowing indicator pill under active tab center
    final dotW = 14.0 * (0.6 + 0.4 * progress);
    final dotCenterX = (left + right) * 0.5;
    final dotRR = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(dotCenterX, insetY + h - 4.5), width: dotW, height: 2.6),
      const Radius.circular(99),
    );
    canvas.drawRRect(
      dotRR,
      Paint()..color = primary.withValues(alpha: 0.9 * opacityMult),
    );
  }

  @override
  bool shouldRepaint(_LiquidNavPillPainter old) =>
      old.progress != progress ||
      old.fromSlot != fromSlot ||
      old.toSlot != toSlot ||
      old.primary != primary ||
      old.secondary != secondary ||
      old.isDark != isDark;
}

class _NavIconSlot extends StatelessWidget {
  const _NavIconSlot({
    required this.icon,
    required this.label,
    required this.active,
    required this.vibe,
    required this.onTap,
    this.badge = false,
  });

  final IconData icon;
  final String label;
  final bool active;
  final DuvansiVibe vibe;
  final VoidCallback onTap;
  final bool badge;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final color = active
        ? vibe.primary
        : (isDark ? Colors.white54 : DuvansiColors.textMutedLight);
    return BouncyPress(
      onTap: onTap,
      scaleDown: 0.88,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.only(bottom: 2),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 280),
                curve: Curves.easeOutBack,
                transform: Matrix4.translationValues(0, active ? -1.5 : 0.0, 0),
                child: AnimatedScale(
                  scale: active ? 1.12 : 1.0,
                  duration: const Duration(milliseconds: 280),
                  curve: Curves.easeOutBack,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Icon(icon, size: 21, color: color),
                      if (badge)
                        Positioned(
                          right: -3,
                          top: -2,
                          child: Container(
                            width: 7,
                            height: 7,
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              color: DuvansiColors.coral,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 1.5),
              AnimatedDefaultTextStyle(
                duration: const Duration(milliseconds: 220),
                style: TextStyle(
                  fontFamily: 'BeVietnamPro',
                  fontSize: 9.5,
                  fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                  color: color,
                ),
                child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
            ],
          ),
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
    required this.cameraAnim,
    required this.headerSignatureSlot,
    required this.onOpenCamera,
    required this.onOpenSearch,
    required this.onReplayIntro,
    required this.onGoCalendar,
    required this.onGoRecap,
  });

  final JournalRepository repository;
  final DuvansiVibe vibe;
  final Animation<double> cameraAnim;
  final Widget headerSignatureSlot;
  final VoidCallback onOpenCamera;
  final VoidCallback onOpenSearch;
  final VoidCallback onReplayIntro;
  final VoidCallback onGoCalendar;
  final VoidCallback onGoRecap;

  @override
  Widget build(BuildContext context) {
    final name = repository.profile.displayName;
    final handle = repository.profile.handle;
    final recent = repository.activePhotos;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final todayDone = repository.hasCapturedToday;

    return ListView(
      padding: const EdgeInsets.only(bottom: 120),
      children: [
        // Curved animated header — signature flies smoothly into left slot!
        _SplitFly(
          animation: cameraAnim,
          direction: -1,
          child: AnimatedGlowHeader(
            primary: vibe.primary,
            secondary: vibe.secondary,
            bottomRadius: 34,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(0, 10, 20, 22),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        GestureDetector(
                          onTap: onReplayIntro,
                          child: SizedBox(
                            width: 146,
                            height: 60,
                            child: headerSignatureSlot,
                          ),
                        ),
                        const Spacer(),
                        BouncyPress(
                          onTap: onOpenSearch,
                          child: Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.18),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.search_rounded, color: Colors.white, size: 19),
                          ),
                        ),
                        const SizedBox(width: 7),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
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
                              const SizedBox(width: 5),
                              Text(
                                '${repository.currentStreak} ngày',
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 7),
                        BouncyPress(
                          onTap: () => repository.pickAndSaveAvatar(),
                          child: ProfileAvatar(
                            avatarPath: repository.profile.avatarPath,
                            size: 36,
                            borderRadius: 13,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Padding(
                      padding: const EdgeInsets.only(left: 18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Chào $name',
                            style: const TextStyle(
                              fontFamily: 'Unbounded',
                              fontSize: 23,
                              fontWeight: FontWeight.w600,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '@$handle',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              color: Colors.white.withValues(alpha: 0.8),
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
        ),

        // Hero capture card (clean copy, flies right on camera open!)
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
          child: _SplitFly(
            animation: cameraAnim,
            direction: 1,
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
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.22),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                todayDone
                                    ? '${repository.todayPhotoCount} ảnh hôm nay'
                                    : 'Hôm nay',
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
                        child: Icon(Icons.camera_alt_rounded, color: vibe.primary, size: 28),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),

        // Quick twin action tiles (left flies left, right flies right!)
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
          child: Row(
            children: [
              Expanded(
                child: _SplitFly(
                  animation: cameraAnim,
                  direction: -1,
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
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _SplitFly(
                  animation: cameraAnim,
                  direction: 1,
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
              ),
            ],
          ),
        ),

        // Recent moments
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 10),
          child: _SplitFly(
            animation: cameraAnim,
            direction: -1,
            child: Row(
              children: [
                Text('Gần đây', style: Theme.of(context).textTheme.titleLarge),
                const Spacer(),
                Text(
                  repository.pendingSyncCount == 0
                      ? 'Đã đồng bộ'
                      : '${repository.pendingSyncCount} chờ đồng bộ',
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
        ),

        if (recent.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            child: _SplitFly(
              animation: cameraAnim,
              direction: 1,
              child: Container(
                padding: const EdgeInsets.all(26),
                decoration: BoxDecoration(
                  color: isDark ? DuvansiColors.cardDark : DuvansiColors.cardLight,
                  borderRadius: BorderRadius.circular(DuvansiRadii.lg),
                ),
                child: Text(
                  'Chưa có ảnh nào. Chạm nút chụp ở giữa nhé.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
            ),
          )
        else
          ...List.generate(recent.take(6).length, (i) {
            final p = recent[i];
            final dt = p.capturedAtUtc.toLocal();
            return Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: _SplitFly(
                animation: cameraAnim,
                direction: i.isEven ? -1 : 1,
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
                              if (p.locationLabel != null) ...[
                                const SizedBox(height: 4),
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.location_on_rounded,
                                      size: 12,
                                      color: DuvansiColors.electricBlue,
                                    ),
                                    const SizedBox(width: 3),
                                    Expanded(
                                      child: Text(
                                        p.locationLabel!,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(context).textTheme.labelSmall,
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
    required this.repository,
    required this.vibe,
    required this.onOpenSearch,
    required this.onMakeupCapture,
  });

  final JournalRepository repository;
  final DuvansiVibe vibe;
  final VoidCallback onOpenSearch;
  final ValueChanged<String> onMakeupCapture;

  @override
  State<_CalendarTab> createState() => _CalendarTabState();
}

class _CalendarTabState extends State<_CalendarTab> {
  int _viewMode = 0;
  late DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);

  void _shiftMonth(int delta) {
    HapticFeedback.selectionClick();
    setState(() => _month = DateTime(_month.year, _month.month + delta));
  }

  void _openMakeupSheet(String dk) {
    HapticFeedback.selectionClick();
    final dt = parseDayKey(dk);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: const EdgeInsets.fromLTRB(22, 14, 22, 28),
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
            const SizedBox(height: 18),
            Text(
              'Chụp bù ngày ${dt.day}/${dt.month}/${dt.year}',
              style: Theme.of(ctx).textTheme.titleLarge,
            ),
            const SizedBox(height: 6),
            Text(
              'Ngày này chưa có ảnh. Mở camera để bổ sung 1 khoảnh khắc vào lịch nhé.',
              style: Theme.of(ctx).textTheme.bodyMedium,
            ),
            const SizedBox(height: 20),
            BouncyPress(
              onTap: () {
                Navigator.pop(ctx);
                widget.onMakeupCapture(dk);
              },
              child: Container(
                height: 52,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [widget.vibe.primary, widget.vibe.secondary],
                  ),
                  borderRadius: BorderRadius.circular(DuvansiRadii.pill),
                ),
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.camera_alt_rounded, color: Colors.white, size: 20),
                    SizedBox(width: 8),
                    Text(
                      'Mở camera chụp bù',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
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

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final daysInMonth = DateTime(_month.year, _month.month + 1, 0).day;
    final firstWeekday = DateTime(_month.year, _month.month, 1).weekday;
    final leadingEmpty = firstWeekday - 1;
    final timeline = widget.repository.activePhotos;
    final now = DateTime.now();
    final todayDate = DateTime(now.year, now.month, now.day);

    final missedKeys = <String>[];
    for (int d = 1; d <= daysInMonth; d++) {
      final dt = DateTime(_month.year, _month.month, d);
      if (dt.isBefore(todayDate)) {
        final dk = formatDayKey(dt);
        if (widget.repository.coverForDay(dk) == null) {
          missedKeys.add(dk);
        }
      }
    }

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 120),
        children: [
          Row(
            children: [
              Text('Lịch', style: Theme.of(context).textTheme.displaySmall),
              const SizedBox(width: 8),
              BouncyPress(
                onTap: widget.onOpenSearch,
                child: _RoundIconBtn(icon: Icons.search_rounded, isDark: isDark),
              ),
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
            activeGradient: LinearGradient(colors: [widget.vibe.primary, widget.vibe.secondary]),
            onChanged: (i) => setState(() => _viewMode = i),
          ),
          if (_viewMode == 0 && missedKeys.isNotEmpty) ...[
            const SizedBox(height: 12),
            BouncyPress(
              onTap: () => _openMakeupSheet(missedKeys.last),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: DuvansiColors.amber.withValues(alpha: isDark ? 0.16 : 0.12),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: DuvansiColors.amber.withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.history_rounded,
                      size: 17,
                      color: DuvansiColors.amber,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${missedKeys.length} ngày bỏ lỡ trong T${_month.month}',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: DuvansiColors.amber,
                        ),
                      ),
                    ),
                    const Text(
                      'Chụp bù',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: DuvansiColors.amber,
                      ),
                    ),
                    const SizedBox(width: 2),
                    const Icon(Icons.chevron_right_rounded, size: 17, color: DuvansiColors.amber),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 14),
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
                                    child: Text(w, style: Theme.of(context).textTheme.labelSmall),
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
                            final isMissed = cover == null && dt.isBefore(todayDate);

                            return BouncyPress(
                              onTap: cover != null
                                  ? () => Navigator.push(
                                        context,
                                        MaterialPageRoute<void>(
                                          builder: (_) => DayDetailScreen(
                                            repository: widget.repository,
                                            dayKey: dk,
                                          ),
                                        ),
                                      )
                                  : (isToday
                                      ? () => widget.onMakeupCapture(dk)
                                      : (isMissed ? () => _openMakeupSheet(dk) : null)),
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
                                      : (isMissed
                                          ? Border.all(
                                              color: DuvansiColors.amber.withValues(alpha: 0.42),
                                              width: 1,
                                            )
                                          : null),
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
                                                  : (isMissed
                                                      ? DuvansiColors.amber
                                                      : null)),
                                        ),
                                      ),
                                    ),
                                    if (isMissed)
                                      const Positioned(
                                        bottom: 4,
                                        left: 0,
                                        right: 0,
                                        child: Center(
                                          child: Icon(
                                            Icons.add_rounded,
                                            size: 10,
                                            color: DuvansiColors.amber,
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
                              color: isDark ? DuvansiColors.cardDark : DuvansiColors.cardLight,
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
                                        p.locationLabel != null
                                            ? '${dt.day}/${dt.month}/${dt.year} · ${p.locationLabel}'
                                            : '${dt.day}/${dt.month}/${dt.year} · ${p.mood.label}',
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
    required this.repository,
    required this.vibe,
    required this.onReplayIntro,
  });

  final JournalRepository repository;
  final DuvansiVibe vibe;
  final VoidCallback onReplayIntro;

  void _editProfile(BuildContext context) {
    final nameCtrl = TextEditingController(text: repository.profile.displayName);
    final handleCtrl = TextEditingController(text: repository.profile.handle);
    var selectedVibe = repository.profile.vibeId;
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
                  Text('Hồ sơ', style: Theme.of(ctx).textTheme.titleLarge),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      ProfileAvatar(
                        avatarPath: repository.profile.avatarPath,
                        size: 56,
                        borderRadius: 18,
                      ),
                      const SizedBox(width: 12),
                      BouncyPress(
                        onTap: () async {
                          final ok = await repository.pickAndSaveAvatar();
                          if (ok) setSheet(() {});
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                          decoration: BoxDecoration(
                            color: DuvansiVibe.byId(selectedVibe).primary.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            'Đổi ảnh',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: DuvansiVibe.byId(selectedVibe).primary,
                            ),
                          ),
                        ),
                      ),
                      if (repository.profile.avatarPath != null) ...[
                        const SizedBox(width: 8),
                        BouncyPress(
                          onTap: () async {
                            await repository.resetAvatar();
                            setSheet(() {});
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                            decoration: BoxDecoration(
                              color: Colors.grey.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: const Text(
                              'Mặc định',
                              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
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
                          'Lưu',
                          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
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

  void _openAddReminder(BuildContext context, {ReminderRule? existing}) {
    final msgCtrl = TextEditingController(
      text: existing?.message ?? 'Lưu 1 khoảnh khắc hôm nay nhé.',
    );
    var hour = existing?.hour ?? 21;
    var minute = existing?.minute ?? 0;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          final isDark = Theme.of(ctx).brightness == Brightness.dark;
          final timeStr =
              '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
          return Padding(
            padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
            child: Container(
              padding: const EdgeInsets.fromLTRB(22, 16, 22, 26),
              decoration: BoxDecoration(
                color: isDark ? DuvansiColors.cardDark : DuvansiColors.cardLight,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    existing == null ? 'Thêm nhắc nhở' : 'Sửa nhắc nhở',
                    style: Theme.of(ctx).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 14),
                  BouncyPress(
                    onTap: () async {
                      final picked = await showTimePicker(
                        context: ctx,
                        initialTime: TimeOfDay(hour: hour, minute: minute),
                      );
                      if (picked != null) {
                        setSheet(() {
                          hour = picked.hour;
                          minute = picked.minute;
                        });
                      }
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
                      decoration: BoxDecoration(
                        color: isDark
                            ? DuvansiColors.cardMutedDark
                            : DuvansiColors.cardMutedLight,
                        borderRadius: BorderRadius.circular(DuvansiRadii.md),
                      ),
                      child: Row(
                        children: [
                          const Text('Giờ nhắc', style: TextStyle(fontWeight: FontWeight.w600)),
                          const Spacer(),
                          Text(
                            timeStr,
                            style: TextStyle(
                              fontFamily: 'Unbounded',
                              fontSize: 18,
                              color: vibe.primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: msgCtrl,
                    decoration: const InputDecoration(hintText: 'Lời nhắc tùy chỉnh'),
                  ),
                  const SizedBox(height: 18),
                  BouncyPress(
                    onTap: () async {
                      final msg = msgCtrl.text.trim().isEmpty
                          ? 'Lưu khoảnh khắc hôm nay nhé.'
                          : msgCtrl.text.trim();
                      if (existing == null) {
                        await repository.addReminder(
                          ReminderRule(
                            id: 'rem_${DateTime.now().millisecondsSinceEpoch}',
                            hour: hour,
                            minute: minute,
                            message: msg,
                          ),
                        );
                      } else {
                        await repository.updateReminder(
                          existing.copyWith(hour: hour, minute: minute, message: msg),
                        );
                      }
                      if (ctx.mounted) Navigator.pop(ctx);
                    },
                    child: Container(
                      height: 50,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(colors: [vibe.primary, vibe.secondary]),
                        borderRadius: BorderRadius.circular(DuvansiRadii.pill),
                      ),
                      child: const Center(
                        child: Text(
                          'Lưu nhắc nhở',
                          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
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

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final s = repository.settings;
    final perms = repository.permissions;

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 120),
        children: [
          // Profile card (tap avatar to change, tap card to edit name/handle/vibe)
          BouncyPress(
            onTap: () => _editProfile(context),
            child: Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: [vibe.primary, vibe.secondary]),
                borderRadius: BorderRadius.circular(DuvansiRadii.xl),
              ),
              child: Row(
                children: [
                  BouncyPress(
                    onTap: () async {
                      final ok = await repository.pickAndSaveAvatar();
                      if (ok && context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Đã cập nhật ảnh đại diện')),
                        );
                      }
                    },
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        ProfileAvatar(
                          avatarPath: repository.profile.avatarPath,
                          size: 62,
                          borderRadius: 20,
                        ),
                        Positioned(
                          right: -4,
                          bottom: -4,
                          child: Container(
                            width: 24,
                            height: 24,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.2),
                                  blurRadius: 6,
                                ),
                              ],
                            ),
                            child: Icon(Icons.edit_rounded, size: 13, color: vibe.primary),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          repository.profile.displayName,
                          style: const TextStyle(
                            fontFamily: 'Unbounded',
                            fontSize: 18,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '@${repository.profile.handle} · Chạm để sửa',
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
          const SizedBox(height: 16),

          // Permissions hub (shows any skipped permissions clearly!)
          _SettingCard(
            isDark: isDark,
            title: 'Quyền truy cập',
            child: Column(
              children: [
                _PermRow(
                  label: 'Camera',
                  granted: perms['camera'] ?? false,
                  onTap: () => repository.requestSinglePermission('camera'),
                ),
                _PermRow(
                  label: 'Micro (Video / Live)',
                  granted: perms['microphone'] ?? false,
                  onTap: () => repository.requestSinglePermission('microphone'),
                ),
                _PermRow(
                  label: 'Vị trí',
                  granted: perms['location'] ?? false,
                  onTap: () => repository.requestSinglePermission('location'),
                ),
                _PermRow(
                  label: 'Thông báo',
                  granted: perms['notifications'] ?? false,
                  onTap: () => repository.requestSinglePermission('notifications'),
                ),
                if (repository.hasMissingPermissions) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: BouncyPress(
                          onTap: () => repository.requestAllPermissionsOnce(),
                          child: Container(
                            height: 40,
                            decoration: BoxDecoration(
                              gradient: LinearGradient(colors: [vibe.primary, vibe.secondary]),
                              borderRadius: BorderRadius.circular(DuvansiRadii.pill),
                            ),
                            child: const Center(
                              child: Text(
                                'Cấp tất cả',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: BouncyPress(
                          onTap: () => DuvansiNativeBridge.openAppSettings(),
                          child: Container(
                            height: 40,
                            decoration: BoxDecoration(
                              color: isDark
                                  ? DuvansiColors.cardMutedDark
                                  : DuvansiColors.cardMutedLight,
                              borderRadius: BorderRadius.circular(DuvansiRadii.pill),
                            ),
                            child: const Center(
                              child: Text(
                                'Mở cài đặt máy',
                                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Dynamic customizable reminders
          _SettingCard(
            isDark: isDark,
            title: 'Nhắc nhở hằng ngày',
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                BouncyPress(
                  onTap: () async {
                    final ok = await DuvansiNativeBridge.sendTestNotification();
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            ok
                                ? 'Đã gửi thông báo thử'
                                : 'Hãy cấp quyền Thông báo ở trên trước nhé',
                          ),
                        ),
                      );
                    }
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: DuvansiColors.mint.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: const Text(
                      'Thử ngay',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: DuvansiColors.mint,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                BouncyPress(
                  onTap: () => _openAddReminder(context),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                    decoration: BoxDecoration(
                      color: vibe.primary.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '+ Thêm',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: vibe.primary,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            child: Column(
              children: s.reminders.isEmpty
                  ? [
                      Text(
                        'Chưa có nhắc nhở nào.',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ]
                  : s.reminders.map((r) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          children: [
                            Expanded(
                              child: GestureDetector(
                                onTap: () => _openAddReminder(context, existing: r),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      r.formattedTime,
                                      style: const TextStyle(
                                        fontFamily: 'Unbounded',
                                        fontSize: 15,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                    Text(
                                      r.message,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context).textTheme.bodyMedium,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            Switch.adaptive(
                              value: r.enabled,
                              activeTrackColor: vibe.primary,
                              onChanged: (v) => repository.updateReminder(r.copyWith(enabled: v)),
                            ),
                            IconButton(
                              onPressed: () => repository.removeReminder(r.id),
                              icon: const Icon(
                                Icons.close_rounded,
                                size: 18,
                                color: DuvansiColors.coral,
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
            ),
          ),
          const SizedBox(height: 14),

          // Storage & Location
          _SettingCard(
            isDark: isDark,
            title: 'Lưu trữ (${formatBytes(repository.totalSizeBytes)})',
            child: Column(
              children: [
                SlidingPillSwitch(
                  height: 44,
                  labels: const ['Trong app', 'Album 2027'],
                  selectedIndex: s.storageMode == StorageMode.vaultAndAlbum ? 1 : 0,
                  activeGradient: LinearGradient(colors: [vibe.primary, vibe.secondary]),
                  onChanged: (i) => repository.updateSettings(
                    s.copyWith(
                      storageMode:
                          i == 1 ? StorageMode.vaultAndAlbum : StorageMode.privateVault,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    const Text('Lưu vị trí cùng ảnh'),
                    const Spacer(),
                    Switch.adaptive(
                      value: s.saveLocation,
                      activeTrackColor: vibe.primary,
                      onChanged: (v) => repository.updateSettings(s.copyWith(saveLocation: v)),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Real Google Drive backup card
          _SettingCard(
            isDark: isDark,
            title: 'Sao lưu Google Drive',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        s.driveConnected && s.driveEmail != null
                            ? s.driveEmail!
                            : 'Chưa liên kết Gmail',
                        style: Theme.of(context).textTheme.titleMedium,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: (repository.pendingSyncCount == 0
                                ? DuvansiColors.mint
                                : DuvansiColors.amber)
                            .withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        repository.pendingSyncCount == 0
                            ? 'Đã đủ'
                            : '${repository.pendingSyncCount} chờ',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: repository.pendingSyncCount == 0
                              ? DuvansiColors.mint
                              : DuvansiColors.amber,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'Tự tải bản sao ảnh & ghi chú vào thư mục 2027_Backup/ trên Google Drive cá nhân.',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                if (repository.lastSyncError != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    repository.lastSyncError!,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: DuvansiColors.coral,
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                Row(
                  children: [
                    const Text('Chỉ sao lưu qua Wi-Fi'),
                    const Spacer(),
                    Switch.adaptive(
                      value: s.wifiOnlySync,
                      activeTrackColor: vibe.primary,
                      onChanged: (v) => repository.updateSettings(s.copyWith(wifiOnlySync: v)),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: BouncyPress(
                        onTap: repository.syncing
                            ? null
                            : () async {
                                if (!s.driveConnected) {
                                  final ok = await repository.connectGoogleDrive();
                                  if (!ok) {
                                    if (context.mounted && repository.lastSyncError != null) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(content: Text(repository.lastSyncError!)),
                                      );
                                    }
                                    return;
                                  }
                                }
                                final uploaded = await repository.triggerDriveSync();
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        repository.lastSyncError ??
                                            (uploaded > 0
                                                ? 'Đã sao lưu $uploaded ảnh lên 2027_Backup/'
                                                : 'Mọi ảnh đã có trên Drive'),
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
                                    s.driveConnected ? 'Sao lưu ngay' : 'Liên kết Google Drive',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                          ),
                        ),
                      ),
                    ),
                    if (s.driveConnected) ...[
                      const SizedBox(width: 8),
                      BouncyPress(
                        onTap: repository.syncing
                            ? null
                            : () => repository.disconnectGoogleDrive(),
                        child: Container(
                          height: 46,
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          decoration: BoxDecoration(
                            color: DuvansiColors.coral.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(DuvansiRadii.pill),
                          ),
                          child: const Center(
                            child: Text(
                              'Ngắt',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: DuvansiColors.coral,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Theme & replay intro
          _SettingCard(
            isDark: isDark,
            title: 'Giao diện',
            child: Column(
              children: [
                SlidingPillSwitch(
                  height: 42,
                  labels: const ['Tự động', 'Sáng', 'Tối'],
                  selectedIndex: s.themeModeIndex,
                  activeGradient: LinearGradient(colors: [vibe.primary, vibe.secondary]),
                  onChanged: (i) => repository.updateSettings(s.copyWith(themeModeIndex: i)),
                ),
                const SizedBox(height: 12),
                BouncyPress(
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
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PermRow extends StatelessWidget {
  const _PermRow({
    required this.label,
    required this.granted,
    required this.onTap,
  });

  final String label;
  final bool granted;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Text(label, style: Theme.of(context).textTheme.bodyLarge),
          const Spacer(),
          BouncyPress(
            onTap: granted ? null : onTap,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
              decoration: BoxDecoration(
                color: (granted ? DuvansiColors.mint : DuvansiColors.amber)
                    .withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                granted ? 'Đã cấp' : 'Cấp quyền',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: granted ? DuvansiColors.mint : DuvansiColors.amber,
                ),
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
    this.trailing,
  });

  final bool isDark;
  final String title;
  final Widget child;
  final Widget? trailing;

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
          Row(
            children: [
              Text(title, style: Theme.of(context).textTheme.labelSmall),
              const Spacer(),
              ?trailing,
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}
