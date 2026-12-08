import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/platform_helper.dart';
import '../theme/app_theme.dart';

class RecipePhotoBanner extends StatelessWidget {
  static final Map<String, Uint8List> _dataUriCache = <String, Uint8List>{};
  static const int _maxDataUriCacheEntries = 64;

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

  static Uint8List? _decodeDataUri(String trimmed) {
    final cached = _dataUriCache[trimmed];
    if (cached != null) return cached;
    final commaIdx = trimmed.indexOf(',');
    if (commaIdx <= 0 || commaIdx >= trimmed.length - 1) return null;
    try {
      final bytes = base64Decode(trimmed.substring(commaIdx + 1));
      if (bytes.isEmpty) return null;
      if (_dataUriCache.length >= _maxDataUriCacheEntries) {
        _dataUriCache.remove(_dataUriCache.keys.first);
      }
      _dataUriCache[trimmed] = bytes;
      return bytes;
    } catch (_) {
      return null;
    }
  }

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
        cacheWidth: 480,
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
          cacheWidth: 480,
          errorBuilder: (_, __, ___) => _PlaceholderArt(category: category, height: height),
        );
      } else {
        hasPhoto = true;
        child = Image.network(
          trimmed,
          fit: BoxFit.cover,
          width: double.infinity,
          height: height,
          cacheWidth: 480,
          errorBuilder: (_, __, ___) => _PlaceholderArt(category: category, height: height),
        );
      }
    } else if (trimmed.startsWith('data:image/')) {
      final bytes = _decodeDataUri(trimmed);
      if (bytes != null) {
        hasPhoto = true;
        child = Image.memory(
          bytes,
          fit: BoxFit.cover,
          width: double.infinity,
          height: height,
          cacheWidth: 480,
          errorBuilder: (_, __, ___) =>
              _PlaceholderArt(category: category, height: height),
        );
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
          cacheWidth: 480,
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

IconData _categoryPlaceholderIcon(RecipeCategory category) => switch (category) {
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

class RecipePhotoThumb extends StatelessWidget {
  final String imagePath;
  final RecipeCategory category;
  final double size;
  final double borderRadius;

  const RecipePhotoThumb({
    super.key,
    required this.imagePath,
    required this.category,
    this.size = 48,
    this.borderRadius = 10,
  });

  Widget _fallback() => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: const Color(0x14FFFFFF),
          borderRadius: BorderRadius.circular(borderRadius),
          border: Border.all(color: AppColors.border),
        ),
        child: Center(
          child: Icon(
            _categoryPlaceholderIcon(category),
            size: size * 0.46,
            color: AppColors.textMeta,
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final trimmed = imagePath.trim();
    final decodePx = (size * 2).round().clamp(64, 256);
    Widget child;

    if (trimmed.startsWith('asset:')) {
      final assetName = trimmed.substring('asset:'.length);
      child = Image.asset(
        assetName,
        fit: BoxFit.cover,
        width: size,
        height: size,
        cacheWidth: decodePx,
        errorBuilder: (_, __, ___) => _fallback(),
      );
    } else if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      final cachedPath = PlatformHelper.cachedPhotoPathSync(trimmed);
      if (cachedPath != null) {
        child = Image.file(
          File(cachedPath),
          fit: BoxFit.cover,
          width: size,
          height: size,
          cacheWidth: decodePx,
          errorBuilder: (_, __, ___) => _fallback(),
        );
      } else {
        child = Image.network(
          trimmed,
          fit: BoxFit.cover,
          width: size,
          height: size,
          cacheWidth: decodePx,
          errorBuilder: (_, __, ___) => _fallback(),
        );
      }
    } else if (trimmed.startsWith('data:image/')) {
      final bytes = RecipePhotoBanner._decodeDataUri(trimmed);
      if (bytes != null) {
        child = Image.memory(
          bytes,
          fit: BoxFit.cover,
          width: size,
          height: size,
          cacheWidth: decodePx,
          errorBuilder: (_, __, ___) => _fallback(),
        );
      } else {
        child = _fallback();
      }
    } else if (trimmed.isNotEmpty) {
      final f = File(trimmed);
      if (f.existsSync()) {
        child = Image.file(
          f,
          fit: BoxFit.cover,
          width: size,
          height: size,
          cacheWidth: decodePx,
          errorBuilder: (_, __, ___) => _fallback(),
        );
      } else {
        child = _fallback();
      }
    } else {
      child = _fallback();
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: SizedBox(
        width: size,
        height: size,
        child: child,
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
    final icon = _categoryPlaceholderIcon(category);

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
