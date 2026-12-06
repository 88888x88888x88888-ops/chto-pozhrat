import 'dart:convert';

import 'package:dio/dio.dart';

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
            'User-Agent':
                'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 Chrome/131.0.0.0 Safari/537.36',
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

  static String _decodeHtmlEntities(String input) => input
      .replaceAll('&amp;', '&')
      .replaceAll('&quot;', '"')
      .replaceAll('&#x27;', "'")
      .replaceAll('&#39;', "'")
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&#064;', '@');
}
