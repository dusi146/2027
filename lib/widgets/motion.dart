import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../theme/duvansi_theme.dart';

/// Tactile bouncy press wrapper used on cards, buttons, pills, and tiles.
class BouncyPress extends StatefulWidget {
  const BouncyPress({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.scaleDown = 0.94,
    this.haptic = true,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double scaleDown;
  final bool haptic;

  @override
  State<BouncyPress> createState() => _BouncyPressState();
}

class _BouncyPressState extends State<BouncyPress>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 110),
    reverseDuration: const Duration(milliseconds: 340),
  );

  late final Animation<double> _scale = Tween<double>(
    begin: 1.0,
    end: widget.scaleDown,
  ).animate(
    CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutQuad,
      reverseCurve: Curves.easeOutBack,
    ),
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _down(TapDownDetails _) {
    if (widget.onTap == null && widget.onLongPress == null) return;
    _controller.forward();
  }

  void _up() => _controller.reverse();

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: _down,
      onTapUp: (_) => _up(),
      onTapCancel: _up,
      onTap: widget.onTap == null
          ? null
          : () {
              if (widget.haptic) HapticFeedback.selectionClick();
              widget.onTap!();
            },
      onLongPress: widget.onLongPress == null
          ? null
          : () {
              if (widget.haptic) HapticFeedback.mediumImpact();
              widget.onLongPress!();
            },
      child: ScaleTransition(scale: _scale, child: widget.child),
    );
  }
}

/// Cascading entrance animation matching the `.r` reveal style from the intro.
class StaggeredEntrance extends StatefulWidget {
  const StaggeredEntrance({
    super.key,
    required this.child,
    this.index = 0,
    this.offsetY = 32,
    this.delayMs = 0,
    this.duration = const Duration(milliseconds: 620),
  });

  final Widget child;
  final int index;
  final double offsetY;
  final int delayMs;
  final Duration duration;

  @override
  State<StaggeredEntrance> createState() => _StaggeredEntranceState();
}

class _StaggeredEntranceState extends State<StaggeredEntrance>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
  );

  late final Animation<double> _opacity = CurvedAnimation(
    parent: _controller,
    curve: const Interval(0.0, 0.72, curve: Curves.easeOut),
  );

  late final Animation<Offset> _slide = Tween<Offset>(
    begin: Offset(0, widget.offsetY),
    end: Offset.zero,
  ).animate(
    CurvedAnimation(parent: _controller, curve: DuvansiMotion.springOut),
  );

  Timer? _timer;

  @override
  void initState() {
    super.initState();
    final totalDelay = widget.delayMs + (widget.index * 65);
    if (totalDelay == 0) {
      _controller.forward();
    } else {
      _timer = Timer(Duration(milliseconds: totalDelay), () {
        if (mounted) _controller.forward();
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) => Opacity(
        opacity: _opacity.value,
        child: Transform.translate(offset: _slide.value, child: child),
      ),
      child: widget.child,
    );
  }
}

/// Subtle floating ambient motion for logo badges or hero stickers.
class FloatingAmbient extends StatefulWidget {
  const FloatingAmbient({
    super.key,
    required this.child,
    this.amplitude = 7,
    this.duration = const Duration(milliseconds: 3400),
    this.tilt = 0.025,
  });

  final Widget child;
  final double amplitude;
  final Duration duration;
  final double tilt;

  @override
  State<FloatingAmbient> createState() => _FloatingAmbientState();
}

class _FloatingAmbientState extends State<FloatingAmbient>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: widget.duration,
  )..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, child) {
        final v = math.sin(_c.value * math.pi);
        final r = math.cos(_c.value * math.pi * 2) * widget.tilt;
        return Transform.translate(
          offset: Offset(0, -v * widget.amplitude),
          child: Transform.rotate(angle: r, child: child),
        );
      },
      child: widget.child,
    );
  }
}

/// Smooth sliding pill segmented control with spring indicator.
class SlidingPillSwitch extends StatelessWidget {
  const SlidingPillSwitch({
    super.key,
    required this.labels,
    required this.selectedIndex,
    required this.onChanged,
    this.height = 46,
    this.activeGradient,
    this.backgroundColor,
    this.activeTextColor = Colors.white,
    this.inactiveTextColor,
  });

