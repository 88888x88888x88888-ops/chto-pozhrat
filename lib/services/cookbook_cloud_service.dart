import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../models/models.dart';
import 'cookbook_share_service.dart';
import 'docx_cookbook_importer.dart';
import 'platform_helper.dart';
import 'sync_service.dart';

class PublicCookbookSummary {
  final String code;
  final String title;
  final String authorName;
  final String description;
  final List<String> tags;
  final int recipeCount;
  final int photoCount;
  final String coverPhotoUrl;
  final int downloads;
  final int updatedAt;

  const PublicCookbookSummary({
    required this.code,
    required this.title,
    this.authorName = '',
    this.description = '',
    this.tags = const [],
    this.recipeCount = 0,
    this.photoCount = 0,
    this.coverPhotoUrl = '',
    this.downloads = 0,
    this.updatedAt = 0,
  });

  factory PublicCookbookSummary.fromJson(Map<String, dynamic> m) =>
      PublicCookbookSummary(
        code: (m['code'] as String?) ?? '',
        title: (m['title'] as String?) ?? 'Книга рецептов',
        authorName: (m['authorName'] as String?) ?? '',
        description: (m['description'] as String?) ?? '',
        tags: ((m['tags'] as List?) ?? const []).map((e) => '$e').toList(),
        recipeCount: (m['recipeCount'] as num?)?.toInt() ?? 0,
        photoCount: (m['photoCount'] as num?)?.toInt() ?? 0,
        coverPhotoUrl: (m['coverPhotoUrl'] as String?) ?? '',
        downloads: (m['downloads'] as num?)?.toInt() ?? 0,
        updatedAt: (m['updatedAt'] as num?)?.toInt() ?? 0,
      );
}

class CloudBookPublishResult {
  final PublishedCookbookRecord record;
  final int photoCount;

  const CloudBookPublishResult({
    required this.record,
    required this.photoCount,
  });
}

class RemoteCookbookLoadResult {
  final CookbookPack pack;
  final String sourceLabel;

  const RemoteCookbookLoadResult({
    required this.pack,
    required this.sourceLabel,
  });
}

/// Handles publishing cookbooks to short `BOOK-XXXX` codes on Cloudflare D1,
/// browsing the community cookbook catalog, and importing packs by code or URL.
class CookbookCloudService {
  static const int maxUrlDownloadBytes = 25 * 1024 * 1024;
  static const String _anonymousPhotoToken =
      'b00dc00cb00dc00cb00dc00cb00dc00cb00dc00cb00dc00cb00dc00cb00dc00c';

  final Dio _dio;
  final String baseUrl;

