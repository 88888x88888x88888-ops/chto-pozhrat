import 'dart:convert';
import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../models/models.dart';
import 'platform_helper.dart';
import 'recipe_parser.dart';

class ThreadsImportResult {
  final ParsedRecipeResult parsed;
  final String authorHandle;
  final String canonicalUrl;
  final String localImagePath;
  final String rawText;
  final bool needsManualBranchPaste;
  final String statusMessage;

  const ThreadsImportResult({
    required this.parsed,
    this.authorHandle = '',
    this.canonicalUrl = '',
    this.localImagePath = '',
    this.rawText = '',
    this.needsManualBranchPaste = false,
    this.statusMessage = '',
  });
}

/// Imports recipes from Threads URLs (metadata + cover photo + caption extraction)
/// and parses multi-comment copy-pasted Threads recipe branches.
class ThreadsRecipeImporter {
  static final _handleInUrlRe = RegExp(r'/@([A-Za-z0-9._]+)');
  static final _standaloneHandleRe = RegExp(r'^@([A-Za-z0-9._]{2,40})$');
  static final _partMarkerRe = RegExp(r'^\d{1,2}\s*/\s*\d{1,2}$');
  static final _uiNoiseRe = RegExp(
    r'^(автор|author|подписаться|follow|нравится|like|ответить|reply|репост|repost|поделиться|share|ещё|more|см\. еще|see more|\d+[чмдчwdhm]\.?|\d+\s*(?:ч\.?|мин\.?|дн\.?|нед\.?))$',
    caseSensitive: false,
  );

  static bool isThreadsUrl(String input) {
    final uri = Uri.tryParse(input.trim());
    if (uri == null) return false;
    final host = uri.host.toLowerCase();
    return host.contains('threads.com') || host.contains('threads.net');
  }

  /// Cleans pasted Threads branch text (removing `1/2`, `2/2`, UI labels,
  /// timestamps, hashtag-only lines) and parses via [RecipeParser].
  static ThreadsImportResult parseThreadsText(
    String rawBranch,
    List<ProductItem> products, {
    String authorHandle = '',
    String canonicalUrl = '',
    String localImagePath = '',
  }) {
    var detectedAuthor = authorHandle.trim();
    final rawLines = rawBranch.replaceAll('\r\n', '\n').split('\n');
    final cleaned = <String>[];

    for (final raw in rawLines) {
      final line = raw.trim();
      if (line.isEmpty) continue;

      final handleMatch = _standaloneHandleRe.firstMatch(line);
      if (handleMatch != null) {
        if (detectedAuthor.isEmpty) {
          detectedAuthor = '@${handleMatch.group(1)}';
        }
        continue;
      }
      if (_partMarkerRe.hasMatch(line)) continue;
      if (_uiNoiseRe.hasMatch(line)) continue;
      if (RegExp(r'^(?:#[A-Za-zА-Яа-яЁё0-9_]+\s*)+$').hasMatch(line)) continue;
      if (RegExp(r'^\d+$').hasMatch(line)) continue;

      cleaned.add(line);
    }

    final normalizedText = cleaned.join('\n');
    final baseParsed = RecipeParser.parseText(normalizedText, products);
    final tags = <String>{...baseParsed.tags, 'Из Threads'}.toList();

    final parsed = ParsedRecipeResult(
      title: baseParsed.title,
      servings: baseParsed.servings,
      prepMinutes: baseParsed.prepMinutes,
      cookMinutes: baseParsed.cookMinutes,
      category: baseParsed.category,
      tags: tags,
      ingredients: baseParsed.ingredients,
      steps: baseParsed.steps,
      matchedProductsCount: baseParsed.matchedProductsCount,
    );

    return ThreadsImportResult(
      parsed: parsed,
      authorHandle: detectedAuthor,
      canonicalUrl: canonicalUrl,
      localImagePath: localImagePath,
      rawText: normalizedText,
      needsManualBranchPaste: parsed.ingredients.length < 2,
    );
  }

