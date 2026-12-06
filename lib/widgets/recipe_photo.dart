import 'dart:io';

import 'package:flutter/material.dart';

import '../models/models.dart';
import '../theme/app_theme.dart';

class RecipePhotoBanner extends StatelessWidget {
  final String imagePath;
  final RecipeCategory category;
  final double height;
  final BorderRadius borderRadius;

  const RecipePhotoBanner({
    super.key,
    required this.imagePath,
    required this.category,
    this.height = 130,
    this.borderRadius = const BorderRadius.all(Radius.circular(11)),
  });

  @override
  Widget build(BuildContext context) {
    final trimmed = imagePath.trim();
    Widget child;

    if (trimmed.startsWith('asset:')) {
      final assetName = trimmed.substring('asset:'.length);
      child = Image.asset(
        assetName,
        fit: BoxFit.cover,
        width: double.infinity,
        height: height,
        errorBuilder: (_, __, ___) => _PlaceholderArt(category: category, height: height),
      );
    } else if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      child = Image.network(
        trimmed,
        fit: BoxFit.cover,
        width: double.infinity,
        height: height,
        errorBuilder: (_, __, ___) => _PlaceholderArt(category: category, height: height),
      );
    } else if (trimmed.isNotEmpty) {
      final f = File(trimmed);
      if (f.existsSync()) {
        child = Image.file(
          f,
          fit: BoxFit.cover,
          width: double.infinity,
          height: height,
          errorBuilder: (_, __, ___) => _PlaceholderArt(category: category, height: height),
        );
      } else {
        child = _PlaceholderArt(category: category, height: height);
      }
    } else {
      child = _PlaceholderArt(category: category, height: height);
    }

    return ClipRRect(
      borderRadius: borderRadius,
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: Stack(
          fit: StackFit.expand,
          children: [
            child,
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.transparent,
                    Color(0x3805070D),
                    Color(0x9A05070D),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PlaceholderArt extends StatelessWidget {
  final RecipeCategory category;
  final double height;

  const _PlaceholderArt({required this.category, required this.height});

  @override
  Widget build(BuildContext context) {
    final (accent, icon) = switch (category) {
      RecipeCategory.breakfast => (AppColors.amber, Icons.breakfast_dining_rounded),
      RecipeCategory.soups => (AppColors.rose, Icons.soup_kitchen_rounded),
      RecipeCategory.mains => (AppColors.cyan, Icons.dinner_dining_rounded),
      RecipeCategory.sides => (AppColors.emerald, Icons.rice_bowl_rounded),
      RecipeCategory.salads => (AppColors.emerald, Icons.eco_rounded),
      RecipeCategory.baking => (AppColors.amber, Icons.bakery_dining_rounded),
      RecipeCategory.fitLight => (AppColors.cyan, Icons.monitor_heart_outlined),
      RecipeCategory.kids => (AppColors.violet, Icons.child_care_rounded),
      RecipeCategory.drinks => (AppColors.violet, Icons.local_cafe_rounded),
    };

    return Container(
      height: height,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            accent.withValues(alpha: 0.22),
            AppColors.canvasDeep,
          ],
        ),
      ),
      child: Center(
        child: Icon(
          icon,
          size: height >= 180 ? 54 : 36,
          color: accent.withValues(alpha: 0.72),
        ),
      ),
    );
  }
}
