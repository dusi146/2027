import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

/// Precomputed dense calligraphy stroke matching `DUVANSI_chữ_ký_(2)-g9g8vc.html`.
class _CalliStroke {
  _CalliStroke({
    required this.points,
    required this.tangents,
    required this.widths,
    required this.length,
    required this.startAt,
    required this.t0,
    required this.dur,
  });

  final List<Offset> points;
  final List<Offset> tangents;
  final List<double> widths;
  final double length;
  final double startAt;
  final double t0;
  final double dur;

  int get n => points.length - 1;
}

/// Lazily computes the 7 exact calligraphy strokes once for silky 120fps rendering.
class _SignatureGeometry {
  _SignatureGeometry._();

  static const double writeDuration = 3.6;
  static const double liftGap = 0.065;

  static List<_CalliStroke>? _cache;
  static double _endTime = 4.2;

  static double get endTime {
    ensureLoaded();
    return _endTime;
  }

  static List<_CalliStroke> ensureLoaded() {
    if (_cache != null) return _cache!;
    final rawPaths = <Path>[
      // 0: D stem
      Path()
        ..moveTo(94, 108)
        ..cubicTo(90, 76, 120, 62, 118, 90)
        ..cubicTo(112, 138, 130, 214, 162, 276),
      // 1: D loop
      Path()
        ..moveTo(58, 140)
        ..cubicTo(80, 94, 160, 68, 206, 90)
        ..cubicTo(252, 114, 238, 180, 190, 216)
        ..cubicTo(150, 244, 94, 256, 82, 294)
        ..cubicTo(72, 328, 108, 348, 134, 328)
        ..cubicTo(158, 308, 142, 276, 112, 284),
      // 2: u
      Path()
        ..moveTo(194, 238)
        ..cubicTo(194, 262, 204, 290, 220, 280)
        ..cubicTo(236, 270, 238, 244, 244, 232)
        ..cubicTo(238, 260, 242, 290, 258, 282)
        ..cubicTo(270, 276, 276, 262, 286, 250),
      // 3: V
      Path()
        ..moveTo(254, 124)
        ..cubicTo(250, 86, 292, 78, 298, 112)
        ..cubicTo(306, 164, 318, 232, 338, 272)
        ..cubicTo(366, 226, 368, 160, 392, 112)
        ..cubicTo(412, 72, 456, 64, 458, 94)
        ..cubicTo(460, 120, 424, 126, 414, 104),
      // 4: a n
      Path()
        ..moveTo(402, 244)
        ..cubicTo(390, 226, 362, 244, 362, 266)
        ..cubicTo(364, 290, 392, 270, 402, 242)
        ..cubicTo(396, 264, 398, 284, 412, 276)
        ..cubicTo(424, 268, 428, 240, 440, 240)
        ..cubicTo(454, 240, 440, 272, 450, 278)
        ..cubicTo(460, 282, 470, 268, 478, 254),
      // 5: S
      Path()
        ..moveTo(578, 112)
        ..cubicTo(578, 80, 542, 74, 522, 96)
        ..cubicTo(500, 122, 512, 166, 546, 180)
        ..cubicTo(584, 196, 596, 228, 570, 256)
        ..cubicTo(546, 282, 496, 284, 492, 258)
        ..cubicTo(490, 238, 514, 234, 522, 248),
      // 6: i + underline flourish
      Path()
        ..moveTo(608, 232)
        ..cubicTo(602, 254, 600, 284, 616, 278)
        ..cubicTo(650, 262, 646, 328, 562, 342)
        ..cubicTo(460, 358, 340, 316, 242, 344)
        ..cubicTo(190, 358, 146, 378, 166, 390)
        ..cubicTo(192, 404, 252, 364, 336, 362)
        ..cubicTo(400, 360, 424, 378, 486, 356),
    ];

    double total = 0;
    final lengths = <double>[];
    final metrics = <ui.PathMetric>[];
    for (final path in rawPaths) {
      final m = path.computeMetrics().first;
      metrics.add(m);
      lengths.add(m.length);
      total += m.length;
    }

    final strokes = <_CalliStroke>[];
    double cursor = 0.22;
    double at = 0;

    for (var idx = 0; idx < metrics.length; idx++) {
      final metric = metrics[idx];
      final len = lengths[idx];
      final n = math.max(8, (len / 2.6).ceil());
      final pts = <Offset>[];
      for (var i = 0; i <= n; i++) {
        final pos = metric.getTangentForOffset(len * i / n)?.position ?? Offset.zero;
        pts.add(pos);
      }

      final tangents = <Offset>[];
      for (var i = 0; i <= n; i++) {
        final a = pts[math.max(0, i - 1)];
        final b = pts[math.min(n, i + 1)];
        final dx = b.dx - a.dx;
        final dy = b.dy - a.dy;
        final l = math.sqrt(dx * dx + dy * dy);
        tangents.add(l == 0 ? const Offset(1, 0) : Offset(dx / l, dy / l));
      }

      // Variable calligraphic nib width (exact formula from HTML)
      var w = tangents.map((t) {
        final pressure = math.max(0.0, t.dx * 0.3 + t.dy * 0.95);
        return 2.9 + 6.1 * pressure * pressure;
      }).toList();

      // Smooth 24 passes (equivalent visual smoothness at 2.6px step)
      for (var pass = 0; pass < 24; pass++) {
        final next = List<double>.filled(w.length, 0);
        for (var i = 0; i < w.length; i++) {
          final prev = i > 0 ? w[i - 1] : w[i];
          final aft = i < w.length - 1 ? w[i + 1] : w[i];
          next[i] = (prev + 2 * w[i] + aft) / 4;
        }
        w = next;
      }

      // Taper both ends smoothly
      for (var i = 0; i < w.length; i++) {
        final taper = math.min(1.0, math.min(0.22 + i / 12.0, 0.22 + (n - i) / 12.0));
        w[i] *= taper;
      }

      final dur = writeDuration * len / total;
      strokes.add(
        _CalliStroke(
          points: pts,
          tangents: tangents,
          widths: w,
          length: len,
          startAt: at,
          t0: cursor,
          dur: dur,
        ),
      );
      at += len;
      cursor += dur + liftGap;
    }

    _endTime = cursor;
    _cache = strokes;
    return strokes;
  }
}

