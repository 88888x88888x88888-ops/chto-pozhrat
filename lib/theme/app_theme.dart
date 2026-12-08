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

class ThemeColorPreset {
  final String id;
  final String nameRu;
  final String nameEn;
  final int argb;

  const ThemeColorPreset({
    required this.id,
    required this.nameRu,
    required this.nameEn,
    required this.argb,
  });
}

const List<ThemeColorPreset> kThemePresets = [
  ThemeColorPreset(id: 'graphite', nameRu: 'Графит', nameEn: 'Graphite', argb: 0),
  ThemeColorPreset(id: 'midnight', nameRu: 'Полночный синий', nameEn: 'Midnight', argb: 0xFF2563EB),
  ThemeColorPreset(id: 'emerald', nameRu: 'Изумруд', nameEn: 'Emerald', argb: 0xFF059669),
  ThemeColorPreset(id: 'bordeaux', nameRu: 'Винный бордо', nameEn: 'Bordeaux', argb: 0xFFBE185D),
  ThemeColorPreset(id: 'lavender', nameRu: 'Лаванда', nameEn: 'Lavender', argb: 0xFF7C3AED),
  ThemeColorPreset(id: 'espresso', nameRu: 'Кофе', nameEn: 'Espresso', argb: 0xFFB45309),
  ThemeColorPreset(id: 'teal', nameRu: 'Морская бирюза', nameEn: 'Ocean Teal', argb: 0xFF0891B2),
  ThemeColorPreset(id: 'olive', nameRu: 'Оливка', nameEn: 'Olive', argb: 0xFF65A30D),
];

class AppThemePalette extends ThemeExtension<AppThemePalette> {
  final int seedArgb;
  final Color desktopGlassVeil;
  final Color mobileBgTop;
  final Color mobileBgBottom;
  final Color cardElevated;
  final Color accent;
  final Color accentSoft;

  const AppThemePalette({
    required this.seedArgb,
    required this.desktopGlassVeil,
    required this.mobileBgTop,
    required this.mobileBgBottom,
    required this.cardElevated,
    required this.accent,
    required this.accentSoft,
  });

  factory AppThemePalette.fromSeed(int seedArgb) {
    if (seedArgb == 0) {
      return AppThemePalette(
        seedArgb: 0,
        desktopGlassVeil: AppColors.desktopGlassVeil,
        mobileBgTop: AppColors.mobileBgTop,
        mobileBgBottom: AppColors.mobileBgBottom,
        cardElevated: AppColors.cardElevated,
        accent: AppColors.cyan,
        accentSoft: AppColors.cyan.withValues(alpha: 0.16),
      );
    }
    final hsl = HSLColor.fromColor(Color(seedArgb));
    final h = hsl.hue;
    final s = hsl.saturation;
    final bgTop = HSLColor.fromAHSL(
      1.0,
      h,
      (s * 0.48).clamp(0.18, 0.45),
      0.09,
    ).toColor();
    final bgBottom = HSLColor.fromAHSL(
      1.0,
      (h + 8) % 360,
      (s * 0.55).clamp(0.22, 0.50),
      0.14,
    ).toColor();
    final elevated = HSLColor.fromAHSL(
      0.95,
      h,
      (s * 0.40).clamp(0.14, 0.38),
      0.13,
    ).toColor();
    final accent = HSLColor.fromAHSL(
      1.0,
      h,
      s.clamp(0.55, 0.88),
      0.68,
    ).toColor();
    return AppThemePalette(
      seedArgb: seedArgb,
      desktopGlassVeil: bgTop.withValues(alpha: 0.66),
      mobileBgTop: bgTop,
      mobileBgBottom: bgBottom,
      cardElevated: elevated,
      accent: accent,
      accentSoft: accent.withValues(alpha: 0.18),
    );
  }

  static AppThemePalette of(BuildContext context) {
    return Theme.of(context).extension<AppThemePalette>() ??
        AppThemePalette.fromSeed(0);
  }

  @override
  AppThemePalette copyWith({
    int? seedArgb,
    Color? desktopGlassVeil,
    Color? mobileBgTop,
    Color? mobileBgBottom,
    Color? cardElevated,
    Color? accent,
    Color? accentSoft,
  }) =>
      AppThemePalette(
        seedArgb: seedArgb ?? this.seedArgb,
        desktopGlassVeil: desktopGlassVeil ?? this.desktopGlassVeil,
        mobileBgTop: mobileBgTop ?? this.mobileBgTop,
        mobileBgBottom: mobileBgBottom ?? this.mobileBgBottom,
        cardElevated: cardElevated ?? this.cardElevated,
        accent: accent ?? this.accent,
        accentSoft: accentSoft ?? this.accentSoft,
      );

  @override
  AppThemePalette lerp(covariant ThemeExtension<AppThemePalette>? other, double t) {
    if (other is! AppThemePalette) return this;
    return AppThemePalette(
      seedArgb: t < 0.5 ? seedArgb : other.seedArgb,
      desktopGlassVeil: Color.lerp(desktopGlassVeil, other.desktopGlassVeil, t) ??
          desktopGlassVeil,
      mobileBgTop: Color.lerp(mobileBgTop, other.mobileBgTop, t) ?? mobileBgTop,
      mobileBgBottom:
          Color.lerp(mobileBgBottom, other.mobileBgBottom, t) ?? mobileBgBottom,
      cardElevated:
          Color.lerp(cardElevated, other.cardElevated, t) ?? cardElevated,
      accent: Color.lerp(accent, other.accent, t) ?? accent,
      accentSoft: Color.lerp(accentSoft, other.accentSoft, t) ?? accentSoft,
    );
  }
}

ThemeData buildCosmicFrostedTheme({int seedColorArgb = 0}) {
  final palette = AppThemePalette.fromSeed(seedColorArgb);
  final base = ColorScheme.dark(
    primary: const Color(0xFFF1F5F9),
    secondary: AppColors.emerald,
    surface: palette.cardElevated,
    error: AppColors.rose,
    onPrimary: const Color(0xFF0B101A),
    onSecondary: const Color(0xFF051B12),
    onSurface: AppColors.textPrimary,
  );
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: base,
    extensions: [palette],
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
      backgroundColor: palette.cardElevated,
      contentTextStyle: const TextStyle(color: AppColors.textPrimary),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: AppColors.border),
      ),
      behavior: SnackBarBehavior.floating,
    ),
  );
}
