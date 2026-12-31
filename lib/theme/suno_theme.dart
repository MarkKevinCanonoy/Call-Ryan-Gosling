import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

/// Exact visual tokens from Suno DESIGN.md (single source of truth for UI).
class SunoTokens {
  SunoTokens._();

  // Brand & Accent
  static const Color primary = Color(0xFFF7F4EF);
  static const Color onPrimary = Color(0xFF101012);
  static const Color accentPink = Color(0xFFFD429C);
  static const Color auraPink = Color(0xFFE64468);
  static const Color auraOrange = Color(0xFFE66121);
  static const Color premierPink = Color(0xFFFD9FCB);
  static const Color platinumIce = Color(0xFFEAF5F5);
  static const Color accentGreen = Color(0xFF02D95C);

  // Surfaces
  static const Color canvas = Color(0xFF101012);
  static const Color surfaceBlack = Color(0xFF000000);
  static const Color surface = Color(0xFF252529);
  static const Color surfacePlan = Color(0xFF19191B);
  static const Color surfacePlanPremier = Color(0xFF171116);
  static const Color surfaceControl = Color(0xFF1C1C1F);
  static const Color surfaceRowGroup = Color(0xFF1C1B1D);
  static const Color surfaceRaised = Color(0xFF313032);
  static const Color surfaceWhite = Color(0xFFFFFFFF);

  // Semantic Washes
  static const Color tagGreen = Color(0xFF183526);
  static const Color tagPink = Color(0xFF421E32);

  // Hairlines
  static const Color hairline = Color(0xFF303032);
  static const Color hairlineSoft = Color(0x14FFFFFF); // rgba(255,255,255,0.08)
  static const Color hairlineStrong = Color(0x29FFFFFF); // rgba(255,255,255,0.16)

  // Text
  static const Color ink = Color(0xFFF7F4EF);
  static const Color inkBright = Color(0xFFFCFBF9);
  static const Color inkSoft = Color(0xFFC2C2C1);
  static const Color inkMuted = Color(0xFFA3A3A3);

  // Radii
  static const double rXs = 4;
  static const double rSm = 6;
  static const double rMd = 12;
  static const double rLg = 16;
  static const double rXl = 20;
  static const double rXxl = 24;
  static const double rFull = 9999;

  // Gradients
  static const LinearGradient createGradient = LinearGradient(
    colors: [auraPink, auraOrange],
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
  );

  static Color parseHexColor(String? hex, {Color fallback = auraPink}) {
    if (hex == null || hex.trim().isEmpty) return fallback;
    final clean = hex.trim().replaceFirst('#', '');
    if (clean.length == 6) {
      final val = int.tryParse('FF$clean', radix: 16);
      if (val != null) return Color(val);
    } else if (clean.length == 8) {
      final val = int.tryParse(clean, radix: 16);
      if (val != null) return Color(val);
    }
    return fallback;
  }

  // Typography helpers (Instrument Serif + Inter Tight + JetBrains Mono)
  static TextStyle displaySerif({
    double fontSize = 40,
    Color color = inkBright,
    double height = 1.02,
  }) {
    return GoogleFonts.instrumentSerif(
      fontSize: fontSize,
      fontWeight: FontWeight.w400,
      height: height,
      letterSpacing: -0.9,
      color: color,
    );
  }

  static TextStyle sans({
    double fontSize = 15,
    FontWeight fontWeight = FontWeight.w400,
    Color color = ink,
    double? height,
    double letterSpacing = 0,
  }) {
    return GoogleFonts.interTight(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      height: height,
      letterSpacing: letterSpacing,
    );
  }

  static TextStyle mono({
    double fontSize = 12,
    FontWeight fontWeight = FontWeight.w500,
    Color color = inkSoft,
    double? height,
  }) {
    return GoogleFonts.jetBrainsMono(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      height: height,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
  }

  static ThemeData buildTheme() {
    final baseText = GoogleFonts.interTightTextTheme(
      ThemeData.dark().textTheme,
    ).apply(
      bodyColor: ink,
      displayColor: inkBright,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: canvas,
      canvasColor: canvas,
      colorScheme: const ColorScheme.dark(
        primary: primary,
        onPrimary: onPrimary,
        secondary: auraPink,
        onSecondary: surfaceWhite,
        surface: surfacePlan,
        onSurface: ink,
        error: accentPink,
      ),
      textTheme: baseText,
      splashColor: const Color(0x1FF7F4EF),
      highlightColor: const Color(0x12F7F4EF),
      dividerColor: hairlineSoft,
      snackBarTheme: SnackBarThemeData(
        backgroundColor: surfaceControl,
        contentTextStyle: sans(fontSize: 14, color: inkBright),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(rLg),
          side: const BorderSide(color: hairlineStrong),
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}
