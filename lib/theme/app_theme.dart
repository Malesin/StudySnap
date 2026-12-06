import 'package:flutter/material.dart';

/// Palet Warna dan Konfigurasi Tema StudySnap (Academic-Tech Clean UI)
class StudySnapColors {
  static const Color bgLight = Color(0xFFF6F8FC);
  static const Color surfaceWhite = Color(0xFFFFFFFF);
  static const Color primary = Color(0xFF3B59F2);
  static const Color primaryLight = Color(0xFF5672FF);
  static const Color primaryTint = Color(0xFFEEF2FF);
  static const Color primarySoftBorder = Color(0xFFC7D2FE);

  static const Color success = Color(0xFF10B981);
  static const Color successDark = Color(0xFF047857);
  static const Color successTint = Color(0xFFECFDF5);
  static const Color successBorder = Color(0xFFA7F3D0);

  static const Color warning = Color(0xFFD97706);
  static const Color warningTint = Color(0xFFFEF3C7);

  static const Color danger = Color(0xFFDC2626);
  static const Color dangerTint = Color(0xFFFEF2F2);
  static const Color dangerBorder = Color(0xFFFECACA);

  static const Color purple = Color(0xFF7C3AED);
  static const Color purpleTint = Color(0xFFF3E8FF);

  static const Color teal = Color(0xFF06B6D4);
  static const Color cyanGlow = Color(0xFF22D3EE);
  static const Color darkBg = Color(0xFF0B1220);
  static const Color darkSurface = Color(0xFF131D31);
  static const Color darkTealSurface = Color(0xFF0D2B36);

  static const Color textDark = Color(0xFF0F172A);
  static const Color textBody = Color(0xFF334155);
  static const Color textMuted = Color(0xFF64748B);
  static const Color border = Color(0xFFE2E8F0);
}

class StudySnapTheme {
  static ThemeData lightTheme() {
    return ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: StudySnapColors.bgLight,
      colorScheme: ColorScheme.fromSeed(
        seedColor: StudySnapColors.primary,
        primary: StudySnapColors.primary,
        surface: StudySnapColors.surfaceWhite,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        iconTheme: IconThemeData(color: StudySnapColors.textDark),
      ),
      fontFamily: 'Roboto',
    );
  }

  static List<BoxShadow> softCardShadow = [
    BoxShadow(
      color: const Color(0xFF0F172A).withValues(alpha: 0.045),
      blurRadius: 16,
      offset: const Offset(0, 6),
    ),
  ];

  static List<BoxShadow> heroShadow = [
    BoxShadow(
      color: StudySnapColors.primary.withValues(alpha: 0.25),
      blurRadius: 20,
      offset: const Offset(0, 10),
    ),
  ];
}
