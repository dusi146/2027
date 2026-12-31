import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:material_ui/material_ui.dart';
import '../theme/duvansi_theme.dart';

/// Pure Flutter 120fps recreation of `duvansi-intro-v2m2t1.html`:
/// Bold D and S draw themselves, a 3D liquid glass B-spline ribbon weaves
/// over and under them, pours into the `v` of the `duvansi` wordmark, then
/// triggers a circular reveal transition straight into the destination screen.
class DuvansiIntroScreen extends StatefulWidget {
  const DuvansiIntroScreen({
    super.key,
    required this.onFinished,
    this.isReplay = false,
  });

  final VoidCallback onFinished;
  final bool isReplay;

  @override
  State<DuvansiIntroScreen> createState() => _DuvansiIntroScreenState();
}

class _DuvansiIntroScreenState extends State<DuvansiIntroScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 5900),
  )..addStatusListener((status) {
      if (status == AnimationStatus.completed && !_finished) {
        _finish();
      }
    });

  bool _finished = false;

  @override
  void initState() {
    super.initState();
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _finish() {
    if (_finished) return;
    _finished = true;
    widget.onFinished();
  }

  void _skip() {
    if (_controller.value < 0.84) {
      _controller.animateTo(
        1.0,
        duration: const Duration(milliseconds: 420),
        curve: DuvansiMotion.reveal,
      );
    } else {
      _finish();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? DuvansiColors.royalBlueDark : DuvansiColors.royalBlue;

    return GestureDetector(
      onTap: _skip,
      child: Scaffold(
        backgroundColor: bg,
        body: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            final t = _controller.value * 5.9;
            final size = MediaQuery.sizeOf(context);
            final s = math.min(size.width / 610, size.height * 0.55 / 400);
            final ox = size.width / 2 - 378 * s;
            final oy = size.height * 0.44 - 480 * s;
            final wordTop = oy + 602 * s;
            final fontSize = (math.min(size.width, size.height) * 0.09)
                .clamp(28.0, 44.0);
            final revealP = _smoother(((t - 5.15) / 0.72).clamp(0.0, 1.0));
            final lit = t > 4.65;
            final showWord = t > 2.45;
            final wordShiftY = revealP * (-(wordTop - 64));
            final wordScale = 1.0 - revealP * 0.38;

            return Stack(
              fit: StackFit.expand,
              children: [
                // Background + D/S + 3D liquid glass ribbon
                Transform.scale(
                  scale: 1.0 + revealP * 0.25,
                  child: Opacity(
                    opacity: (1.0 - revealP * 0.92).clamp(0.0, 1.0),
                    child: CustomPaint(
                      painter: _DuvansiIntroPainter(
                        t: t,
                        bg: bg,
                        s: s,
                        ox: ox,
                        oy: oy,
                        wordCenterY: wordTop + fontSize * 0.75,
                      ),
                    ),
                  ),
                ),

                // Staggered `duvansi` wordmark with cyan-lit `v`
                Positioned(
                  left: 0,
                  right: 0,
                  top: wordTop,
                  child: Opacity(
                    opacity: (1.0 - revealP).clamp(0.0, 1.0),
                    child: Transform(
                      alignment: Alignment.topCenter,
                      transform: Matrix4.identity()
                        ..translateByDouble(0, wordShiftY, 0, 1)
                        ..scaleByDouble(wordScale, wordScale, 1, 1),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: List.generate('duvansi'.length, (i) {
                          final ch = 'duvansi'[i];
                          final lp = _springOut(
                            ((t - (2.45 + i * 0.055)) / 0.85).clamp(0.0, 1.0),
                          );
                          final isLitV = i == 2 && lit;
                          return ClipRect(
                            child: Transform.translate(
                              offset: Offset(0, (1.0 - (showWord ? lp : 0.0)) * fontSize * 1.4),
                              child: Opacity(
                                opacity: showWord ? lp.clamp(0.0, 1.0) : 0.0,
                                child: Text(
                                  ch,
                                  style: TextStyle(
                                    fontFamily: 'Unbounded',
                                    fontSize: fontSize,
                                    fontWeight: FontWeight.w500,
                                    height: 1.4,
                                    letterSpacing: fontSize * 0.04,
                                    color: isLitV
                                        ? DuvansiColors.litCyan
                                        : Colors.white,
                                    shadows: isLitV
                                        ? [
                                            Shadow(
                                              color: DuvansiColors.litCyan
                                                  .withValues(alpha: 0.85),
                                              blurRadius: 24,
                                            ),
                                            Shadow(
                                              color: DuvansiColors.electricBlue
                                                  .withValues(alpha: 0.6),
                                              blurRadius: 40,
                                            ),
                                          ]
                                        : null,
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

                // Subtle skip cue at bottom
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: MediaQuery.paddingOf(context).bottom + 28,
                  child: Opacity(
                    opacity: ((t > 0.6 ? 0.52 : 0.0) * (1.0 - revealP)).clamp(0.0, 1.0),
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(DuvansiRadii.pill),
                        ),
                        child: Text(
                          widget.isReplay ? 'Chạm để quay lại' : 'Chạm để vào ngay',
                          style: const TextStyle(
                            fontFamily: 'BeVietnamPro',
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  static double _smoother(double v) =>
      v * v * v * (v * (v * 6 - 15) + 10);

  static double _springOut(double t) {
    if (t <= 0) return 0;
    if (t >= 1) return 1;
    return 1 - math.pow(1 - t, 3.6).toDouble();
  }
}

class _RibbonPt {
  const _RibbonPt(this.x, this.y, this.z);
  final double x;
  final double y;
  final double z;
}

class _DuvansiIntroPainter extends CustomPainter {
  _DuvansiIntroPainter({
    required this.t,
    required this.bg,
    required this.s,
    required this.ox,
    required this.oy,
    required this.wordCenterY,
  });

  final double t;
  final Color bg;
  final double s;
  final double ox;
  final double oy;
  final double wordCenterY;

  // Control points copied verbatim from duvansi-intro-v2m2t1.html
  static const List<List<double>> _controlPts = [
    [88, 404, 1],
    [130, 383, 1],
    [178, 381, 1],
    [224, 402, 0],
    [262, 455, -1],
    [298, 516, -1],
    [326, 562, -1],
    [362, 592, 0],
    [399, 578, 1],
    [427, 546, 1],
    [454, 508, 0],
    [488, 468, -1],
    [520, 427, -1],
    [562, 389, 0],
    [615, 374, 1],
    [657, 406, 1],
    [661, 472, 1],
    [624, 538, 1],
    [562, 579, 1],
  ];

  static double _ease(double v) =>
      v * v * v * (v * (v * 6 - 15) + 10);

  static double _clamp01(double v) => v.clamp(0.0, 1.0);

  @override
  void paint(Canvas canvas, Size size) {
    // 1. Living royal-blue + violet + electric-blue radial glow backdrop
    canvas.drawRect(Offset.zero & size, Paint()..color = bg);

    final c1 = Offset(
      size.width * (0.92 + 0.05 * math.sin(t * 0.7)),
      size.height * (0.20 + 0.04 * math.cos(t * 0.5)),
    );
    final r1 = math.max(size.width, size.height) * 0.62;
    canvas.drawCircle(
      c1,
      r1,
      Paint()
        ..shader = RadialGradient(
          colors: [
            DuvansiColors.violet.withValues(alpha: 0.78),
            DuvansiColors.violet.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromCircle(center: c1, radius: r1)),
    );

    final c2 = Offset(
      size.width * (0.06 + 0.05 * math.cos(t * 0.6)),
      size.height * (0.68 + 0.04 * math.sin(t * 0.8)),
    );
    final r2 = math.max(size.width, size.height) * 0.56;
    canvas.drawCircle(
      c2,
      r2,
      Paint()
        ..shader = RadialGradient(
          colors: [
            DuvansiColors.electricBlue.withValues(alpha: 0.64),
            DuvansiColors.electricBlue.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromCircle(center: c2, radius: r2)),
    );

    // Compute B-spline ribbon points (with target pouring into `v` of duvansi)
    final vTargetX = ((size.width * 0.435) - ox) / s;
    final vTargetY = (wordCenterY - oy) / s;
    final ribbon = _buildRibbon(vTargetX, vTargetY);

    // 2. Under-pass ribbon segments (z < 0, behind D & S)
    if (ribbon.isNotEmpty) {
      _drawRibbonPass(canvas, ribbon, front: false, size: size);
    }

    // 3. Draw D and S monogram paths (exact geometry from intro HTML)
    canvas.save();
    canvas.translate(ox, oy);
    canvas.scale(s, s);

    final dPath = Path()
      ..moveTo(175, 350)
      ..lineTo(222, 350)
      ..cubicTo(292, 350, 335, 394, 335, 457.5)
      ..cubicTo(335, 521, 292, 565, 222, 565)
      ..lineTo(175, 565)
      ..close();

    final sPath = Path()
      ..moveTo(525, 378)
      ..cubicTo(515, 359, 495, 350, 468, 350)
      ..cubicTo(433, 350, 410, 370, 410, 400)
      ..cubicTo(410, 435, 440, 445, 470, 455)
      ..cubicTo(508, 467, 532, 482, 532, 515)
      ..cubicTo(532, 546, 505, 565, 468, 565)
      ..cubicTo(438, 565, 415, 553, 405, 532);

    final dP = _ease(_clamp01((t - 0.15) / 1.0));
    final sP = _ease(_clamp01((t - 0.60) / 0.95));

    _strokeAnimatedPath(canvas, dPath, dP);
    _strokeAnimatedPath(canvas, sPath, sP);

    canvas.restore();

    // 4. Over-pass ribbon segments (z >= 0, floating in front of D & S!)
    if (ribbon.isNotEmpty) {
      _drawRibbonPass(canvas, ribbon, front: true, size: size);
    }
  }

  void _strokeAnimatedPath(Canvas canvas, Path path, double p) {
    if (p <= 0) return;
    final metrics = path.computeMetrics().toList();
    if (metrics.isEmpty) return;
    final sub = Path();
    for (final m in metrics) {
      sub.addPath(m.extractPath(0, m.length * p), Offset.zero);
    }

    // Soft depth shadow
    canvas.save();
    canvas.translate(6, 18);
    canvas.drawPath(
      sub,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 46
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = const Color(0xFF060B3D).withValues(alpha: 0.42)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18),
    );
    canvas.restore();

    // Subtle cool underside bevel
    canvas.save();
    canvas.translate(3, 4);
    canvas.drawPath(
      sub,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 44
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = const Color(0xFFD2DCFF),
    );
    canvas.restore();

    // Crisp pure white foreground stroke
    canvas.drawPath(
      sub,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 42
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = Colors.white,
    );
  }

  List<_RibbonPt> _buildRibbon(double vx, double vy) {
    final all = <_RibbonPt>[
      ..._controlPts.map((p) => _RibbonPt(p[0], p[1], p[2])),
      const _RibbonPt(505, 618, 1),
      _RibbonPt(vx + 36, vy - 36, 1),
      _RibbonPt(vx, vy, 1),
    ];
    final end = all.last;
    final P = <_RibbonPt>[all.first, all.first, ...all, end, end];
    final dense = <_RibbonPt>[];
    const step = 12;
    for (int j = 0; j < P.length - 3; j++) {
      for (int i = 0; i < step; i++) {
        final u0 = i / step;
        final u = 1 - u0;
        final w0 = u * u * u;
        final w1 = 3 * u0 * u0 * u0 - 6 * u0 * u0 + 4;
        final w2 = -3 * u0 * u0 * u0 + 3 * u0 * u0 + 3 * u0 + 1;
        final w3 = u0 * u0 * u0;
        dense.add(_RibbonPt(
          (w0 * P[j].x + w1 * P[j + 1].x + w2 * P[j + 2].x + w3 * P[j + 3].x) / 6,
          (w0 * P[j].y + w1 * P[j + 1].y + w2 * P[j + 2].y + w3 * P[j + 3].y) / 6,
          (w0 * P[j].z + w1 * P[j + 1].z + w2 * P[j + 2].z + w3 * P[j + 3].z) / 6,
        ));
      }
    }
    dense.add(end);

    final len = List<double>.filled(dense.length, 0);
    for (int i = 1; i < dense.length; i++) {
      len[i] = len[i - 1] +
          math.sqrt(
            math.pow(dense[i].x - dense[i - 1].x, 2) +
                math.pow(dense[i].y - dense[i - 1].y, 2),
          );
    }
    final total = len.last;
    final weaveIdx = math.min(_controlPts.length * step, len.length - 1);
    final weave = len[weaveIdx];

    final head = weave * _ease(_clamp01((t - 1.15) / 2.2)) +
        (total - weave) * _ease(_clamp01((t - 3.75) / 0.8));
    final tail = total * _ease(_clamp01((t - 3.82) / 1.05));
    if (head - tail < 3) return const [];

    final amp = (1.5 + 9 * math.exp(-math.max(0.0, t - 1.15) * 0.9)) *
        (1 - _clamp01((t - 3.55) / 0.5));
    const samples = 130;
    final out = <_RibbonPt>[];
    int j = 1;
    for (int i = 0; i < samples; i++) {
      final L = tail + (head - tail) * i / (samples - 1);
      while (j < len.length - 1 && len[j] < L) {
        j++;
      }
      final a = dense[j - 1];
      final b = dense[j];
      final seg = (len[j] - len[j - 1]) == 0 ? 1.0 : (len[j] - len[j - 1]);
      final f = _clamp01((L - len[j - 1]) / seg);
      final wobble = math.sin(L * 0.022 - t * 2.6) *
          amp *
          math.sin(math.pi * _clamp01(L / weave));
      final dx = (b.x - a.x) / seg;
      final dy = (b.y - a.y) / seg;
      out.add(_RibbonPt(
        a.x + (b.x - a.x) * f - dy * wobble,
        a.y + (b.y - a.y) * f + dx * wobble,
        a.z + (b.z - a.z) * f,
      ));
    }
    return out;
  }

  void _drawRibbonPass(
    Canvas canvas,
    List<_RibbonPt> pts, {
    required bool front,
    required Size size,
  }) {
    final totalPts = pts.length;
    for (int i = 0; i < totalPts - 1; i++) {
      final a = pts[i];
      final b = pts[i + 1];
      final zMid = (a.z + b.z) * 0.5;
      final isFront = zMid >= 0;
      if (isFront != front) continue;

      final pA = Offset(ox + a.x * s, oy + a.y * s);
      final pB = Offset(ox + b.x * s, oy + b.y * s);
      final frac = i / (totalPts - 1);
      final taper = math.pow(math.max(0.0, math.sin(math.pi * frac)), 0.65).toDouble();
      final r = (2.0 + 25.0 * taper) * (1 + 0.16 * zMid) * s;

      final hueT = ((pA.dx / size.width) - 0.2).clamp(0.0, 1.0);
      final glassTint = Color.lerp(
        const Color(0xFF73EDFF),
        DuvansiColors.glassPink,
        hueT,
      )!;

      // Soft cast shadow
      if (front) {
        canvas.drawLine(
          pA + Offset(3 * s, 14 * s),
          pB + Offset(3 * s, 14 * s),
          Paint()
            ..color = const Color(0xFF060B35).withValues(alpha: 0.26)
            ..strokeWidth = r * 1.1
            ..strokeCap = StrokeCap.round
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
        );
      }

      // Translucent glass core
      final alpha = front ? 0.72 : 0.44;
      canvas.drawLine(
        pA,
        pB,
        Paint()
          ..shader = ui.Gradient.linear(
            pA,
            pB,
            [
              glassTint.withValues(alpha: alpha),
              Color.lerp(glassTint, Colors.white, 0.28)!.withValues(alpha: alpha),
            ],
          )
          ..strokeWidth = r
          ..strokeCap = StrokeCap.round,
      );

      // Luminous specular rim
      if (r > 5) {
        canvas.drawLine(
          pA + Offset(-r * 0.14, -r * 0.18),
          pB + Offset(-r * 0.14, -r * 0.18),
          Paint()
            ..color = Colors.white.withValues(alpha: front ? 0.56 : 0.28)
            ..strokeWidth = r * 0.24
            ..strokeCap = StrokeCap.round,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_DuvansiIntroPainter old) => old.t != t || old.bg != bg;
}