  final List<String> labels;
  final int selectedIndex;
  final ValueChanged<int> onChanged;
  final double height;
  final Gradient? activeGradient;
  final Color? backgroundColor;
  final Color activeTextColor;
  final Color? inactiveTextColor;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = backgroundColor ??
        (isDark ? DuvansiColors.cardMutedDark : DuvansiColors.cardMutedLight);
    final inactive = inactiveTextColor ??
        (isDark ? DuvansiColors.textMutedDark : DuvansiColors.textMutedLight);

    return Container(
      height: height,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(DuvansiRadii.pill),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final itemW = constraints.maxWidth / labels.length;
          return Stack(
            children: [
              AnimatedPositioned(
                duration: const Duration(milliseconds: 360),
                curve: DuvansiMotion.springOut,
                left: itemW * selectedIndex,
                top: 0,
                bottom: 0,
                width: itemW,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: activeGradient ??
                        DuvansiColors.heroGradient(),
                    borderRadius: BorderRadius.circular(DuvansiRadii.pill),
                    boxShadow: [
                      BoxShadow(
                        color: DuvansiColors.royalBlue.withValues(alpha: 0.25),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                ),
              ),
              Row(
                children: List.generate(labels.length, (i) {
                  final active = i == selectedIndex;
                  return Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        if (i != selectedIndex) {
                          HapticFeedback.selectionClick();
                          onChanged(i);
                        }
                      },
                      child: Center(
                        child: AnimatedDefaultTextStyle(
                          duration: const Duration(milliseconds: 220),
                          style: TextStyle(
                            fontFamily: 'BeVietnamPro',
                            fontSize: 13.5,
                            fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                            color: active ? activeTextColor : inactive,
                          ),
                          child: Text(labels[i]),
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Smooth count-up integer animation for stats & streaks.
class CountUpNumber extends StatelessWidget {
  const CountUpNumber({
    super.key,
    required this.value,
    this.style,
    this.suffix = '',
    this.duration = const Duration(milliseconds: 900),
  });

  final int value;
  final TextStyle? style;
  final String suffix;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: value.toDouble()),
      duration: duration,
      curve: DuvansiMotion.springOut,
      builder: (context, v, _) => Text(
        '${v.round()}$suffix',
        style: style,
      ),
    );
  }
}

/// Gentle liquid light sheen sweep over hero gradient cards.
class ShimmerSweep extends StatefulWidget {
  const ShimmerSweep({
    super.key,
    required this.child,
    this.borderRadius = DuvansiRadii.xl,
  });

  final Widget child;
  final double borderRadius;

  @override
  State<ShimmerSweep> createState() => _ShimmerSweepState();
}

class _ShimmerSweepState extends State<ShimmerSweep>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 4200),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(widget.borderRadius),
      child: Stack(
        children: [
          widget.child,
          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedBuilder(
                animation: _c,
                builder: (context, _) {
                  final pos = (_c.value * 2.4) - 0.7;
                  return DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment(pos - 0.4, -0.8),
                        end: Alignment(pos + 0.4, 0.8),
                        colors: [
                          Colors.white.withValues(alpha: 0),
                          Colors.white.withValues(alpha: 0.14),
                          Colors.white.withValues(alpha: 0),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Signature circular reveal route expanding outward from a point.
class CircularRevealRoute<T> extends PageRouteBuilder<T> {
  CircularRevealRoute({
    required Widget page,
    this.centerAlignment = const Alignment(0, 0.16),
    Duration duration = const Duration(milliseconds: 680),
  }) : super(
          transitionDuration: duration,
          reverseTransitionDuration: const Duration(milliseconds: 460),
          opaque: false,
          pageBuilder: (context, animation, secondaryAnimation) => page,
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            final curved = CurvedAnimation(
              parent: animation,
              curve: DuvansiMotion.reveal,
              reverseCurve: Curves.easeInCubic,
            );
            return AnimatedBuilder(
              animation: curved,
              builder: (context, _) {
                return ClipPath(
                  clipper: _CircleRevealClipper(
                    progress: curved.value,
                    alignment: centerAlignment,
                  ),
                  child: child,
                );
              },
            );
          },
        );

  final Alignment centerAlignment;
}

class _CircleRevealClipper extends CustomClipper<Path> {
  _CircleRevealClipper({required this.progress, required this.alignment});

  final double progress;
  final Alignment alignment;

  @override
  Path getClip(Size size) {
    final center = alignment.alongSize(size);
    final dx = math.max(center.dx, size.width - center.dx);
    final dy = math.max(center.dy, size.height - center.dy);
    final maxRadius = math.sqrt(dx * dx + dy * dy);
    final radius = maxRadius * progress;
    return Path()..addOval(Rect.fromCircle(center: center, radius: radius));
  }

  @override
  bool shouldReclip(_CircleRevealClipper oldClipper) =>
      oldClipper.progress != progress;
}

/// Smooth drifting shader-like glow blobs matching the intro background.
class AnimatedGlowHeader extends StatefulWidget {
  const AnimatedGlowHeader({
    super.key,
    required this.child,
    this.primary,
    this.secondary,
    this.bottomRadius = 32,
  });

  final Widget child;
  final Color? primary;
  final Color? secondary;
  final double bottomRadius;

  @override
  State<AnimatedGlowHeader> createState() => _AnimatedGlowHeaderState();
}

class _AnimatedGlowHeaderState extends State<AnimatedGlowHeader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 10),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final base = isDark ? DuvansiColors.royalBlueDark : DuvansiColors.royalBlue;
    final glowA = widget.secondary ?? DuvansiColors.violet;
    final glowB = widget.primary ?? DuvansiColors.electricBlue;

    return ClipRRect(
      borderRadius: BorderRadius.vertical(
        bottom: Radius.circular(widget.bottomRadius),
      ),
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, child) {
          final t = _c.value * math.pi * 2;
          return CustomPaint(
            painter: _GlowHeaderPainter(
              base: base,
              glowA: glowA,
              glowB: glowB,
              t: t,
            ),
            child: child,
          );
        },
        child: widget.child,
      ),
    );
  }
}

class _GlowHeaderPainter extends CustomPainter {
  _GlowHeaderPainter({
    required this.base,
    required this.glowA,
    required this.glowB,
    required this.t,
  });

  final Color base;
  final Color glowA;
  final Color glowB;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(rect, Paint()..color = base);

    final c1 = Offset(
      size.width * (0.90 + 0.06 * math.sin(t)),
      size.height * (0.20 + 0.14 * math.cos(t * 0.7)),
    );
    final r1 = math.max(size.width, size.height) * 0.72;
    canvas.drawCircle(
      c1,
      r1,
      Paint()
        ..shader = RadialGradient(
          colors: [glowA.withValues(alpha: 0.72), glowA.withValues(alpha: 0)],
        ).createShader(Rect.fromCircle(center: c1, radius: r1)),
    );

    final c2 = Offset(
      size.width * (0.08 + 0.06 * math.cos(t * 0.85)),
      size.height * (0.78 + 0.10 * math.sin(t * 1.1)),
    );
    final r2 = math.max(size.width, size.height) * 0.65;
    canvas.drawCircle(
      c2,
      r2,
      Paint()
        ..shader = RadialGradient(
          colors: [glowB.withValues(alpha: 0.58), glowB.withValues(alpha: 0)],
        ).createShader(Rect.fromCircle(center: c2, radius: r2)),
    );
  }

  @override
  bool shouldRepaint(_GlowHeaderPainter old) => old.t != t || old.base != base;
}

/// DUVANSI rounded wordmark with luminous cyan `v` highlight.
class DuvansiWordmark extends StatelessWidget {
  const DuvansiWordmark({
    super.key,
    this.fontSize = 24,
    this.color = Colors.white,
    this.litV = true,
  });

  final double fontSize;
  final Color color;
  final bool litV;

  @override
  Widget build(BuildContext context) {
    const letters = 'duvansi';
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(letters.length, (i) {
        final isV = i == 2 && litV;
        return Text(
          letters[i],
          style: TextStyle(
            fontFamily: 'Unbounded',
            fontSize: fontSize,
            fontWeight: FontWeight.w500,
            letterSpacing: fontSize * 0.04,
            color: isV ? DuvansiColors.litCyan : color,
            shadows: isV
                ? [
                    Shadow(
                      color: DuvansiColors.litCyan.withValues(alpha: 0.7),
                      blurRadius: 16,
                    ),
                  ]
                : null,
          ),
        );
      }),
    );
  }
}
