import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

class FrostedCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? borderColor;
  final Color? backgroundColor;
  final double borderRadius;

  const FrostedCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.borderColor,
    this.backgroundColor,
    this.borderRadius = 14,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: backgroundColor ?? AppColors.cardBg,
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(color: borderColor ?? AppColors.border),
      ),
      child: child,
    );
  }
}

class EyebrowPageHeader extends StatelessWidget {
  final String eyebrow;
  final String title;
  final String? subtitle;
  final Widget? trailing;

  const EyebrowPageHeader({
    super.key,
    required this.eyebrow,
    required this.title,
    this.subtitle,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          alignment: WrapAlignment.spaceBetween,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  eyebrow.toUpperCase(),
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 1.1,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  title,
                  style: const TextStyle(
                    color: AppColors.textTitle,
                    fontSize: 25,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.3,
                  ),
                ),
                if (subtitle != null && subtitle!.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.textMeta,
                      fontSize: 12.5,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ],
            ),
            if (trailing != null) trailing!,
          ],
        ),
        const SizedBox(height: 12),
        const Divider(height: 1, color: AppColors.hairline),
      ],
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
    final useSemanticFill = filled &&
        accent != null &&
        (accent == AppColors.emerald ||
            accent == AppColors.rose ||
            accent == AppColors.amber);
    final fillBg =
        useSemanticFill ? accent! : const Color(0xFFF1F5F9);
    final fillFg =
        useSemanticFill ? const Color(0xFF06130E) : const Color(0xFF0B101A);
    final iconColor = accent ?? AppColors.textMeta;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
          decoration: BoxDecoration(
            color: filled ? fillBg : const Color(0x0FFFFFFF),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: filled ? fillBg : AppColors.border,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(
                  icon,
                  size: 15,
                  color: filled ? fillFg : iconColor,
                ),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: filled ? fillFg : AppColors.textPrimary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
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
          color: active ? const Color(0xFFF1F5F9) : const Color(0x0CFFFFFF),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: active ? const Color(0xFFF1F5F9) : AppColors.border,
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
    Widget chip(String text, {Color? dotColor}) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
          decoration: BoxDecoration(
            color: const Color(0x0DFFFFFF),
            borderRadius: BorderRadius.circular(7),
            border: Border.all(color: AppColors.hairline),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (dotColor != null) ...[
                Container(
                  width: 5,
                  height: 5,
                  decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
                ),
                const SizedBox(width: 5),
              ],
              Text(
                text,
                maxLines: 1,
                softWrap: false,
                style: const TextStyle(
                  color: AppColors.textBody,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        );

    final pL = isRu ? 'Б' : 'P';
    final fL = isRu ? 'Ж' : 'F';
    final cL = isRu ? 'У' : 'C';

    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        chip('${kcal.round()} ${isRu ? 'ккал' : 'kcal'}', dotColor: AppColors.cyan),
        chip('$pL ${protein.round()} · $fL ${fat.round()} · $cL ${carbs.round()}'),
      ],
    );
  }
}
