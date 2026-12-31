import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'screens/home_shell.dart';
import 'screens/intro_screen.dart';
import 'screens/onboarding_screen.dart';
import 'services/journal_repository.dart';
import 'theme/duvansi_theme.dart';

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

enum _AppStage { intro, onboarding, home, replayIntro }

class DuvansiApp extends StatefulWidget {
  const DuvansiApp({super.key});

  @override
  State<DuvansiApp> createState() => _DuvansiAppState();
}

class _DuvansiAppState extends State<DuvansiApp> {
  final JournalRepository _repository = JournalRepository();
  _AppStage _stage = _AppStage.intro;

  @override
  void initState() {
    super.initState();
    _repository.init();
  }

  @override
  void dispose() {
    _repository.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _repository,
      builder: (context, _) {
        final vibe = DuvansiVibe.byId(_repository.profile?.vibeId ?? 'ocean');
        return MaterialApp(
          title: 'DUVANSI',
          debugShowCheckedModeBanner: false,
          theme: DuvansiTheme.light(vibe: vibe),
          darkTheme: DuvansiTheme.dark(vibe: vibe),
          themeMode: _repository.settings.themeMode,
          home: AnimatedSwitcher(
            duration: const Duration(milliseconds: 680),
            switchInCurve: DuvansiMotion.reveal,
            switchOutCurve: Curves.easeIn,
            transitionBuilder: (child, animation) => FadeTransition(
              opacity: animation,
              child: child,
            ),
            child: switch (_stage) {
              _AppStage.intro => DuvansiIntroScreen(
                  key: const ValueKey('intro'),
                  onFinished: () {
                    setState(() {
                      _stage = _repository.hasOnboarded
                          ? _AppStage.home
                          : _AppStage.onboarding;
                    });
                  },
                ),
              _AppStage.replayIntro => DuvansiIntroScreen(
                  key: const ValueKey('replay'),
                  isReplay: true,
                  onFinished: () => setState(() => _stage = _AppStage.home),
                ),
              _AppStage.onboarding => OnboardingScreen(
                  key: const ValueKey('onboarding'),
                  repository: _repository,
                  onComplete: () => setState(() => _stage = _AppStage.home),
                ),
              _AppStage.home => HomeShell(
                  key: const ValueKey('home'),
                  repository: _repository,
                  onReplayIntro: () => setState(() => _stage = _AppStage.replayIntro),
                ),
            },
          ),
        );
      },
    );
  }
}