  /// Fetches public Threads post page, resolves short `/share/...` links,
  /// extracts author/caption/OG description, and downloads cover image locally.
  static Future<ThreadsImportResult> importFromUrl(
    String rawUrl,
    List<ProductItem> products,
  ) async {
    final trimmed = rawUrl.trim();
    final uri = Uri.tryParse(trimmed);
    if (uri == null ||
        (uri.scheme != 'https' && uri.scheme != 'http') ||
        !isThreadsUrl(trimmed)) {
      return ThreadsImportResult(
        parsed: RecipeParser.parseText('', products),
        needsManualBranchPaste: true,
        statusMessage: 'Укажите корректную ссылку threads.com / threads.net',
      );
    }

    var finalUrl = uri.toString();
    var author = _extractAuthorFromUrl(finalUrl);
    var extractedText = '';
    var ogImageUrl = '';

    try {
      final dio = Dio(
        BaseOptions(
          connectTimeout: const Duration(seconds: 10),
          receiveTimeout: const Duration(seconds: 12),
          followRedirects: true,
          validateStatus: (code) => code != null && code < 500,
          headers: const {
            'User-Agent': 'facebookexternalhit/1.1',
            'Accept': 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
            'Accept-Language': 'ru-RU,ru;q=0.9,en-US;q=0.7',
          },
        ),
      );
      final resp = await dio.get<String>(finalUrl);
      final realUri = resp.realUri.toString();
      if (realUri.isNotEmpty) {
        finalUrl = realUri;
        if (author.isEmpty) {
          author = _extractAuthorFromUrl(finalUrl);
        }
      }

      final html = resp.data ?? '';
      if (html.isNotEmpty) {
        final ogDesc = _extractMetaContent(html, 'og:description') ??
            _extractMetaContent(html, 'description') ??
            '';
        final ogTitle = _extractMetaContent(html, 'og:title') ?? '';
        ogImageUrl = _extractMetaContent(html, 'og:image') ?? '';

        if (author.isEmpty && ogTitle.isNotEmpty) {
          final m = RegExp(r'@([A-Za-z0-9._]+)').firstMatch(ogTitle);
          if (m != null) author = '@${m.group(1)}';
        }

        final embeddedTexts = _extractEmbeddedCaptions(html);
        final parts = <String>[
          if (ogDesc.trim().isNotEmpty) _cleanOgDescription(ogDesc),
          for (final t in embeddedTexts)
            if (t.trim().isNotEmpty && !ogDesc.contains(t.trim())) t.trim(),
        ];
        extractedText = parts.join('\n\n').trim();
      }
    } catch (_) {
      // Network/anti-bot fallback still keeps cleanly degraded result prompting manual paste
    }

    var localImg = '';
    if (ogImageUrl.isNotEmpty) {
      localImg = await PlatformHelper.downloadImageToPhotos(
            _decodeHtmlEntities(ogImageUrl),
            prefix: 'threads',
            transformBytes: _cropThreadsOgCardIfNeeded,
          ) ??
          '';
    }

    final parsedResult = parseThreadsText(
      extractedText,
      products,
      authorHandle: author,
      canonicalUrl: finalUrl,
      localImagePath: localImg,
    );

    final status = parsedResult.needsManualBranchPaste
        ? (extractedText.isEmpty
            ? 'Threads ограничил прямой просмотр поста — вставьте текст ветки или комментариев вручную ниже.'
            : 'Пост загружен, но ингредиенты вероятно в комментариях — доклейте ответы автора ниже и нажмите «Добавить в книгу».')
        : 'Рецепт и автор загружены из ветки Threads!';

    return ThreadsImportResult(
      parsed: parsedResult.parsed,
      authorHandle: parsedResult.authorHandle,
      canonicalUrl: finalUrl,
      localImagePath: localImg,
      rawText: parsedResult.rawText,
      needsManualBranchPaste: parsedResult.needsManualBranchPaste,
      statusMessage: status,
    );
  }

  static String _extractAuthorFromUrl(String url) {
    final m = _handleInUrlRe.firstMatch(url);
    return m == null ? '' : '@${m.group(1)}';
  }

