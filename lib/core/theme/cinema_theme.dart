import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class CinemaColors {
  CinemaColors._();

  static const Color bg = Color(0xFF08090D);
  static const Color surface = Color(0xFF0F1219);
  static const Color panel = Color(0xFF141822);
  static const Color card = Color(0xFF191E2B);
  static const Color elevated = Color(0xFF22293A);
  static const Color border = Color(0x14FFFFFF);
  static const Color borderStrong = Color(0x26FFFFFF);
  static const Color accent = Color(0xFFE11D48);
  static const Color accentHover = Color(0xFFF43F5E);
  static const Color gold = Color(0xFFF59E0B);
  static const Color emerald = Color(0xFF10B981);
  static const Color sky = Color(0xFF38BDF8);
  static const Color textPrimary = Color(0xFFF4F4F5);
  static const Color textSecondary = Color(0xFFA1A1AA);
  static const Color textMuted = Color(0xFF71717A);
}

class CinemaTheme {
  CinemaTheme._();

  static ThemeData buildDarkTheme() {
    final base = ThemeData.dark(useMaterial3: true);
    final textTheme = GoogleFonts.cairoTextTheme(base.textTheme).apply(
      bodyColor: CinemaColors.textPrimary,
      displayColor: CinemaColors.textPrimary,
    );

    return base.copyWith(
      scaffoldBackgroundColor: CinemaColors.bg,
      canvasColor: CinemaColors.surface,
      cardColor: CinemaColors.card,
      dividerColor: CinemaColors.border,
      colorScheme: const ColorScheme.dark(
        primary: CinemaColors.accent,
        secondary: CinemaColors.gold,
        surface: CinemaColors.surface,
        error: Color(0xFFEF4444),
        onPrimary: Colors.white,
        onSecondary: Colors.black,
        onSurface: CinemaColors.textPrimary,
      ),
      textTheme: textTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: CinemaColors.surface,
        foregroundColor: CinemaColors.textPrimary,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.w800,
          color: CinemaColors.textPrimary,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: CinemaColors.bg,
        hintStyle: const TextStyle(color: CinemaColors.textMuted, fontSize: 13),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: CinemaColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: CinemaColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: CinemaColors.accent, width: 1.4),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: CinemaColors.accent,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: CinemaColors.textPrimary,
          side: const BorderSide(color: CinemaColors.borderStrong),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: CinemaColors.panel,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: CinemaColors.borderStrong),
        ),
      ),
      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: CinemaColors.surface,
        selectedItemColor: CinemaColors.accent,
        unselectedItemColor: CinemaColors.textSecondary,
        type: BottomNavigationBarType.fixed,
        elevation: 8,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: CinemaColors.panel,
        contentTextStyle: textTheme.bodySmall?.copyWith(
          color: Colors.white,
          fontWeight: FontWeight.w600,
        ),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: CinemaColors.borderStrong),
        ),
      ),
    );
  }
}
