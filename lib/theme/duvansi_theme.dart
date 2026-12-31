import 'package:material_ui/material_ui.dart';

class DuvansiColors {
  DuvansiColors._();

  // Brand palette lifted directly from duvansi-intro-v2m2t1.html
  static const Color royalBlue = Color(0xFF1D2FD1);
  static const Color royalBlueDark = Color(0xFF121C8C);
  static const Color electricBlue = Color(0xFF00A8FF);
  static const Color violet = Color(0xFF8445FF);
  static const Color litCyan = Color(0xFF8FF0FF);
  static const Color glassPink = Color(0xFFFFA1E6);

  // Light surfaces
  static const Color sheetLight = Color(0xFFF3F4FD);
  static const Color cardLight = Color(0xFFFFFFFF);
  static const Color cardMutedLight = Color(0xFFE8EAFA);
  static const Color textLight = Color(0xFF11163F);
  static const Color textMutedLight = Color(0xFF5D638E);
  static const Color borderLight = Color(0xFFE0E3F6);

  // Dark surfaces
  static const Color sheetDark = Color(0xFF0B0E26);
  static const Color cardDark = Color(0xFF191D42);
  static const Color cardMutedDark = Color(0xFF232856);
  static const Color textDark = Color(0xFFEEF0FF);
  static const Color textMutedDark = Color(0xFF9EA4CF);
  static const Color borderDark = Color(0xFF282E61);

  // Semantic accents
  static const Color mint = Color(0xFF19D39E);
  static const Color amber = Color(0xFFFFB547);
  static const Color coral = Color(0xFFFF5E8A);

  static LinearGradient heroGradient({Color? a, Color? b}) => LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [a ?? electricBlue, b ?? violet],
      );

  static const LinearGradient brandHeaderGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF1D2FD1), Color(0xFF3936E8), Color(0xFF6B42FF)],
  );
}

class DuvansiVibe {
  const DuvansiVibe({
    required this.id,
    required this.label,
    required this.primary,
    required this.secondary,
  });

  final String id;
  final String label;
  final Color primary;
  final Color secondary;

  static const List<DuvansiVibe> all = [
    DuvansiVibe(
      id: 'ocean',
      label: 'Neon Blue',
      primary: Color(0xFF00A8FF),
      secondary: Color(0xFF8445FF),
    ),
    DuvansiVibe(
      id: 'sunset',
      label: 'Sunset Pop',
      primary: Color(0xFFFF5E8A),
      secondary: Color(0xFFFFB547),
    ),
    DuvansiVibe(
      id: 'mint',
      label: 'Mint Fresh',
      primary: Color(0xFF00D2A8),
      secondary: Color(0xFF1D8AFF),
    ),
    DuvansiVibe(
      id: 'cyber',
      label: 'Berry Pulse',
      primary: Color(0xFF9B4DFF),
      secondary: Color(0xFFFF6EC7),
    ),
  ];

  static DuvansiVibe byId(String id) =>
      all.firstWhere((v) => v.id == id, orElse: () => all.first);
}

class DuvansiMotion {
  DuvansiMotion._();

  static const Curve reveal = Cubic(0.76, 0, 0.24, 1);
  static const Curve springOut = Cubic(0.16, 1, 0.3, 1);
  static const Curve snappy = Cubic(0.22, 1, 0.36, 1);
  static const Duration fast = Duration(milliseconds: 220);
  static const Duration normal = Duration(milliseconds: 380);
  static const Duration slow = Duration(milliseconds: 620);
}

class DuvansiRadii {
  DuvansiRadii._();

  static const double sm = 14;
  static const double md = 20;
  static const double lg = 26;
  static const double xl = 32;
  static const double pill = 999;
}

class DuvansiTheme {
  DuvansiTheme._();

  static ThemeData light({DuvansiVibe? vibe}) {
    final accent = vibe?.primary ?? DuvansiColors.electricBlue;
    const textColor = DuvansiColors.textLight;
    const muted = DuvansiColors.textMutedLight;

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      fontFamily: 'BeVietnamPro',
      scaffoldBackgroundColor: DuvansiColors.sheetLight,
      colorScheme: ColorScheme.light(
        primary: DuvansiColors.royalBlue,
        secondary: accent,
        tertiary: DuvansiColors.violet,
        surface: DuvansiColors.cardLight,
        onPrimary: Colors.white,
        onSurface: textColor,
      ),
      textTheme: _textTheme(textColor, muted),
      cardTheme: CardThemeData(
        color: DuvansiColors.cardLight,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(DuvansiRadii.lg),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: DuvansiColors.cardMutedLight,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(DuvansiRadii.md),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(DuvansiRadii.md),
          borderSide: BorderSide(color: accent, width: 2),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: DuvansiColors.textLight,
        contentTextStyle: const TextStyle(
          fontFamily: 'BeVietnamPro',
          color: Colors.white,
          fontWeight: FontWeight.w500,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(DuvansiRadii.pill),
        ),
      ),
    );
  }

  static ThemeData dark({DuvansiVibe? vibe}) {
    final accent = vibe?.primary ?? DuvansiColors.electricBlue;
    const textColor = DuvansiColors.textDark;
    const muted = DuvansiColors.textMutedDark;

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      fontFamily: 'BeVietnamPro',
      scaffoldBackgroundColor: DuvansiColors.sheetDark,
      colorScheme: ColorScheme.dark(
        primary: DuvansiColors.royalBlueDark,
        secondary: accent,
        tertiary: DuvansiColors.violet,
        surface: DuvansiColors.cardDark,
        onPrimary: Colors.white,
        onSurface: textColor,
      ),
      textTheme: _textTheme(textColor, muted),
      cardTheme: CardThemeData(
        color: DuvansiColors.cardDark,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(DuvansiRadii.lg),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: DuvansiColors.cardMutedDark,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(DuvansiRadii.md),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(DuvansiRadii.md),
          borderSide: BorderSide(color: accent, width: 2),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: DuvansiColors.cardMutedDark,
        contentTextStyle: const TextStyle(
          fontFamily: 'BeVietnamPro',
          color: Colors.white,
          fontWeight: FontWeight.w500,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(DuvansiRadii.pill),
        ),
      ),
    );
  }

  static TextTheme _textTheme(Color primary, Color muted) => TextTheme(
        displaySmall: TextStyle(
          fontFamily: 'Unbounded',
          fontSize: 28,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.4,
          color: primary,
        ),
        headlineMedium: TextStyle(
          fontFamily: 'Unbounded',
          fontSize: 22,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.2,
          color: primary,
        ),
        headlineSmall: TextStyle(
          fontFamily: 'Unbounded',
          fontSize: 18,
          fontWeight: FontWeight.w500,
          color: primary,
        ),
        titleLarge: TextStyle(
          fontFamily: 'BeVietnamPro',
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: primary,
        ),
        titleMedium: TextStyle(
          fontFamily: 'BeVietnamPro',
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: primary,
        ),
        bodyLarge: TextStyle(
          fontFamily: 'BeVietnamPro',
          fontSize: 15,
          fontWeight: FontWeight.w500,
          color: primary,
        ),
        bodyMedium: TextStyle(
          fontFamily: 'BeVietnamPro',
          fontSize: 13.5,
          fontWeight: FontWeight.w400,
          color: muted,
        ),
        labelLarge: TextStyle(
          fontFamily: 'BeVietnamPro',
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: primary,
        ),
        labelSmall: TextStyle(
          fontFamily: 'BeVietnamPro',
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          color: muted,
        ),
      );
}
