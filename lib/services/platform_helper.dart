import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

class PlatformHelper {
  static const _channel = MethodChannel('ru.dimsotis.chto_pozhrat/platform');

  static Future<Directory> resolveAppDataDir() async {
    if (Platform.isAndroid) {
      try {
        final path = await _channel.invokeMethod<String>('getFilesDir');
        if (path != null && path.isNotEmpty) {
          return Directory(path);
        }
      } catch (_) {}
      return Directory.systemTemp;
    }
    if (Platform.isWindows) {
      final appData = Platform.environment['APPDATA'];
      if (appData != null && appData.isNotEmpty) {
        return Directory('$appData\\chto_pozhrat');
      }
      final profile = Platform.environment['USERPROFILE'];
      if (profile != null && profile.isNotEmpty) {
        return Directory('$profile\\.chto_pozhrat');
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
      final bytes = resp.data;
      if (bytes == null || bytes.isEmpty) return null;

      final ct = (resp.headers.value('content-type') ?? '').toLowerCase();
      if (ct.isNotEmpty && !ct.contains('image/') && !ct.contains('octet-stream')) {
        return null;
      }

      var ext = '.jpg';
      if (ct.contains('png')) {
        ext = '.png';
      } else if (ct.contains('webp')) {
        ext = '.webp';
      } else {
        final lowerPath = uri.path.toLowerCase();
        if (lowerPath.endsWith('.png')) {
          ext = '.png';
        } else if (lowerPath.endsWith('.webp')) {
          ext = '.webp';
        }
      }

      final appDir = await resolveAppDataDir();
      final photosDir = Directory(p.join(appDir.path, 'photos'));
      await photosDir.create(recursive: true);
      final dest = File(
        p.join(photosDir.path, '${prefix}_${DateTime.now().millisecondsSinceEpoch}$ext'),
      );
      await dest.writeAsBytes(bytes, flush: true);
      return dest.path;
    } catch (_) {
      return null;
    }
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

  static Future<String?> pickCookbookJsonContent() async {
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
