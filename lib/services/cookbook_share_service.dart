import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../models/models.dart';

class CookbookPack {
  final int version;
  final String bookTitle;
  final String authorName;
  final int exportedAt;
  final List<Recipe> recipes;
  final List<ProductItem> customProducts;

  const CookbookPack({
    this.version = 1,
    required this.bookTitle,
    this.authorName = '',
    required this.exportedAt,
    this.recipes = const [],
    this.customProducts = const [],
  });

  Map<String, dynamic> toJson() => {
        'type': 'chto_pozhrat_cookbook',
        'version': version,
        'bookTitle': bookTitle,
        'authorName': authorName,
        'exportedAt': exportedAt,
        'recipes': [
          for (final r in recipes) r.toJson(),
        ],
        'customProducts': [
          for (final p in customProducts) p.toJson(),
        ],
      };

  factory CookbookPack.fromJson(Map<String, dynamic> m) => CookbookPack(
        version: (m['version'] as num?)?.toInt() ?? 1,
        bookTitle: (m['bookTitle'] as String?) ?? 'Семейная книга рецептов',
        authorName: (m['authorName'] as String?) ?? '',
        exportedAt: (m['exportedAt'] as num?)?.toInt() ?? 0,
        recipes: ((m['recipes'] as List?) ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(Recipe.fromJson)
            .where((r) => r.title.trim().isNotEmpty)
            .toList(),
        customProducts: ((m['customProducts'] as List?) ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(ProductItem.fromJson)
            .where((p) => p.id.isNotEmpty && p.nameRu.isNotEmpty)
            .toList(),
      );
}

/// Serializes family cookbooks into `.chtobook.json` files or compressed
/// `CHTOBOOK1:` share codes for exchanging cookbooks in Threads & messengers.
class CookbookShareService {
  static const String codePrefix = 'CHTOBOOK1:';

  static CookbookPack buildPack({
    required String bookTitle,
    required String authorName,
    required List<Recipe> selectedRecipes,
    required List<ProductItem> allProducts,
    required Set<String> seedProductIds,
    bool includeDataPhotos = true,
  }) {
    final cleanRecipes = <Recipe>[];
    final referencedProductIds = <String>{};

    for (final r in selectedRecipes) {
      if (r.deleted) continue;
      for (final ing in r.ingredients) {
        if (ing.productId != null) {
          referencedProductIds.add(ing.productId!);
        }
      }
      // Strip machine-local filesystem photo paths so imports remain portable
      final portableImg = (r.imagePath.startsWith('asset:') ||
              r.imagePath.startsWith('http://') ||
              r.imagePath.startsWith('https://') ||
              (includeDataPhotos && r.imagePath.startsWith('data:image/')))
          ? r.imagePath
          : '';
      cleanRecipes.add(
        r.copyWith(
          imagePath: portableImg,
          isPlusPack: false,
          cookedCount: 0,
          lastCookedAt: null,
        ),
      );
    }

    final customProducts = [
      for (final p in allProducts)
        if (!p.deleted &&
            referencedProductIds.contains(p.id) &&
            !seedProductIds.contains(p.id))
          p,
    ];

    return CookbookPack(
      version: 1,
      bookTitle:
          bookTitle.trim().isEmpty ? 'Семейная книга рецептов' : bookTitle.trim(),
      authorName: authorName.trim(),
      exportedAt: DateTime.now().millisecondsSinceEpoch,
      recipes: cleanRecipes,
      customProducts: customProducts,
    );
  }

  static String _mimeForPhoto(Uint8List bytes, String pathHint) {
    if (bytes.length >= 4 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47) {
      return 'image/png';
    }
    if (bytes.length >= 12 &&
        bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45 &&
        bytes[10] == 0x42 &&
        bytes[11] == 0x50) {
      return 'image/webp';
    }
    final lower = pathHint.toLowerCase();
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.webp')) return 'image/webp';
    return 'image/jpeg';
  }

  static Future<CookbookPack> buildPackWithPhotos({
    required String bookTitle,
    required String authorName,
    required List<Recipe> selectedRecipes,
    required List<ProductItem> allProducts,
    required Set<String> seedProductIds,
    Future<Uint8List?> Function(String assetPath)? loadAssetBytes,
    String? Function(String url)? resolveCachedPhotoForUrl,
  }) async {
    final resolvedRecipes = <Recipe>[];
    for (final r in selectedRecipes) {
      if (r.deleted) continue;
      final img = r.imagePath.trim();
      var packedImg = img;

      if (img.startsWith('data:image/')) {
        packedImg = img;
      } else if (img.startsWith('asset:')) {
        if (loadAssetBytes != null) {
          final assetPath = img.substring('asset:'.length);
          try {
            final bytes = await loadAssetBytes(assetPath);
            if (bytes != null && bytes.isNotEmpty) {
              final mime = _mimeForPhoto(bytes, assetPath);
              packedImg = 'data:$mime;base64,${base64Encode(bytes)}';
            }
          } catch (_) {}
        }
      } else if (img.startsWith('http://') || img.startsWith('https://')) {
        final cached = resolveCachedPhotoForUrl?.call(img);
        if (cached != null && cached.isNotEmpty) {
          final f = File(cached);
          if (await f.exists()) {
            try {
              final bytes = await f.readAsBytes();
              if (bytes.isNotEmpty) {
                final mime = _mimeForPhoto(bytes, cached);
                packedImg = 'data:$mime;base64,${base64Encode(bytes)}';
              }
            } catch (_) {}
          }
        }
      } else if (img.isNotEmpty) {
        final f = File(img);
        if (await f.exists()) {
          try {
            final bytes = await f.readAsBytes();
            if (bytes.isNotEmpty) {
              final mime = _mimeForPhoto(bytes, img);
              packedImg = 'data:$mime;base64,${base64Encode(bytes)}';
            } else {
              packedImg = '';
            }
          } catch (_) {
            packedImg = '';
          }
        } else {
          packedImg = '';
        }
      }

      resolvedRecipes.add(
        r.copyWith(
          imagePath: packedImg,
          isPlusPack: false,
          cookedCount: 0,
          lastCookedAt: null,
        ),
      );
    }

    return buildPack(
      bookTitle: bookTitle,
      authorName: authorName,
      selectedRecipes: resolvedRecipes,
      allProducts: allProducts,
      seedProductIds: seedProductIds,
      includeDataPhotos: true,
    );
  }

  static String encodeJson(CookbookPack pack) =>
      const JsonEncoder.withIndent('  ').convert(pack.toJson());

  static String encodeThreadsCode(CookbookPack pack) {
    final strippedPack = CookbookPack(
      version: pack.version,
      bookTitle: pack.bookTitle,
      authorName: pack.authorName,
      exportedAt: pack.exportedAt,
      recipes: [
        for (final r in pack.recipes)
          r.imagePath.startsWith('data:image/')
              ? r.copyWith(imagePath: '')
              : r,
      ],
      customProducts: pack.customProducts,
    );
    final compactJson = jsonEncode(strippedPack.toJson());
    final compressed = gzip.encode(utf8.encode(compactJson));
    return '$codePrefix${base64UrlEncode(compressed)}';
  }

  static String formatThreadsPost(CookbookPack pack, {required bool isRu}) {
    final code = encodeThreadsCode(pack);
    final previewTitles = pack.recipes
        .take(5)
        .map((r) => '• ${r.title}')
        .join('\n');
    final moreLine = pack.recipes.length > 5
        ? (isRu
            ? '\n…и ещё ${pack.recipes.length - 5} блюд(а)'
            : '\n…and ${pack.recipes.length - 5} more dishes')
        : '';
    final header = isRu
        ? '📖 Книга рецептов «${pack.bookTitle}»${pack.authorName.isNotEmpty ? ' от ${pack.authorName}' : ''}'
        : '📖 Cookbook «${pack.bookTitle}»${pack.authorName.isNotEmpty ? ' by ${pack.authorName}' : ''}';
    final hint = isRu
        ? 'Скопируйте пост и вставьте в приложении «Что пожрать?» → «Обмен книгами»:'
        : 'Copy this post into "What\'s to Eat?" → "Share / Import":';
    return '$header\n$previewTitles$moreLine\n\n$hint\n$code';
  }

  /// Splits long text into numbered Threads-friendly chunks (`1/N`, `2/N`)
  /// when exceeding Threads' 500-char limit.
  static List<String> splitForThreads(String fullText, {int maxChars = 480}) {
    final trimmed = fullText.trim();
    if (trimmed.length <= maxChars) return [trimmed];

    final chunks = <String>[];
    final bodyLimit = maxChars - 8; // reserve room for `\n(1/N)`
    var offset = 0;
    while (offset < trimmed.length) {
      var end = (offset + bodyLimit).clamp(0, trimmed.length);
      if (end < trimmed.length) {
        final lastNl = trimmed.lastIndexOf('\n', end);
        if (lastNl > offset + bodyLimit ~/ 2) {
          end = lastNl + 1;
        }
      }
      chunks.add(trimmed.substring(offset, end).trimRight());
      offset = end;
    }

    if (chunks.length <= 1) return chunks;
    final total = chunks.length;
    return [
      for (var i = 0; i < total; i++) '${chunks[i]}\n(${i + 1}/$total)',
    ];
  }

  static CookbookPack decodeFromAnyText(String input) {
    final trimmed = input.trim();
    if (trimmed.isEmpty) {
      throw const FormatException('Пустая строка импорта');
    }

    if (trimmed.startsWith('{')) {
      final decoded = jsonDecode(trimmed);
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('Неверный формат JSON книги');
      }
      return CookbookPack.fromJson(decoded);
    }

    final prefixIdx = trimmed.indexOf(codePrefix);
    if (prefixIdx >= 0) {
      var token = trimmed.substring(prefixIdx + codePrefix.length);
      // Clean optional Threads part markers `(1/3)`, `2/3`, newlines and spaces
      token = token
          .replaceAll(RegExp(r'\(\d{1,2}/\d{1,2}\)'), '')
          .replaceAll(RegExp(r'(?:^|\s)\d{1,2}/\d{1,2}(?=\s|$)'), '')
          .replaceAll(RegExp(r'[^A-Za-z0-9\-_=]'), '');
      if (token.isEmpty) {
        throw const FormatException('Код книги CHTOBOOK1 пустой или повреждён');
      }
      while (token.length % 4 != 0) {
        token += '=';
      }
      final compressed = base64Url.decode(token);
      final jsonStr = utf8.decode(gzip.decode(compressed));
      final decoded = jsonDecode(jsonStr);
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('Повреждённый payload книги');
      }
      return CookbookPack.fromJson(decoded);
    }

    throw const FormatException(
      'Не найден JSON или код книги CHTOBOOK1:... Вставьте текст целиком.',
    );
  }
}
