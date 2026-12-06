import 'package:flutter/material.dart';

class AppColors {
  // Transparent & Smoked Frosted Acrylic Layers (matching Cosmic Glass HUD reference)
  static const canvasBg = Colors.transparent;
  static const desktopGlassVeil = Color(0x9E0C111A);
  static const mobileBgTop = Color(0xFF0A101C);
  static const mobileBgBottom = Color(0xFF10192B);
  static const canvasDeep = Color(0xFF0B111C);
  static const sidebarBg = Color(0x16000000);
  static const cardBg = Color(0x0EFFFFFF);
  static const cardHover = Color(0x16FFFFFF);
  static const cardElevated = Color(0xEE111827);
  static const hairline = Color(0x17FFFFFF);
  static const border = Color(0x1EFFFFFF);

  // High-contrast text hierarchy over translucent glass
  static const textTitle = Color(0xFFFFFFFF);
  static const textPrimary = Color(0xFFF4F7FB);
  static const textBody = Color(0xFFD6DFEC);
  static const textMeta = Color(0xFFB4C2D6);
  static const textMuted = Color(0xFF96A6BD);

  // Restrained multi-accent status palette
  static const cyan = Color(0xFF38BDF8);
  static const emerald = Color(0xFF22C55E);
  static const amber = Color(0xFFF59E0B);
  static const violet = Color(0xFFA78BFA);
  static const rose = Color(0xFFFB7185);
}

ThemeData buildCosmicFrostedTheme() {
  const base = ColorScheme.dark(
    primary: Color(0xFFF1F5F9),
    secondary: AppColors.emerald,
    surface: AppColors.cardElevated,
    error: AppColors.rose,
    onPrimary: Color(0xFF0B101A),
    onSecondary: Color(0xFF051B12),
    onSurface: AppColors.textPrimary,
  );
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: base,
    scaffoldBackgroundColor: Colors.transparent,
    canvasColor: Colors.transparent,
    fontFamily: 'Segoe UI',
    fontFamilyFallback: const ['Segoe UI Emoji', 'Segoe UI Symbol'],
    dividerColor: AppColors.hairline,
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: const Color(0x0EFFFFFF),
      hintStyle: const TextStyle(color: AppColors.textMuted, fontSize: 13.5),
      labelStyle: const TextStyle(color: AppColors.textMeta, fontSize: 13),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(999),
        borderSide: const BorderSide(color: AppColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(999),
        borderSide: const BorderSide(color: AppColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(999),
        borderSide: const BorderSide(color: Color(0x55FFFFFF), width: 1.2),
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
