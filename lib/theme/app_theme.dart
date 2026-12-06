import 'package:flutter/material.dart';

class AppColors {
  static const canvasBg = Color(0xFF05070D);
  static const canvasDeep = Color(0xFF0A0F1A);
  static const sidebarBg = Color(0xCC0D131F);
  static const cardBg = Color(0xC7121928);
  static const cardElevated = Color(0xDB172133);
  static const hairline = Color(0x18FFFFFF);
  static const border = Color(0x1EFFFFFF);

  // High-contrast text hierarchy over translucent glass
  static const textTitle = Color(0xFFFFFFFF);
  static const textPrimary = Color(0xFFF4F7FB);
  static const textBody = Color(0xFFD6DFEC);
  static const textMeta = Color(0xFFB4C2D6);
  static const textMuted = Color(0xFF96A6BD);

  // Multi-accent Cosmic Glass telemetry palette
  static const cyan = Color(0xFF38BDF8);
  static const emerald = Color(0xFF34D399);
  static const amber = Color(0xFFF59E0B);
  static const violet = Color(0xFFA78BFA);
  static const rose = Color(0xFFFB7185);
}

ThemeData buildCosmicFrostedTheme() {
  const base = ColorScheme.dark(
    primary: AppColors.cyan,
    secondary: AppColors.emerald,
    surface: AppColors.cardBg,
    error: AppColors.rose,
    onPrimary: Color(0xFF05131E),
    onSecondary: Color(0xFF051B12),
    onSurface: AppColors.textPrimary,
  );
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: base,
    scaffoldBackgroundColor: AppColors.canvasBg,
    fontFamily: 'Segoe UI',
    dividerColor: AppColors.hairline,
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: const Color(0x14FFFFFF),
      hintStyle: const TextStyle(color: AppColors.textMuted, fontSize: 13.5),
      labelStyle: const TextStyle(color: AppColors.textMeta, fontSize: 13),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(11),
        borderSide: const BorderSide(color: AppColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(11),
        borderSide: const BorderSide(color: AppColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(11),
        borderSide: const BorderSide(color: AppColors.cyan, width: 1.3),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: AppColors.cardElevated,
      contentTextStyle: const TextStyle(color: AppColors.textPrimary),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: AppColors.border),
      ),
      behavior: SnackBarBehavior.floating,
    ),
  );
}