  CookbookCloudService({
    Dio? dio,
    this.baseUrl = kDefaultCloudSyncUrl,
  }) : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 12),
                receiveTimeout: const Duration(seconds: 25),
                followRedirects: true,
                headers: const {
                  'User-Agent': 'chto-pozhrat/1.5.0',
                },
              ),
            );

  static String? extractBookCode(String input) {
    final trimmed = input.trim();
    if (trimmed.isEmpty) return null;
    final match = RegExp(
      r'\b(BOOK-[A-Z0-9]{4,8})\b',
      caseSensitive: false,
    ).firstMatch(trimmed);
    return match?.group(1)?.toUpperCase();
  }

  static String? extractHttpUrl(String input) {
    final trimmed = input.trim();
    if (trimmed.isEmpty) return null;
    final match = RegExp(
      r'''https?://[^\s<>"'\)\]]+''',
      caseSensitive: false,
    ).firstMatch(trimmed);
    if (match == null) return null;
    var url = match.group(0)!;
    while (url.endsWith('.') || url.endsWith(',') || url.endsWith(';')) {
      url = url.substring(0, url.length - 1);
    }
    return url;
  }

  static bool isYandexDiskPublicUrl(String url) {
    final uri = Uri.tryParse(url.trim());
    if (uri == null) return false;
    final host = uri.host.toLowerCase();
    return host == 'yadi.sk' ||
        host.endsWith('.yadi.sk') ||
        host == 'disk.yandex.ru' ||
        host == 'disk.yandex.com' ||
        host.endsWith('.yandex.ru') && uri.path.startsWith('/d/');
  }

  static String rewriteDirectDownloadUrl(String url) {
    final trimmed = url.trim();
    final uri = Uri.tryParse(trimmed);
    if (uri == null) return trimmed;
    final host = uri.host.toLowerCase();

    if (host == 'drive.google.com') {
      final fileMatch =
          RegExp(r'^/file/d/([^/]+)').firstMatch(uri.path);
      if (fileMatch != null) {
        return 'https://drive.google.com/uc?export=download&id=${fileMatch.group(1)}';
      }
      final openId = uri.queryParameters['id'];
      if (openId != null && openId.isNotEmpty) {
        return 'https://drive.google.com/uc?export=download&id=$openId';
      }
    }

    if (host == 'github.com') {
      final segs = uri.pathSegments;
      if (segs.length >= 5 && segs[2] == 'blob') {
        final rest = segs.skip(3).join('/');
        return 'https://raw.githubusercontent.com/${segs[0]}/${segs[1]}/$rest';
      }
    }

    return trimmed;
  }

  static String formatCloudThreadsPost({
    required String code,
    required String title,
    required String authorName,
    required List<String> previewTitles,
    required int totalRecipes,
    required int photoCount,
    required String shareUrl,
    required bool isRu,
  }) {
    final authorPart = authorName.trim().isNotEmpty
        ? (isRu ? ' от ${authorName.trim()}' : ' by ${authorName.trim()}')
        : '';
    final photosPart = photoCount > 0
        ? (isRu ? ', $photoCount фото' : ', $photoCount photos')
        : '';
    final header = isRu
        ? '📖 «$title»$authorPart ($totalRecipes блюд$photosPart)'
        : '📖 "$title"$authorPart ($totalRecipes dishes$photosPart)';
    final bullets = previewTitles.take(4).map((t) => '• $t').join('\n');
    final tail = isRu
        ? 'Откройте «Что пожрать?» → Обмен книгами → вставьте код $code (или ссылку $shareUrl)'
        : 'Open "What\'s to Eat?" → Cookbook Exchange → paste code $code (or $shareUrl)';
    return bullets.isNotEmpty ? '$header\n$bullets\n\n$tail' : '$header\n\n$tail';
  }

  String get _cleanBase => baseUrl.trim().replaceAll(RegExp(r'/+$'), '');

  Future<CloudBookPublishResult> publishCookbook({
    required CookbookPack pack,
    String description = '',
    bool isPublic = false,
    String? existingCode,
    String? editToken,
    Future<Uint8List?> Function(String assetPath)? loadAssetBytes,
    void Function(int done, int total)? onPhotoProgress,
  }) async {
    final cleanBase = _cleanBase;
    final assetLoader = loadAssetBytes ??
        (String assetPath) async {
          final bd = await rootBundle.load(assetPath);
          return bd.buffer.asUint8List(bd.offsetInBytes, bd.lengthInBytes);
        };

    // Resolve and upload photos via content-addressed /api/photos so Cloud books stay compact.
    final resolvedImages = <String, String>{};
    final pendingUpload = <String, ({String photoId, Uint8List bytes, String mime})>{};

    for (final r in pack.recipes) {
      final img = r.imagePath.trim();
      if (img.isEmpty || resolvedImages.containsKey(img)) continue;
      if (img.startsWith('http://') || img.startsWith('https://')) {
        resolvedImages[img] = img;
        continue;
      }

      Uint8List? bytes;
      String? mime;

      if (img.startsWith('data:image/')) {
        final commaIdx = img.indexOf(',');
        if (commaIdx > 0 && commaIdx < img.length - 1) {
          final hdr = img.substring(0, commaIdx).toLowerCase();
          if (hdr.contains(';base64')) {
            try {
              bytes = base64Decode(img.substring(commaIdx + 1));
              mime = hdr.contains('png')
                  ? 'image/png'
                  : hdr.contains('webp')
                      ? 'image/webp'
                      : 'image/jpeg';
            } catch (_) {}
          }
        }
      } else if (img.startsWith('asset:')) {
        try {
          bytes = await assetLoader(img.substring('asset:'.length));
          if (bytes != null && bytes.isNotEmpty) {
            mime = PlatformHelper.mimeTypeForBytesOrPath(bytes, img);
          }
        } catch (_) {}
      } else {
        final file = File(img);
        if (file.existsSync()) {
          try {
            bytes = await file.readAsBytes();
            if (bytes.isNotEmpty) {
              mime = PlatformHelper.mimeTypeForBytesOrPath(bytes, img);
            }
          } catch (_) {}
        }
      }

      if (bytes != null &&
          mime != null &&
          bytes.isNotEmpty &&
          bytes.length <= kMaxSyncPhotoRawBytes) {
        final photoId = sha256.convert(bytes).toString().substring(0, 32);
        pendingUpload[img] = (photoId: photoId, bytes: bytes, mime: mime);
      } else {
        resolvedImages[img] = '';
      }
    }

    if (pendingUpload.isNotEmpty) {
      final uniqueIds = {for (final v in pendingUpload.values) v.photoId}.toList();
      final existingIds = <String>{};
      for (var i = 0; i < uniqueIds.length; i += 80) {
        final chunk = uniqueIds.sublist(
          i,
          i + 80 > uniqueIds.length ? uniqueIds.length : i + 80,
        );
        try {
          final resp = await _dio.post<Map<String, dynamic>>(
            '$cleanBase/api/photos/exists',
            data: {'ids': chunk},
            options: Options(
              headers: const {
                'Content-Type': 'application/json',
                'X-Book-Token': _anonymousPhotoToken,
              },
            ),
          );
          final list = (resp.data?['existing'] as List?) ?? const [];
          for (final id in list) {
            existingIds.add('$id'.toLowerCase());
          }
        } catch (_) {}
      }

      var done = 0;
      final total = pendingUpload.length;
      final alreadyAttempted = <String>{};
      for (final entry in pendingUpload.entries) {
        final item = entry.value;
        if (!existingIds.contains(item.photoId) &&
            alreadyAttempted.add(item.photoId)) {
          try {
            final up = await _dio.post<Map<String, dynamic>>(
              '$cleanBase/api/photos',
              data: {
                'contentType': item.mime,
                'dataBase64': base64Encode(item.bytes),
              },
              options: Options(
                headers: const {
                  'Content-Type': 'application/json',
                  'X-Book-Token': _anonymousPhotoToken,
                },
              ),
            );
            if (up.data?['ok'] == true) {
              existingIds.add(item.photoId);
              await PlatformHelper.cachePhotoBytes(
                item.photoId,
                item.bytes,
                item.mime,
              );
            }
          } catch (_) {}
        }
        resolvedImages[entry.key] = existingIds.contains(item.photoId)
            ? '$cleanBase/api/photos/${item.photoId}'
            : '';
        done++;
        onPhotoProgress?.call(done, total);
      }
    }

    final cloudPack = CookbookPack(
      version: pack.version,
      bookTitle: pack.bookTitle,
      authorName: pack.authorName,
      exportedAt: pack.exportedAt,
      recipes: [
        for (final r in pack.recipes)
          r.copyWith(
            imagePath: resolvedImages[r.imagePath.trim()] ?? '',
          ),
      ],
      customProducts: pack.customProducts,
    );

    try {
      final resp = await _dio.post<Map<String, dynamic>>(
        '$cleanBase/api/books/publish',
        data: {
          if (existingCode != null && existingCode.trim().isNotEmpty)
            'code': existingCode.trim().toUpperCase(),
          if (editToken != null && editToken.trim().isNotEmpty)
            'editToken': editToken.trim(),
          'title': cloudPack.bookTitle,
          'authorName': cloudPack.authorName,
          'description': description.trim(),
          'isPublic': isPublic,
          'pack': cloudPack.toJson(),
        },
        options: Options(
          headers: const {'Content-Type': 'application/json'},
        ),
      );
      final data = resp.data ?? const <String, dynamic>{};
      if (data['ok'] != true) {
        throw StateError('${data['error'] ?? 'Failed to publish cookbook'}');
      }
      final code = ('${data['code'] ?? ''}').trim().toUpperCase();
      final returnedToken = ('${data['editToken'] ?? editToken ?? ''}').trim();
      final shareUrl = ('${data['shareUrl'] ?? '$cleanBase/book/$code'}').trim();
      final record = PublishedCookbookRecord(
        code: code,
        editToken: returnedToken,
        title: cloudPack.bookTitle,
        authorName: cloudPack.authorName,
        description: description.trim(),
        recipeCount: (data['recipeCount'] as num?)?.toInt() ?? cloudPack.recipes.length,
        isPublic: data['isPublic'] == true,
        shareUrl: shareUrl,
        updatedAt: (data['updatedAt'] as num?)?.toInt() ??
            DateTime.now().millisecondsSinceEpoch,
      );
      return CloudBookPublishResult(
        record: record,
        photoCount: (data['photoCount'] as num?)?.toInt() ?? 0,
      );
    } on DioException catch (e) {
      throw StateError(_formatError(e));
    }
  }

  Future<List<PublicCookbookSummary>> fetchCatalog({
    String query = '',
    String sort = 'popular',
  }) async {
    try {
      final resp = await _dio.get<Map<String, dynamic>>(
        '$_cleanBase/api/books',
        queryParameters: {
          if (query.trim().isNotEmpty) 'q': query.trim(),
          'sort': sort,
          'limit': 40,
        },
      );
      final list = (resp.data?['items'] as List?) ?? const [];
      return list
          .whereType<Map<String, dynamic>>()
          .map(PublicCookbookSummary.fromJson)
          .where((b) => b.code.isNotEmpty)
          .toList();
    } on DioException catch (e) {
      throw StateError(_formatError(e));
    }
  }

  Future<RemoteCookbookLoadResult> fetchByBookCode(String rawCode) async {
    final code = extractBookCode(rawCode) ?? rawCode.trim().toUpperCase();
    if (code.isEmpty) {
      throw const FormatException('Пустой код книги');
    }
    try {
      final resp = await _dio.get<Map<String, dynamic>>(
        '$_cleanBase/api/books/$code',
      );
      final data = resp.data ?? const <String, dynamic>{};
      final packMap = data['pack'];
      if (packMap is! Map<String, dynamic>) {
        throw const FormatException('Повреждённый ответ сервера книги');
      }
      final pack = CookbookPack.fromJson(packMap);
      return RemoteCookbookLoadResult(
        pack: pack,
        sourceLabel: code,
      );
    } on DioException catch (e) {
      throw StateError(_formatError(e));
    }
  }

  Future<void> deletePublishedBook({
    required String code,
    required String editToken,
  }) async {
    try {
      await _dio.delete<Map<String, dynamic>>(
        '$_cleanBase/api/books/${code.trim().toUpperCase()}',
        options: Options(
          headers: {'X-Book-Edit-Token': editToken.trim()},
        ),
      );
    } on DioException catch (e) {
      throw StateError(_formatError(e));
    }
  }

  Future<RemoteCookbookLoadResult> fetchFromUrl(
    String rawUrl,
    List<ProductItem> products,
  ) async {
    final trimmed = rawUrl.trim();
    final maybeCode = extractBookCode(trimmed);
    if (maybeCode != null && trimmed.contains(_cleanBase)) {
      return fetchByBookCode(maybeCode);
    }

    var downloadUrl = trimmed;
    if (isYandexDiskPublicUrl(trimmed)) {
      try {
        final metaResp = await _dio.get<Map<String, dynamic>>(
          'https://cloud-api.yandex.net/v1/disk/public/resources/download',
          queryParameters: {'public_key': trimmed},
        );
        final href = (metaResp.data?['href'] as String?)?.trim() ?? '';
        if (href.isNotEmpty) {
          downloadUrl = href;
        }
      } on DioException catch (e) {
        throw StateError(_formatError(e));
      }
    } else {
      downloadUrl = rewriteDirectDownloadUrl(trimmed);
    }

    try {
      final resp = await _dio.get<List<int>>(
        downloadUrl,
        options: Options(responseType: ResponseType.bytes),
      );
      final rawBytes = resp.data;
      if (rawBytes == null || rawBytes.isEmpty) {
        throw const FormatException('Файл по ссылке пустой');
      }
      if (rawBytes.length > maxUrlDownloadBytes) {
        throw const FormatException('Файл слишком большой (лимит 25 МБ)');
      }

      final bytes = Uint8List.fromList(rawBytes);
      final uri = Uri.tryParse(downloadUrl);
      final fileName =
          uri != null && uri.pathSegments.isNotEmpty ? uri.pathSegments.last : 'book';
      final cleanTitle = fileName.replaceAll(
        RegExp(r'\.(docx|txt|md|json|chtobook\.json)$', caseSensitive: false),
        '',
      );

      // ZIP / Word (.docx) signature: PK\x03\x04
      if (bytes.length >= 4 &&
          bytes[0] == 0x50 &&
          bytes[1] == 0x4B &&
          bytes[2] == 0x03 &&
          bytes[3] == 0x04) {
        final pack = DocxCookbookImporter.parseDocxBytes(
          bytes,
          products,
          bookTitle: cleanTitle.isEmpty ? 'Книга из Word' : cleanTitle,
        );
        return RemoteCookbookLoadResult(pack: pack, sourceLabel: fileName);
      }

      final text = utf8.decode(bytes, allowMalformed: true).trim();
      if (text.startsWith('<html') || text.startsWith('<!doctype html')) {
        throw const FormatException(
          'По ссылке открылась HTML-страница вместо файла (проверьте доступ «по ссылке»)',
        );
      }

      if (text.startsWith('{') || text.contains(CookbookShareService.codePrefix)) {
        final pack = CookbookShareService.decodeFromAnyText(text);
        return RemoteCookbookLoadResult(pack: pack, sourceLabel: fileName);
      }

      final pack = DocxCookbookImporter.parseTextBundle(
        text,
        products,
        bookTitle: cleanTitle.isEmpty ? 'Книга по ссылке' : cleanTitle,
      );
      return RemoteCookbookLoadResult(pack: pack, sourceLabel: fileName);
    } on DioException catch (e) {
      throw StateError(_formatError(e));
    }
  }

  static String _formatError(DioException e) {
    final status = e.response?.statusCode;
    final serverErr = e.response?.data is Map
        ? (e.response?.data['error']?.toString() ?? '')
        : '';
    if (status == 404) {
      return 'Книга не найдена — проверьте код или ссылку';
    }
    if (status == 403) {
      return 'Нет прав на изменение этой книги';
    }
    if (status == 413) {
      return 'Книга слишком большая (попробуйте выбрать часть рецептов)';
    }
    if (serverErr.isNotEmpty) return serverErr;
    if (status != null) return 'Ошибка сервера ($status)';
    return switch (e.type) {
      DioExceptionType.connectionTimeout ||
      DioExceptionType.sendTimeout ||
      DioExceptionType.receiveTimeout =>
        'Таймаут загрузки — проверьте интернет',
      DioExceptionType.connectionError =>
        'Нет связи с сервером — проверьте интернет',
      _ => e.message ?? e.type.name,
    };
  }
}
