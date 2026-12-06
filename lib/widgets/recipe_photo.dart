import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/platform_helper.dart';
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
    var hasPhoto = false;

    if (trimmed.startsWith('asset:')) {
      final assetName = trimmed.substring('asset:'.length);
      hasPhoto = true;
      child = Image.asset(
        assetName,
        fit: BoxFit.cover,
        width: double.infinity,
        height: height,
        errorBuilder: (_, __, ___) => _PlaceholderArt(category: category, height: height),
      );
    } else if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      final cachedPath = PlatformHelper.cachedPhotoPathSync(trimmed);
      if (cachedPath != null) {
        hasPhoto = true;
        child = Image.file(
          File(cachedPath),
          fit: BoxFit.cover,
          width: double.infinity,
          height: height,
          errorBuilder: (_, __, ___) => _PlaceholderArt(category: category, height: height),
        );
      } else {
        hasPhoto = true;
        child = Image.network(
          trimmed,
          fit: BoxFit.cover,
          width: double.infinity,
          height: height,
          errorBuilder: (_, __, ___) => _PlaceholderArt(category: category, height: height),
        );
      }
    } else if (trimmed.startsWith('data:image/')) {
      final commaIdx = trimmed.indexOf(',');
      if (commaIdx > 0 && commaIdx < trimmed.length - 1) {
        try {
          final bytes = base64Decode(trimmed.substring(commaIdx + 1));
          hasPhoto = true;
          child = Image.memory(
            bytes,
            fit: BoxFit.cover,
            width: double.infinity,
            height: height,
            errorBuilder: (_, __, ___) =>
                _PlaceholderArt(category: category, height: height),
          );
        } catch (_) {
          child = _PlaceholderArt(category: category, height: height);
        }
      } else {
        child = _PlaceholderArt(category: category, height: height);
      }
    } else if (trimmed.isNotEmpty) {
      final f = File(trimmed);
      if (f.existsSync()) {
        hasPhoto = true;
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
            if (hasPhoto)
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.transparent,
                      Color(0x28080D16),
                      Color(0x8A080D16),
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
    final icon = switch (category) {
      RecipeCategory.breakfast => Icons.breakfast_dining_outlined,
      RecipeCategory.soups => Icons.soup_kitchen_outlined,
      RecipeCategory.mains => Icons.dinner_dining_outlined,
      RecipeCategory.sides => Icons.rice_bowl_outlined,
      RecipeCategory.salads => Icons.eco_outlined,
      RecipeCategory.baking => Icons.bakery_dining_outlined,
      RecipeCategory.fitLight => Icons.monitor_heart_outlined,
      RecipeCategory.kids => Icons.child_care_outlined,
      RecipeCategory.drinks => Icons.local_cafe_outlined,
    };

    return Container(
      height: height,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0x16FFFFFF),
            Color(0x08FFFFFF),
          ],
        ),
        border: Border(bottom: BorderSide(color: AppColors.hairline)),
      ),
      child: Center(
        child: Container(
          width: height >= 180 ? 74 : 50,
          height: height >= 180 ? 74 : 50,
          decoration: BoxDecoration(
            color: const Color(0x0FFFFFFF),
            shape: BoxShape.circle,
            border: Border.all(color: AppColors.border),
          ),
          child: Icon(
            icon,
            size: height >= 180 ? 34 : 24,
            color: AppColors.textMeta,
          ),
        ),
      ),
    );
  }
}