/// Continuously animated, razor-sharp `DuVanSi` calligraphy signature painter.
/// Drives repaints directly through [elapsedListenable] with zero widget rebuilds
/// so the iridescent shimmer and ink flow stay locked at 120fps.
class DuvansiSignaturePainter extends CustomPainter {
  DuvansiSignaturePainter({
    required this.elapsedListenable,
    required this.alwaysComplete,
  }) : super(repaint: elapsedListenable);

  final ValueListenable<double> elapsedListenable;
  final bool alwaysComplete;

  static const double baseW = 720;
  static const double baseH = 440;

  @override
  void paint(Canvas canvas, Size size) {
    final elapsedSeconds = elapsedListenable.value;
    final strokes = _SignatureGeometry.ensureLoaded();
    final endTime = _SignatureGeometry.endTime;
    final t = alwaysComplete ? math.max(elapsedSeconds, endTime + 1.0) : elapsedSeconds;

    final sx = size.width / baseW;
    final sy = size.height / baseH;
    final scale = math.min(sx, sy);
    final ox = (size.width - baseW * scale) * 0.5 + 6 * scale;
    final oy = (size.height - baseH * scale) * 0.5;

    canvas.save();
    canvas.translate(ox, oy);
    canvas.scale(scale, scale);

    double written = 0;
    Offset? penTip;

    final visible = <_StrokeVis>[];
    for (final s in strokes) {
      final rawQ = alwaysComplete
          ? 1.0
          : ((t - s.t0) / s.dur).clamp(0.0, 1.0);
      final easeQ = 0.3 * rawQ + 0.7 * (0.5 - 0.5 * math.cos(math.pi * rawQ));
      if (rawQ > 0) written = s.startAt + s.length * easeQ;
      visible.add(_StrokeVis(s, rawQ, (s.n * easeQ).round()));
    }

    final headS = written + math.max(0.0, t - endTime) * 900;
    final sh = ((t * 95) % 620) - 310;

    final gradPaint = Paint()
      ..isAntiAlias = true
      ..style = PaintingStyle.fill
      ..shader = ui.Gradient.linear(
        Offset(30 + sh, 60),
        Offset(660 + sh, 400),
        const [
          Color(0xFFEAFCFF),
          Color(0xFF8FE9FF),
          Color(0xFFD9CCFF),
          Color(0xFFFFA8DD),
          Color(0xFFFFF1CF),
        ],
        const [0.0, 0.25, 0.5, 0.75, 1.0],
      );

    final specPaint = Paint()
      ..isAntiAlias = true
      ..style = PaintingStyle.fill
      ..color = Colors.white.withValues(alpha: 0.92);

    final shadowPaint = Paint()
      ..isAntiAlias = true
      ..style = PaintingStyle.fill
      ..color = const Color(0xFF040846).withValues(alpha: 0.34)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9);

