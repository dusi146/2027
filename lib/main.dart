import 'dart:math' as math;
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'screens/home_shell.dart';
import 'services/journal_repository.dart';
import 'theme/duvansi_theme.dart';
import 'widgets/duvansi_signature.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
    ),
  );
  runApp(const DuvansiApp());
}

class DuvansiApp extends StatefulWidget {
  const DuvansiApp({super.key});

  @override
  State<DuvansiApp> createState() => _DuvansiAppState();
}

class _DuvansiAppState extends State<DuvansiApp> with TickerProviderStateMixin {
  final JournalRepository _repository = JournalRepository();
  final ValueNotifier<double> _elapsed = ValueNotifier<double>(0.0);

  late final Ticker _clockTicker;
  bool _docked = false;
  bool _permsAsked = false;

  late final AnimationController _dockCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1050),
  );

  @override
  void initState() {
    super.initState();
    _repository.init();

    // Drives only the signature canvas repaint at 120fps — ZERO widget tree rebuilds!
    _clockTicker = createTicker((dur) {
      if (!mounted) return;
      final secs = dur.inMicroseconds / 1e6;
      _elapsed.value = secs;
      if (!_docked && secs >= duvansiSignatureEndTime + 0.95) {
        _enterHome();
      }
    });
    _clockTicker.start();
  }

  @override
  void dispose() {
    _clockTicker.dispose();
    _dockCtrl.dispose();
    _elapsed.dispose();
    _repository.dispose();
    super.dispose();
  }

  void _enterHome() {
    if (_docked) return;
    setState(() => _docked = true);
    _dockCtrl.forward().whenComplete(() {
      if (!mounted) return;
      if (!_permsAsked) {
        _permsAsked = true;
        _repository.requestAllPermissionsOnce();
      }
    });
  }

  void _replayIntro() {
    _dockCtrl.reset();
    _clockTicker.stop();
    _elapsed.value = 0;
    setState(() => _docked = false);
    _clockTicker.start();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _repository,
      builder: (context, _) {
        final vibe = DuvansiVibe.byId(_repository.profile.vibeId);
        return MaterialApp(
          title: 'DUVANSI',
          debugShowCheckedModeBanner: false,
          theme: DuvansiTheme.light(vibe: vibe),
          darkTheme: DuvansiTheme.dark(vibe: vibe),
          themeMode: _repository.settings.themeMode,
          home: _SignatureStage(
            repository: _repository,
            elapsed: _elapsed,
            dockCtrl: _dockCtrl,
            docked: _docked,
            onSkip: _enterHome,
            onReplay: _replayIntro,
          ),
        );
      },
    );
  }
}

/// Hosts HomeShell underneath the persistent living `DuVanSi` calligraphy signature.
/// The signature writes itself at center, flies smoothly into the Home header slot,
/// and keeps shimmering & flowing continuously at locked 120fps.
class _SignatureStage extends StatelessWidget {
  const _SignatureStage({
    required this.repository,
    required this.elapsed,
    required this.dockCtrl,
    required this.docked,
    required this.onSkip,
    required this.onReplay,
  });

  final JournalRepository repository;
  final ValueNotifier<double> elapsed;
  final AnimationController dockCtrl;
  final bool docked;
  final VoidCallback onSkip;
  final VoidCallback onReplay;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final topPad = MediaQuery.paddingOf(context).top;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? DuvansiColors.royalBlueDark : DuvansiColors.royalBlue;

    // Exact start (centered large) and target (Home header top-left slot)
    final startW = math.min(size.width * 0.96, 600.0);
    final startH = startW * (440 / 720);
    final startRect = Rect.fromCenter(
      center: Offset(size.width * 0.5, size.height * 0.45),
      width: startW,
      height: startH,
    );

    final targetRect = Rect.fromLTWH(18, topPad + 12, 150, 62);

    return Stack(
      fit: StackFit.expand,
      children: [
        // 1. Real Home app underneath (revealed by circular clip-path!)
        AnimatedBuilder(
          animation: dockCtrl,
          builder: (context, child) {
            final p = DuvansiMotion.reveal.transform(dockCtrl.value);
            return ClipPath(
              clipper: _IntroRevealClipper(progress: p),
              child: child,
            );
          },
          child: HomeShell(
            repository: repository,
            onReplayIntro: onReplay,
            headerSignatureSlot: RepaintBoundary(
              child: AnimatedBuilder(
                animation: dockCtrl,
                builder: (_, _) => dockCtrl.value >= 0.99
                    ? CustomPaint(
                        painter: DuvansiSignaturePainter(
                          elapsedListenable: elapsed,
                          alwaysComplete: true,
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
            ),
          ),
        ),

        // 2. Cobalt glow backdrop during intro (fades/reveals away)
        AnimatedBuilder(
          animation: dockCtrl,
          builder: (context, _) {
            if (dockCtrl.value >= 0.99) return const SizedBox.shrink();
            final p = DuvansiMotion.reveal.transform(dockCtrl.value);
            return IgnorePointer(
              ignoring: docked,
              child: Opacity(
                opacity: (1.0 - p).clamp(0.0, 1.0),
                child: GestureDetector(
                  onTap: onSkip,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: bg,
                      gradient: RadialGradient(
                        center: const Alignment(0.95, -0.78),
                        radius: 1.05,
                        colors: [
                          DuvansiColors.violet.withValues(alpha: 0.78),
                          bg,
                        ],
                      ),
                    ),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: RadialGradient(
                              center: const Alignment(-0.95, 0.56),
                              radius: 1.0,
                              colors: [
                                DuvansiColors.electricBlue.withValues(alpha: 0.58),
                                Colors.transparent,
                              ],
                            ),
                          ),
                        ),
                        Positioned(
                          bottom: MediaQuery.paddingOf(context).bottom + 30,
                          left: 0,
                          right: 0,
                          child: ValueListenableBuilder<double>(
                            valueListenable: elapsed,
                            builder: (_, secs, _) => Opacity(
                              opacity: (secs > 0.5 ? 0.55 : 0.0) * (1.0 - p),
                              child: const Center(
                                child: Text(
                                  'Chạm để bỏ qua',
                                  style: TextStyle(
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
                    ),
                  ),
                ),
              ),
            );
          },
        ),

        // 3. Flying persistent DuVanSi signature (center -> top-left header slot!)
        AnimatedBuilder(
          animation: dockCtrl,
          builder: (context, _) {
            if (dockCtrl.value >= 0.99) return const SizedBox.shrink();
            final p = DuvansiMotion.reveal.transform(dockCtrl.value);
            final rect = Rect.lerp(startRect, targetRect, p)!;
            return Positioned.fromRect(
              rect: rect,
              child: IgnorePointer(
                child: RepaintBoundary(
                  child: CustomPaint(
                    painter: DuvansiSignaturePainter(
                      elapsedListenable: elapsed,
                      alwaysComplete: p > 0.02,
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

class _IntroRevealClipper extends CustomClipper<Path> {
  _IntroRevealClipper({required this.progress});
  final double progress;

  @override
  Path getClip(Size size) {
    final center = Offset(size.width * 0.5, size.height * 0.45);
    final maxR = math.sqrt(size.width * size.width + size.height * size.height);
    return Path()..addOval(Rect.fromCircle(center: center, radius: maxR * progress));
  }

  @override
  bool shouldReclip(_IntroRevealClipper old) => old.progress != progress;
}
