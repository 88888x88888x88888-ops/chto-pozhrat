import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'glass_card.dart';

class ThemeColorPickerCard extends StatelessWidget {
  final int currentSeedArgb;
  final bool isRu;
  final ValueChanged<int> onSelectColor;

  const ThemeColorPickerCard({
    super.key,
    required this.currentSeedArgb,
    required this.isRu,
    required this.onSelectColor,
  });

  @override
  Widget build(BuildContext context) {
    final palette = AppThemePalette.of(context);
    final hsl = currentSeedArgb == 0
        ? HSLColor.fromColor(palette.accent)
        : HSLColor.fromColor(Color(currentSeedArgb));

    return FrostedCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isRu
                          ? '🎨 Цвет интерфейса (на этом устройстве)'
                          : '🎨 Interface Color (this device)',
                      style: const TextStyle(
                        color: AppColors.textTitle,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      isRu
                          ? 'Выберите готовый оттенок или настройте свой по палитре — текст автоматически остаётся контрастным.'
                          : 'Pick a preset or fine-tune any hue — glass and text contrast adapt automatically.',
                      style: const TextStyle(
                        color: AppColors.textMeta,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              if (currentSeedArgb != 0)
                ActionPillButton(
                  key: const ValueKey('theme_color_reset'),
                  label: isRu ? 'Сбросить' : 'Reset',
                  onTap: () => onSelectColor(0),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final preset in kThemePresets)
                Tooltip(
                  message: isRu ? preset.nameRu : preset.nameEn,
                  child: InkWell(
                    key: ValueKey('theme_preset_${preset.id}'),
                    onTap: () => onSelectColor(preset.argb),
                    borderRadius: BorderRadius.circular(999),
                    child: Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: preset.argb == 0
                            ? const Color(0xFF1E293B)
                            : Color(preset.argb),
                        border: Border.all(
                          color: currentSeedArgb == preset.argb
                              ? Colors.white
                              : AppColors.border,
                          width: currentSeedArgb == preset.argb ? 2.4 : 1.2,
                        ),
                      ),
                      child: currentSeedArgb == preset.argb
                          ? const Icon(
                              Icons.check_rounded,
                              size: 16,
                              color: Colors.white,
                            )
                          : null,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            isRu ? 'Палитра оттенков:' : 'Hue palette:',
            style: const TextStyle(color: AppColors.textMeta, fontSize: 12),
          ),
          const SizedBox(height: 6),
          Container(
            height: 10,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(999),
              gradient: const LinearGradient(
                colors: [
                  Color(0xFFEF4444),
                  Color(0xFFF59E0B),
                  Color(0xFF22C55E),
                  Color(0xFF06B6D4),
                  Color(0xFF3B82F6),
                  Color(0xFFA855F7),
                  Color(0xFFEC4899),
                  Color(0xFFEF4444),
                ],
              ),
            ),
          ),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 4,
              activeTrackColor: palette.accent,
              inactiveTrackColor: const Color(0x22FFFFFF),
              thumbColor: Colors.white,
              overlayColor: palette.accentSoft,
            ),
            child: Column(
              children: [
                Slider(
                  key: const ValueKey('theme_hue_slider'),
                  min: 0,
                  max: 360,
                  value: hsl.hue.clamp(0.0, 360.0),
                  onChanged: (nextHue) {
                    final next = HSLColor.fromAHSL(
                      1.0,
                      nextHue,
                      currentSeedArgb == 0 ? 0.68 : hsl.saturation.clamp(0.3, 0.95),
                      0.48,
                    ).toColor();
                    onSelectColor(next.toARGB32());
                  },
                ),
                Row(
                  children: [
                    Text(
                      isRu ? 'Насыщенность' : 'Saturation',
                      style: const TextStyle(color: AppColors.textMeta, fontSize: 11.5),
                    ),
                    Expanded(
                      child: Slider(
                        key: const ValueKey('theme_sat_slider'),
                        min: 0.20,
                        max: 0.95,
                        value: (currentSeedArgb == 0 ? 0.55 : hsl.saturation)
                            .clamp(0.20, 0.95),
                        onChanged: (nextSat) {
                          final next = HSLColor.fromAHSL(
                            1.0,
                            hsl.hue,
                            nextSat,
                            0.48,
                          ).toColor();
                          onSelectColor(next.toARGB32());
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
