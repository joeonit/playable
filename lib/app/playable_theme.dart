import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class PlayableTheme {
  static const Color ink = Color(0xFF0E1726);
  static const Color ember = Color(0xFFFFB454);
  static const Color tide = Color(0xFF39C6B8);
  static const Color shell = Color(0xFFF7F4EE);
  static const Color shadow = Color(0xFF1B1F2A);

  // Dark palette — tuned for video playback contexts where a bright UI is
  // jarring before and after content. Kept in the same accent family as the
  // light theme so logos/thumbnails render identically.
  static const Color _darkSurface = Color(0xFF10141C);
  static const Color _darkSurfaceHi = Color(0xFF161B27);
  static const Color _darkSurfaceOutline = Color(0xFF232A3A);
  static const Color _darkOnSurface = Color(0xFFE8ECF4);
  static const Color _darkOnSurfaceMuted = Color(0xFFA5B0C4);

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

    final textTheme = _plexTextTheme(base.textTheme);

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

  static ThemeData dark() {
    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: const ColorScheme(
        brightness: Brightness.dark,
        primary: tide,
        onPrimary: ink,
        secondary: ember,
        onSecondary: ink,
        error: Color(0xFFF2B8B5),
        onError: ink,
        surface: _darkSurface,
        onSurface: _darkOnSurface,
        surfaceContainerHighest: _darkSurfaceHi,
        outline: _darkSurfaceOutline,
        onSurfaceVariant: _darkOnSurfaceMuted,
      ),
      scaffoldBackgroundColor: _darkSurface,
    );

    final textTheme = _plexTextTheme(base.textTheme);

    return base.copyWith(
      textTheme: textTheme,
      cardTheme: CardThemeData(
        elevation: 0,
        margin: EdgeInsets.zero,
        color: _darkSurfaceHi,
        shape: RoundedRectangleBorder(
          borderRadius: const BorderRadius.all(Radius.circular(22)),
          side: BorderSide(color: _darkSurfaceOutline.withValues(alpha: 0.6)),
        ),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        foregroundColor: _darkOnSurface,
      ),
      chipTheme: base.chipTheme.copyWith(
        backgroundColor: _darkSurfaceHi,
        selectedColor: tide.withValues(alpha: 0.22),
        side: BorderSide(color: _darkSurfaceOutline.withValues(alpha: 0.7)),
        labelStyle: GoogleFonts.ibmPlexSans(color: _darkOnSurface),
        secondaryLabelStyle: GoogleFonts.ibmPlexSans(color: _darkOnSurface),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: _darkSurfaceHi,
        hintStyle: GoogleFonts.ibmPlexSans(color: _darkOnSurfaceMuted),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: _darkSurfaceOutline.withValues(alpha: 0.8)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: _darkSurfaceOutline.withValues(alpha: 0.8)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: const BorderSide(color: tide, width: 1.4),
        ),
      ),
      navigationBarTheme: base.navigationBarTheme.copyWith(
        backgroundColor: _darkSurfaceHi,
        indicatorColor: tide.withValues(alpha: 0.22),
        labelTextStyle: WidgetStateProperty.all(
          GoogleFonts.ibmPlexSans(
            fontWeight: FontWeight.w600,
            color: _darkOnSurface,
          ),
        ),
      ),
      listTileTheme: const ListTileThemeData(
        iconColor: _darkOnSurfaceMuted,
        textColor: _darkOnSurface,
      ),
      dividerColor: _darkSurfaceOutline,
      snackBarTheme: const SnackBarThemeData(
        backgroundColor: _darkSurfaceHi,
        contentTextStyle: TextStyle(color: _darkOnSurface),
        behavior: SnackBarBehavior.floating,
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: tide,
        foregroundColor: ink,
      ),
    );
  }

  static TextTheme _plexTextTheme(TextTheme base) {
    return GoogleFonts.spaceGroteskTextTheme(base).copyWith(
      bodyMedium: GoogleFonts.ibmPlexSans(textStyle: base.bodyMedium),
      bodyLarge: GoogleFonts.ibmPlexSans(textStyle: base.bodyLarge),
      bodySmall: GoogleFonts.ibmPlexSans(textStyle: base.bodySmall),
      labelLarge: GoogleFonts.ibmPlexSans(textStyle: base.labelLarge),
      labelMedium: GoogleFonts.ibmPlexSans(textStyle: base.labelMedium),
      labelSmall: GoogleFonts.ibmPlexSans(textStyle: base.labelSmall),
    );
  }
}