  static String? _extractMetaContent(String html, String propertyOrName) {
    final patterns = [
      RegExp(
        '<meta[^>]+(?:property|name)=["\']${RegExp.escape(propertyOrName)}["\'][^>]+content=["\']([^"\']*)["\']',
        caseSensitive: false,
      ),
      RegExp(
        '<meta[^>]+content=["\']([^"\']*)["\'][^>]+(?:property|name)=["\']${RegExp.escape(propertyOrName)}["\']',
        caseSensitive: false,
      ),
    ];
    for (final re in patterns) {
      final m = re.firstMatch(html);
      if (m != null && (m.group(1) ?? '').isNotEmpty) {
        return _decodeHtmlEntities(m.group(1)!);
      }
    }
    return null;
  }

  static List<String> _extractEmbeddedCaptions(String html) {
    final results = <String>[];
    final re = RegExp(r'"caption"\s*:\s*\{"text"\s*:\s*"((?:[^"\\]|\\.)*)"\}');
    for (final m in re.allMatches(html).take(6)) {
      final raw = m.group(1);
      if (raw == null || raw.isEmpty) continue;
      try {
        final decoded = jsonDecode('"$raw"');
        if (decoded is String && decoded.trim().length > 10) {
          results.add(decoded);
        }
      } catch (_) {}
    }
    return results;
  }

  static String _cleanOgDescription(String desc) {
    // Strip leading "Likes, Comments - @user on Threads: " wrapper if present
    var out = desc.trim();
    final colonIdx = out.indexOf(': "');
    if (colonIdx > 0 && colonIdx < 90 && out.endsWith('"')) {
      out = out.substring(colonIdx + 3, out.length - 1);
    }
    return out.trim();
  }

  /// Detects the embedded dish photo bounding box inside a `1200x800` white
  /// Threads OpenGraph share card, ignoring author header / caption text rows.
  /// Returns `null` for text-only posts that contain no genuine photo block.
  @visibleForTesting
  static ({int left, int top, int width, int height})? detectEmbeddedPhotoRect(
    Uint8List rgbaBytes,
    int width,
    int height,
  ) {
    if (width < 300 || height < 250 || rgbaBytes.length < width * height * 4) {
      return null;
    }

    const scanMarginX = 40;
    const scanTopY = 90;
    final scanEndX = width - scanMarginX;
    final scanEndY = height - 16;
    final scanWidth = scanEndX - scanMarginX;
    if (scanWidth <= 0 || scanEndY <= scanTopY) return null;

    bool isNonWhite(int offset) {
      return rgbaBytes[offset] < 242 ||
          rgbaBytes[offset + 1] < 242 ||
          rgbaBytes[offset + 2] < 242;
    }

    // 1. Find contiguous dense horizontal bands (>= 140 rows with >= 18% non-white pixels)
    var bestTop = -1;
    var bestBottom = -1;
    var bestHeight = 0;
    var curStart = -1;

    for (var y = scanTopY; y < scanEndY; y++) {
      var nonWhiteCount = 0;
      final rowBase = y * width * 4;
      for (var x = scanMarginX; x < scanEndX; x++) {
        if (isNonWhite(rowBase + x * 4)) {
          nonWhiteCount++;
        }
      }
      final isDense = nonWhiteCount >= scanWidth * 0.18;
      if (isDense) {
        if (curStart == -1) curStart = y;
      } else {
        if (curStart != -1) {
          final h = y - curStart;
          if (h >= 140 && h > bestHeight) {
            bestHeight = h;
            bestTop = curStart;
            bestBottom = y - 1;
          }
          curStart = -1;
        }
      }
    }
    if (curStart != -1) {
      final h = scanEndY - curStart;
      if (h >= 140 && h > bestHeight) {
        bestHeight = h;
        bestTop = curStart;
        bestBottom = scanEndY - 1;
      }
    }

    if (bestTop == -1 || bestHeight < 140) {
      return null;
    }

    // 2. Trim left/right white card margins within the dense band (>= 20% column density)
    var left = -1;
    var right = -1;
    final bandThreshold = bestHeight * 0.20;
    for (var x = scanMarginX; x < scanEndX; x++) {
      var colNonWhite = 0;
      for (var y = bestTop; y <= bestBottom; y++) {
        if (isNonWhite((y * width + x) * 4)) {
          colNonWhite++;
        }
      }
      if (colNonWhite >= bandThreshold) {
        left = x;
        break;
      }
    }
    for (var x = scanEndX - 1; x >= scanMarginX; x--) {
      var colNonWhite = 0;
      for (var y = bestTop; y <= bestBottom; y++) {
        if (isNonWhite((y * width + x) * 4)) {
          colNonWhite++;
        }
      }
      if (colNonWhite >= bandThreshold) {
        right = x;
        break;
      }
    }

    if (left == -1 || right == -1) return null;

    // 3. Inset by 4px to drop rounded card border anti-aliasing
    final cropLeft = left + 4;
    final cropTop = bestTop + 4;
    final cropRight = right - 4;
    final cropBottom = bestBottom - 4;
    final cropW = cropRight - cropLeft + 1;
    final cropH = cropBottom - cropTop + 1;
    if (cropW < 200 || cropH < 150) {
      return null;
    }

    // 4. Verify photographic color/luminance variance (reject flat solid gray boxes)
    var minLuma = 255.0;
    var maxLuma = 0.0;
    var colorfulSamples = 0;
    var totalSamples = 0;
    final stepX = (cropW ~/ 16).clamp(1, 32);
    final stepY = (cropH ~/ 12).clamp(1, 32);
    for (var y = cropTop; y <= cropBottom; y += stepY) {
      for (var x = cropLeft; x <= cropRight; x += stepX) {
        final idx = (y * width + x) * 4;
        final r = rgbaBytes[idx];
        final g = rgbaBytes[idx + 1];
        final b = rgbaBytes[idx + 2];
        final luma = 0.299 * r + 0.587 * g + 0.114 * b;
        if (luma < minLuma) minLuma = luma;
        if (luma > maxLuma) maxLuma = luma;
        final maxC = r > g ? (r > b ? r : b) : (g > b ? g : b);
        final minC = r < g ? (r < b ? r : b) : (g < b ? g : b);
        if (maxC - minC >= 12) colorfulSamples++;
        totalSamples++;
      }
    }
    if (totalSamples == 0) return null;
    final hasColor = colorfulSamples >= totalSamples * 0.05;
    final hasContrast = (maxLuma - minLuma) >= 18.0;
    if (!hasColor && !hasContrast) {
      return null;
    }

    return (left: cropLeft, top: cropTop, width: cropW, height: cropH);
  }