    // Subtle soft drop shadow pass for crisp depth on any header background
    final shadowPath = Path();
    for (final v in visible) {
      if (v.q <= 0) continue;
      _appendStrokePath(shadowPath, v.s, v.count, 1.05, 0, headS, t, dyShift: 7);
    }
    final dotRaw = alwaysComplete ? 1.0 : ((t - endTime) / 0.3).clamp(0.0, 1.0);
    if (dotRaw > 0) {
      final r = 9.0 * (dotRaw + math.sin(dotRaw * math.pi) * 0.45);
      shadowPath.addOval(Rect.fromCircle(center: const Offset(614, 209), radius: r));
    }
    canvas.drawPath(shadowPath, shadowPaint);

    // Pass 1: Iridescent liquid ink body
    final mainPath = Path();
    for (final v in visible) {
      if (v.q <= 0) continue;
      final tip = _appendStrokePath(mainPath, v.s, v.count, 1.0, 0.0, headS, t);
      if (v.q < 1.0) penTip = tip;
    }
    if (dotRaw > 0) {
      final r = 9.0 * (dotRaw + math.sin(dotRaw * math.pi) * 0.45);
      mainPath.addOval(Rect.fromCircle(center: const Offset(614, 202), radius: r));
    }
    canvas.drawPath(mainPath, gradPaint);

    // Pass 2: Crisp glossy white specular highlight
    final specPath = Path();
    for (final v in visible) {
      if (v.q <= 0) continue;
      _appendStrokePath(specPath, v.s, v.count, 0.34, 0.32, headS, t);
    }
    if (dotRaw > 0) {
      final r = 9.0 * 0.34 * (dotRaw + math.sin(dotRaw * math.pi) * 0.45);
      specPath.addOval(
        Rect.fromCircle(
          center: Offset(614 - 9 * 0.32, 202 - 9 * 0.32),
          radius: r,
        ),
      );
    }
    canvas.drawPath(specPath, specPaint);

    // Glowing cyan pen nib spark while actively writing
    if (penTip != null) {
      canvas.drawCircle(
        penTip,
        16,
        Paint()
          ..color = const Color(0xFF8FE9FF).withValues(alpha: 0.72)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12),
      );
      canvas.drawCircle(penTip, 6.2, Paint()..color = Colors.white);
    }

    canvas.restore();
  }

  Offset _appendStrokePath(
    Path path,
    _CalliStroke s,
    int count,
    double sizeMul,
    double offMul,
    double headS,
    double t, {
    double dyShift = 0,
  }) {
    final safeCount = count.clamp(0, s.n);
    final sideA = <Offset>[];
    final sideB = <Offset>[];
    Offset lastCenter = Offset.zero;
    double lastR = 1;

    for (var i = 0; i <= safeCount; i++) {
      final at = s.startAt + s.length * i / s.n;
      final age = math.max(0.0, headS - at);
      final wriggle = math.sin(at * 0.05 - t * 7.0) * (9.5 * math.exp(-age / 150.0)) +
          math.sin(at * 0.018 - t * 2.2) * 1.45;

      final tg = s.tangents[i];
      final w = s.widths[i];
      final r = w * sizeMul;
      final px = s.points[i].dx - tg.dy * wriggle - w * offMul;
      final py = s.points[i].dy + tg.dx * wriggle - w * offMul + dyShift;
      final nx = -tg.dy * r;
      final ny = tg.dx * r;

      sideA.add(Offset(px + nx, py + ny));
      sideB.add(Offset(px - nx, py - ny));
      lastCenter = Offset(px, py);
      lastR = r;
    }

    if (sideA.isNotEmpty) {
      path.moveTo(sideA.first.dx, sideA.first.dy);
      for (var i = 1; i < sideA.length; i++) {
        path.lineTo(sideA[i].dx, sideA[i].dy);
      }
      for (var i = sideB.length - 1; i >= 0; i--) {
        path.lineTo(sideB[i].dx, sideB[i].dy);
      }
      path.close();

      // Round end caps cleanly
      final first = Offset(
        (sideA.first.dx + sideB.first.dx) * 0.5,
        (sideA.first.dy + sideB.first.dy) * 0.5,
      );
      path.addOval(Rect.fromCircle(center: first, radius: s.widths.first * sizeMul));
      path.addOval(Rect.fromCircle(center: lastCenter, radius: lastR));
    }

    return lastCenter;
  }

  @override
  bool shouldRepaint(DuvansiSignaturePainter old) =>
      old.elapsedListenable != elapsedListenable || old.alwaysComplete != alwaysComplete;
}

class _StrokeVis {
  const _StrokeVis(this.s, this.q, this.count);
  final _CalliStroke s;
  final double q;
  final int count;
}

/// Exposes the signature end time so parent overlay knows exactly when to fly to header.
double get duvansiSignatureEndTime => _SignatureGeometry.endTime;
