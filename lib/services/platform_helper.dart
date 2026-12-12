import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

class PlatformHelper {
  static const _channel = MethodChannel('ru.dimsotis.chto_pozhrat/platform');
  static Directory? _cachedAppDataDir;
  static final Map<String, String> _photoIdCacheIndex = <String, String>{};
  static final RegExp _syncPhotoIdRx =
      RegExp(r'/api/photos/([a-f0-9]{32})$', caseSensitive: false);

  static String? extractSyncPhotoId(String url) {
    final m = _syncPhotoIdRx.firstMatch(url.trim());
    return m?.group(1)?.toLowerCase();
  }

  static String mimeTypeForBytesOrPath(Uint8List bytes, String pathOrUrl) {
    final ext = _detectImageExtension(bytes, '', pathOrUrl);
    if (ext == '.png') return 'image/png';
    if (ext == '.webp') return 'image/webp';
    return 'image/jpeg';
  }

  static String? cachedPhotoPathSync(String url) {
    final photoId = extractSyncPhotoId(url);
    if (photoId == null) return null;
    final path = _photoIdCacheIndex[photoId];
    if (path == null || path.isEmpty) return null;
    return File(path).existsSync() ? path : null;
  }

  static Future<void> warmPhotoCacheIndex() async {
    try {
      final appDir = await resolveAppDataDir();
      final photosDir = Directory(p.join(appDir.path, 'photos'));
      if (!await photosDir.exists()) return;
      final rx = RegExp(r'^cache_([a-f0-9]{32})\.', caseSensitive: false);
      await for (final ent in photosDir.list()) {
        if (ent is File) {
          final name = p.basename(ent.path);
          final m = rx.firstMatch(name);
          if (m != null) {
            _photoIdCacheIndex[m.group(1)!.toLowerCase()] = ent.path;
          }
        }
      }
    } catch (_) {}
  }

  static Future<String?> cachePhotoBytes(
    String photoId,
    Uint8List bytes,
    String contentType,
  ) async {
    final cleanId = photoId.trim().toLowerCase();
    if (cleanId.isEmpty || bytes.isEmpty) return null;
    try {
      final ext = _detectImageExtension(bytes, contentType.toLowerCase(), '');
      final appDir = await resolveAppDataDir();
      final photosDir = Directory(p.join(appDir.path, 'photos'));
      await photosDir.create(recursive: true);
      final dest = File(p.join(photosDir.path, 'cache_$cleanId$ext'));
      if (!await dest.exists()) {
        await dest.writeAsBytes(bytes, flush: true);
      }
      _photoIdCacheIndex[cleanId] = dest.path;
      return dest.path;
    } catch (_) {
      return null;
    }
  }

  static Future<String?> ensureRemotePhotoCached(String url) async {
    final trimmed = url.trim();
    final photoId = extractSyncPhotoId(trimmed);
    if (photoId == null) return null;
    final existing = cachedPhotoPathSync(trimmed);
    if (existing != null) return existing;
    try {
      final dio = Dio(
        BaseOptions(
          connectTimeout: const Duration(seconds: 10),
          receiveTimeout: const Duration(seconds: 15),
          followRedirects: true,
          responseType: ResponseType.bytes,
          headers: const {
            'User-Agent': 'chto-pozhrat/1.5.0',
          },
        ),
      );
      final resp = await dio.get<List<int>>(trimmed);
      final raw = resp.data;
      if (raw == null || raw.isEmpty) return null;
      final ct = (resp.headers.value('content-type') ?? '').toLowerCase();
      return await cachePhotoBytes(photoId, Uint8List.fromList(raw), ct);
    } catch (_) {
      return null;
    }
  }

  static Future<Directory> resolveAppDataDir() async {
    final cached = _cachedAppDataDir;
    if (cached != null) return cached;

    if (Platform.isAndroid) {
      try {
        final path = await _channel
            .invokeMethod<String>('getFilesDir')
            .timeout(const Duration(seconds: 3));
        if (path != null && path.isNotEmpty) {
          final dir = Directory(path);
          _cachedAppDataDir = dir;
          return dir;
        }
      } catch (_) {}
      return Directory.systemTemp;
    }
    if (Platform.isWindows) {
      final appData = Platform.environment['APPDATA'];
      if (appData != null && appData.isNotEmpty) {
        final dir = Directory('$appData\\chto_pozhrat');
        _cachedAppDataDir = dir;
        return dir;
      }
      final profile = Platform.environment['USERPROFILE'];
      if (profile != null && profile.isNotEmpty) {
        final dir = Directory('$profile\\.chto_pozhrat');
        _cachedAppDataDir = dir;
        return dir;
      }
    }
    return Directory.systemTemp;
  }