  static Future<Uint8List?> _cropThreadsOgCardIfNeeded(Uint8List bytes) async {
    ui.Codec? codec;
    ui.Image? image;
    ui.Image? croppedImage;
    ui.Picture? picture;
    try {
      codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      image = frame.image;

      if (image.width != 1200 || image.height != 800) {
        return bytes;
      }

      final rgbaData = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (rgbaData == null) return bytes;

      final rect = detectEmbeddedPhotoRect(
        rgbaData.buffer.asUint8List(),
        image.width,
        image.height,
      );
      if (rect == null) {
        return null;
      }

      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder);
      canvas.drawImageRect(
        image,
        ui.Rect.fromLTWH(
          rect.left.toDouble(),
          rect.top.toDouble(),
          rect.width.toDouble(),
          rect.height.toDouble(),
        ),
        ui.Rect.fromLTWH(0, 0, rect.width.toDouble(), rect.height.toDouble()),
        ui.Paint()..filterQuality = ui.FilterQuality.high,
      );
      picture = recorder.endRecording();
      croppedImage = await picture.toImage(rect.width, rect.height);
      final pngData = await croppedImage.toByteData(format: ui.ImageByteFormat.png);
      return pngData?.buffer.asUint8List();
    } catch (_) {
      return bytes;
    } finally {
      picture?.dispose();
      croppedImage?.dispose();
      image?.dispose();
      codec?.dispose();
    }
  }

  static String _decodeHtmlEntities(String input) => input
      .replaceAll('&amp;', '&')
      .replaceAll('&quot;', '"')
      .replaceAll('&#x27;', "'")
      .replaceAll('&#39;', "'")
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&#064;', '@');
}
