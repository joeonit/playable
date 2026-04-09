import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class PlayableTheme {
  static const Color ink = Color(0xFF0E1726);
  static const Color ember = Color(0xFFFFB454);
  static const Color tide = Color(0xFF39C6B8);
  static const Color shell = Color(0xFFF7F4EE);
  static const Color shadow = Color(0xFF1B1F2A);

  static ThemeData light() {
    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: const ColorScheme(
        brightness: Brightness.light,
        primary: ink,
        onPrimary: Colors.white,
        secondary: ember,
        onSecondary: shadow,
        error: Color(0xFFB3261E),
        onError: Colors.white,
        surface: shell,
        onSurface: shadow,
      ),
      scaffoldBackgroundColor: const Color(0xFFF6F2EA),
    );

    final textTheme = GoogleFonts.spaceGroteskTextTheme(base.textTheme)
        .copyWith(
          bodyMedium: GoogleFonts.ibmPlexSans(
            textStyle: base.textTheme.bodyMedium,
          ),
          bodyLarge: GoogleFonts.ibmPlexSans(
            textStyle: base.textTheme.bodyLarge,
          ),
          bodySmall: GoogleFonts.ibmPlexSans(
            textStyle: base.textTheme.bodySmall,
          ),
          labelLarge: GoogleFonts.ibmPlexSans(
            textStyle: base.textTheme.labelLarge,
          ),
          labelMedium: GoogleFonts.ibmPlexSans(
            textStyle: base.textTheme.labelMedium,
          ),
          labelSmall: GoogleFonts.ibmPlexSans(
            textStyle: base.textTheme.labelSmall,
          ),
        );

    return base.copyWith(
      textTheme: textTheme,
      cardTheme: const CardThemeData(
        elevation: 0,
        margin: EdgeInsets.zero,
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(24)),
        ),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        foregroundColor: ink,
      ),
      chipTheme: base.chipTheme.copyWith(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(20),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(20),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(20),
          borderSide: const BorderSide(color: tide, width: 1.4),
        ),
      ),
      navigationBarTheme: base.navigationBarTheme.copyWith(
        backgroundColor: Colors.white,
        indicatorColor: ember.withValues(alpha: 0.18),
        labelTextStyle: WidgetStateProperty.all(
          GoogleFonts.ibmPlexSans(fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}