  static Future<String?> pickAndCopyDishPhoto() async {
    try {
      final picked = await _channel.invokeMethod<String>('pickImage');
      if (picked == null || picked.trim().isEmpty) return null;
      final src = File(picked);
      if (!await src.exists()) return null;

      if (Platform.isAndroid) {
        // MainActivity already copied the image into filesDir/photos
        return src.path;
      }

      return await _copyIntoPhotos(src, prefix: 'dish');
    } catch (_) {
      return null;
    }
  }

  static Future<String?> _copyIntoPhotos(File src, {String prefix = 'dish'}) async {
    final appDir = await resolveAppDataDir();
    final photosDir = Directory(p.join(appDir.path, 'photos'));
    await photosDir.create(recursive: true);
    if (p.equals(p.dirname(src.path), photosDir.path)) {
      return src.path;
    }
    final ext = p.extension(src.path).isEmpty ? '.jpg' : p.extension(src.path);
    final dest = File(
      p.join(photosDir.path, '${prefix}_${DateTime.now().millisecondsSinceEpoch}$ext'),
    );
    await src.copy(dest.path);
    return dest.path;
  }

  static Future<String?> downloadImageToPhotos(
    String url, {
    String prefix = 'web',
    Future<Uint8List?> Function(Uint8List bytes)? transformBytes,
  }) async {
    final uri = Uri.tryParse(url.trim());
    if (uri == null || (uri.scheme != 'https' && uri.scheme != 'http')) {
      return null;
    }
    try {
      final dio = Dio(
        BaseOptions(
          connectTimeout: const Duration(seconds: 10),
          receiveTimeout: const Duration(seconds: 12),
          followRedirects: true,
          responseType: ResponseType.bytes,
          headers: const {
            'User-Agent':
                'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 Chrome/131.0.0.0 Safari/537.36',
          },
        ),
      );
      final resp = await dio.get<List<int>>(uri.toString());
      final rawBytes = resp.data;
      if (rawBytes == null || rawBytes.isEmpty) return null;

      final ct = (resp.headers.value('content-type') ?? '').toLowerCase();
      if (ct.isNotEmpty && !ct.contains('image/') && !ct.contains('octet-stream')) {
        return null;
      }

      var finalBytes = Uint8List.fromList(rawBytes);
      if (transformBytes != null) {
        final transformed = await transformBytes(finalBytes);
        if (transformed == null || transformed.isEmpty) {
          return null;
        }
        finalBytes = transformed;
      }

      final ext = _detectImageExtension(finalBytes, ct, uri.path);

      final appDir = await resolveAppDataDir();
      final photosDir = Directory(p.join(appDir.path, 'photos'));
      await photosDir.create(recursive: true);
      final dest = File(
        p.join(photosDir.path, '${prefix}_${DateTime.now().millisecondsSinceEpoch}$ext'),
      );
      await dest.writeAsBytes(finalBytes, flush: true);
      return dest.path;
    } catch (_) {
      return null;
    }
  }

  static String _detectImageExtension(
    Uint8List bytes,
    String contentType,
    String urlPath,
  ) {
    if (bytes.length >= 4 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47) {
      return '.png';
    }
    if (bytes.length >= 3 &&
        bytes[0] == 0xFF &&
        bytes[1] == 0xD8 &&
        bytes[2] == 0xFF) {
      return '.jpg';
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
      return '.webp';
    }
    if (contentType.contains('png')) return '.png';
    if (contentType.contains('webp')) return '.webp';
    final lowerPath = urlPath.toLowerCase();
    if (lowerPath.endsWith('.png')) return '.png';
    if (lowerPath.endsWith('.webp')) return '.webp';
    return '.jpg';
  }

  static Future<String?> pasteClipboardDishPhoto() async {
    try {
      final appDir = await resolveAppDataDir();
      final photosDir = Directory(p.join(appDir.path, 'photos'));
      await photosDir.create(recursive: true);

      final nativePath = await _channel.invokeMethod<String>(
        'readClipboardImage',
        {'destDir': photosDir.path},
      );
      if (nativePath != null && nativePath.trim().isNotEmpty) {
        final f = File(nativePath);
        if (await f.exists() && await f.length() > 0) {
          return await _copyIntoPhotos(f, prefix: 'clip');
        }
      }
    } catch (_) {}

    // Fallback: check clipboard plain text for a direct image URL
    try {
      final clipText = (await Clipboard.getData(Clipboard.kTextPlain))?.text?.trim() ?? '';
      if (clipText.startsWith('http://') || clipText.startsWith('https://')) {
        return await downloadImageToPhotos(clipText, prefix: 'clip');
      }
    } catch (_) {}
    return null;
  }

