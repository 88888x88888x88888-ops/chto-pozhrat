import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

class FrostedCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? borderColor;
  final double borderRadius;

  const FrostedCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.borderColor,
    this.borderRadius = 14,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: AppColors.cardBg,
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(color: borderColor ?? AppColors.border),
      ),
      child: child,
    );
  }
}

class ActionPillButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final Color? accent;
  final bool filled;
  final VoidCallback? onTap;

  const ActionPillButton({
    super.key,
    required this.label,
    this.icon,
    this.accent,
    this.filled = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = accent ?? AppColors.cyan;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
          decoration: BoxDecoration(
            color: filled ? c : c.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: filled ? c : c.withValues(alpha: 0.35),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(
                  icon,
                  size: 15,
                  color: filled ? const Color(0xFF06131E) : c,
                ),
                const SizedBox(width: 6),
              ],
              Text(
                label,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: filled ? const Color(0xFF06131E) : AppColors.textPrimary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class FilterChipPill extends StatelessWidget {
  final String label;
  final bool active;
  final Color accent;
  final VoidCallback onTap;

  const FilterChipPill({
    super.key,
    required this.label,
    required this.active,
    this.accent = AppColors.cyan,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: active ? const Color(0xFFF1F5F9) : const Color(0x12FFFFFF),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: active ? Colors.white : AppColors.border,
          ),
        ),
        child: Text(
          label,
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: active ? const Color(0xFF0B101A) : AppColors.textBody,
            fontSize: 12.5,
            fontWeight: active ? FontWeight.w600 : FontWeight.w500,
          ),
        ),
      ),
    );
  }
}

class MacroBadgeRow extends StatelessWidget {
  final double kcal;
  final double protein;
  final double fat;
  final double carbs;
  final bool isRu;

  const MacroBadgeRow({
    super.key,
    required this.kcal,
    required this.protein,
    required this.fat,
    required this.carbs,
    required this.isRu,
  });

  @override
  Widget build(BuildContext context) {
    Widget chip(String text, Color color) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.13),
            borderRadius: BorderRadius.circular(7),
            border: Border.all(color: color.withValues(alpha: 0.30)),
          ),
          child: Text(
            text,
            maxLines: 1,
            softWrap: false,
            style: TextStyle(
              color: color,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        );

    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        chip('${kcal.round()} ${isRu ? 'ккал' : 'kcal'}', AppColors.cyan),
        chip('${isRu ? 'Б' : 'P'} ${protein.round()}', AppColors.emerald),
        chip('${isRu ? 'Ж' : 'F'} ${fat.round()}', AppColors.amber),
        chip('${isRu ? 'У' : 'C'} ${carbs.round()}', AppColors.violet),
      ],
    );
  }
}