  static Future<({String name, Uint8List bytes})?> pickDocumentFile() async {
    if (!Platform.isWindows && !Platform.isAndroid) return null;
    try {
      final res = await _channel.invokeMethod<dynamic>('pickDocument');
      String? filePath;
      String? fileName;
      if (res is String && res.trim().isNotEmpty) {
        filePath = res.trim();
        fileName = p.basename(filePath);
      } else if (res is Map) {
        final rawPath = res['path']?.toString().trim() ?? '';
        final rawName = res['name']?.toString().trim() ?? '';
        if (rawPath.isNotEmpty) {
          filePath = rawPath;
          fileName = rawName.isNotEmpty ? rawName : p.basename(rawPath);
        }
      }
      if (filePath == null || filePath.isEmpty) return null;
      final file = File(filePath);
      if (!await file.exists()) return null;
      final bytes = await file.readAsBytes();
      if (bytes.isEmpty) return null;
      return (name: fileName ?? p.basename(filePath), bytes: bytes);
    } catch (_) {
      return null;
    }
  }

  static Future<String?> pickCookbookJsonContent() async {
    if (Platform.isAndroid) {
      final doc = await pickDocumentFile();
      if (doc == null) return null;
      return utf8.decode(doc.bytes, allowMalformed: true);
    }
    if (!Platform.isWindows) return null;
    try {
      final picked = await _channel.invokeMethod<String>('pickJsonFile');
      if (picked == null || picked.trim().isEmpty) return null;
      final file = File(picked);
      if (!await file.exists()) return null;
      return await file.readAsString();
    } catch (_) {
      return null;
    }
  }

  static Future<String?> saveCookbookJsonFile(
    String content, {
    required String suggestedName,
  }) async {
    try {
      if (Platform.isWindows) {
        final chosen = await _channel.invokeMethod<String>(
          'saveJsonFile',
          {'suggestedName': suggestedName},
        );
        if (chosen == null || chosen.trim().isEmpty) return null;
        final out = File(chosen);
        await out.writeAsString(content, flush: true);
        return out.path;
      }

      final appDir = await resolveAppDataDir();
      final exportsDir = Directory(p.join(appDir.path, 'exports'));
      await exportsDir.create(recursive: true);
      final dest = File(p.join(exportsDir.path, suggestedName));
      await dest.writeAsString(content, flush: true);
      return dest.path;
    } catch (_) {
      return null;
    }
  }

  static Future<String?> saveDataUriPhoto(
    String dataUri, {
    String prefix = 'book',
  }) async {
    final trimmed = dataUri.trim();
    if (!trimmed.startsWith('data:image/')) return null;
    final commaIdx = trimmed.indexOf(',');
    if (commaIdx <= 0 || commaIdx >= trimmed.length - 1) return null;

    final header = trimmed.substring(0, commaIdx).toLowerCase();
    if (!header.contains(';base64')) return null;
    final ext = header.contains('png')
        ? '.png'
        : header.contains('webp')
            ? '.webp'
            : '.jpg';

    try {
      final bytes = base64Decode(trimmed.substring(commaIdx + 1));
      if (bytes.isEmpty) return null;
      final hash = sha256.convert(bytes).toString().substring(0, 16);
      final appDir = await resolveAppDataDir();
      final photosDir = Directory(p.join(appDir.path, 'photos'));
      await photosDir.create(recursive: true);
      final dest = File(
        p.join(
          photosDir.path,
          '${prefix}_$hash$ext',
        ),
      );
      if (!await dest.exists()) {
        await dest.writeAsBytes(bytes, flush: true);
      }
      return dest.path;
    } catch (_) {
      return null;
    }
  }

  static Future<void> openExternalUrl(String url) async {
    final uri = Uri.tryParse(url.trim());
    if (uri == null || (uri.scheme != 'https' && uri.scheme != 'http')) {
      return;
    }
    if (Platform.isAndroid) {
      try {
        await _channel.invokeMethod('openUrl', {'url': uri.toString()});
      } catch (_) {}
      return;
    }
    if (Platform.isWindows) {
      try {
        await Process.start('cmd', ['/c', 'start', '', uri.toString()]);
      } catch (_) {}
    }
  }

  static Future<void> windowStartDrag() async {
    if (!Platform.isWindows) return;
    try {
      await _channel.invokeMethod('windowStartDrag');
    } catch (_) {}
  }

  static Future<void> windowMinimize() async {
    if (!Platform.isWindows) return;
    try {
      await _channel.invokeMethod('windowMinimize');
    } catch (_) {}
  }

  static Future<void> windowToggleMaximize() async {
    if (!Platform.isWindows) return;
    try {
      await _channel.invokeMethod('windowToggleMaximize');
    } catch (_) {}
  }

  static Future<void> windowClose() async {
    if (!Platform.isWindows) return;
    try {
      await _channel.invokeMethod('windowClose');
    } catch (_) {}
  }
}
